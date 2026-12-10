# Proposal: add-client-firewall-network-diagnostics

## Why

在现场工控机部署 `MaterialClient.Urban`（含 Velopack OTA 升级后）时，Windows Defender 防火墙常因无人点击安全弹窗或默认公用网络（`Public`）策略，自动为 `MaterialClient.Urban.exe` 生成显式入站 `Block` 规则。此时客户端心跳正常、海康相机在线、远程预览抓拍也能出图，但海康主动回推到监听端口（常见 `9960`）的车牌/ITS 回调会被静默丢弃，运维难以从管理后台直接发现。

Windows 内置 COM 接口 `HNetCfg.FwPolicy2` 支持在普通用户权限下只读检查当前活动配置文件与入站防火墙规则。将客户端入站防火墙诊断结果作为可选字段附带在现有 30 秒心跳的 `NetworkDiagnostics` 中上报，并在 UrbanManagement「网络状态」悬停提示（`.net-tip`）中新增一行客户端入站防火墙文案，可让运维在后台一眼识别防火墙拦截问题，同时保持老版本客户端完全兼容。

## What Changes

1. **客户端只读防火墙探测与上报（`repos/MaterialClient`）**：
   - 在 `ClientNetworkDiagnosticsPayload` 中新增可选字段：`FirewallStatus`（`"Ok"` / `"Blocked"` / `"Unknown"`）、`FirewallDetail`（简短命中摘要）、`FirewallListenPort`（监听端口，如 `9960`）。
   - 新增 `WindowsInboundFirewallProbe`（只读 `HNetCfg.FwPolicy2`，免管理员权限），检测当前活动配置文件下是否存在针对当前进程 exe 或 TCP 监听端口的显式入站 `Block` 规则，或防火墙开启且默认拒绝入站但缺少对应 `Allow` 规则；非 Windows 或 COM 异常返回 `Unknown`。
   - `ClientHeartbeatBackgroundWorker` 随 60 秒健康巡检周期缓存刷新防火墙诊断，并附加到每次心跳的 `NetworkDiagnostics` 中上报（不改变现有网络质量 `Status` 评级）。
2. **服务端透传与前端悬停文案（`repos/UrbanManagement`）**：
   - `ClientNetworkDiagnosticsDto`、`ClientNetworkDiagnosticsCacheItem`、`ClientNetworkDiagnosticsSummaryDto` 透传 `FirewallStatus` / `FirewallDetail` / `FirewallListenPort`（全部可选，缺省 `null`）。
   - `UrbanManagement.Admin` 前端 `projects.ts` 与 `ProjectListView.vue` 在两处「网络状态」`<el-tooltip>`（`.net-tip`）中新增一行客户端入站防火墙描述文案；老版本客户端字段为空时不显示；`Blocked` 时高亮告警样式。

## Capabilities

### New Capabilities

- `client-firewall-diagnostics`: 工控客户端只读入站防火墙诊断随心跳 `NetworkDiagnostics` 上报，并在 UrbanManagement 网络状态悬停提示中展示。

### Modified Capabilities

- 无（对现有网络质量评级与心跳契约为纯增量可选字段扩展）。

## Impact

- **受影响仓库**：`repos/MaterialClient`、`repos/UrbanManagement`。
- **分支策略**：Mode A（Trunk-direct），在主仓与两个子仓均使用同名分支 `add-client-firewall-network-diagnostics`。
- **兼容性**：全部新增字段均为可空可选，老客户端上报与旧 Redis 缓存记录零破坏。
- **非目标**：本 change 不自动修改 Windows 防火墙规则、不新增独立页面或菜单、不改变网络质量 `Good`/`Degraded`/`Poor` 评级算法。
