# Design: add-client-firewall-network-diagnostics

## Context

- `ClientHeartbeatBackgroundWorker`（`repos/MaterialClient`）每 30 秒通过 SignalR 发送 `ClientHeartbeatPayload`，其中包含 `NetworkDiagnostics`（`ClientNetworkDiagnosticsPayload`）。
- `UrbanManagement.Core` 将 `ClientNetworkDiagnosticsDto` 存入 Redis `ClientConnectionCacheItem.NetworkDiagnostics`，再经 `ClientNetworkDiagnosticsSummaryDto` 透传到 `ProjectListView.vue` 的「网络状态」悬停 `<el-tooltip>`（`.net-tip`）。

## Decisions

### 1. 纯增量可选字段契约

在以下模型中新增 3 个可选字段（JSON camelCase：`firewallStatus`、`firewallDetail`、`firewallListenPort`）：
- `MaterialClient.Common.Models.ClientNetworkDiagnosticsPayload`
- `UrbanManagement.Core.Models.ClientNetworkDiagnosticsDto`
- `UrbanManagement.Core.Models.ClientNetworkDiagnosticsCacheItem`
- `UrbanManagement.Core.Models.ClientNetworkDiagnosticsSummaryDto`（放在构造函数末尾且默认 `= null`，不破坏已有调用方）
- `UrbanManagement.Admin/client/src/api/projects.ts` → `ClientNetworkDiagnosticsDto`

值域：
- `FirewallStatus`：`Ok` | `Blocked` | `Unknown`（老客户端或未检测时为 `null`）
- `FirewallDetail`：英文简短诊断摘要（仅在 `Blocked` 或 `Unknown` 时填充）
- `FirewallListenPort`：来自 `SystemSettings.Urls` 解析出的监听端口（如 `9960`）

不修改现有 `NetworkQualityStatus`（`Good`/`Degraded`/`Poor`）的评估逻辑，避免将本地 9960 入站拦截误报为外网弱网。

### 2. Windows 只读防火墙探测（`WindowsInboundFirewallProbe`）

- 放在 `MaterialClient.Common/Services/WindowsInboundFirewallProbe.cs`（静态纯逻辑 + COM 适配，无需注册 DI，符合 `minimal-di`）。
- 将 COM 读取与判定逻辑拆开：
  - `InboundFirewallProbeResult(string Status, string? Detail, int? ListenPort)`（`sealed record`）
  - `InboundFirewallRuleSnapshot(string Name, bool Enabled, bool IsInbound, bool IsBlock, int ProfilesMask, int Protocol, string? ApplicationName, string? LocalPorts)`
  - `InboundFirewallPolicySnapshot(int CurrentProfileTypes, int EnabledProfilesMask, int DefaultInboundBlockProfilesMask, IReadOnlyList<InboundFirewallRuleSnapshot> Rules)`
  - 静态纯方法 `Evaluate(InboundFirewallPolicySnapshot policy, string? processPath, int? listenPort)` 可在单元测试中无依赖全覆盖：
    1. 计算生效且开启防火墙的活动配置文件掩码 `activeEnabledMask = policy.CurrentProfileTypes & policy.EnabledProfilesMask`；若为 `0`（防火墙未开启）→ `Ok`。
    2. 遍历 `Enabled && IsInbound` 且 `(ProfilesMask & activeEnabledMask) != 0` 的规则：
       - 若 `IsBlock` 且 `ApplicationName` 匹配当前 `processPath`（展开环境变量后忽略大小写比对完整路径，或比对进程文件名）→ 记为程序级 `Block`。
       - 若 `IsBlock` 且协议为 TCP (`6`) 或 Any (`256`) 且 `LocalPorts` 包含 `listenPort`（含 `*`、单端口、端口区间 `a-b`、逗号分隔列表）→ 记为端口级 `Block`。
       - 若非 `IsBlock`（即 `Allow`）且匹配当前 `processPath` 或 TCP `listenPort` → 记录已放行的 profile 掩码 `allowedMask`。
    3. 判定优先级：
       - 命中程序级 `Block` → `Blocked`（优先汇报，因显式 `Block` 覆盖所有 `Allow`）。
       - 命中端口级 `Block` → `Blocked`。
       - 存在 `(activeEnabledMask & policy.DefaultInboundBlockProfilesMask & ~allowedMask) != 0` → `Blocked`（默认拒绝入站且缺少放行规则）。
       - 否则 → `Ok`。
- 实际读取通过 `Type.GetTypeFromProgID("HNetCfg.FwPolicy2")` + `Activator.CreateInstance` 反射/动态读取，无需额外 NuGet 或 COM 互操作程序集，普通用户权限即可只读运行；非 Windows 或异常时安全降级返回 `Unknown`。

### 3. 心跳采样节流

- `ClientHeartbeatBackgroundWorker` 仅在首次注册会话或达到 `_healthProbeInterval`（默认 60 秒）时刷新防火墙探测结果并缓存，30 秒心跳直接复用缓存值附加到 `networkDiagnostics`（使用 `record with` 表达式）。

### 4. UrbanManagement 前端悬停文案

在 `ProjectListView.vue` 的两处 `.net-tip` 中新增一行：
- `Ok`：`入站防火墙：正常（9960 端口放行）`（无端口时 `入站防火墙：正常`）
- `Blocked`：`入站防火墙：已拦截（9960 端口）· {detail}`，使用醒目告警色样式（`.net-tip__warn`）
- `Unknown`：`入站防火墙：无法检测`
- `null`/`undefined`：不渲染该行
