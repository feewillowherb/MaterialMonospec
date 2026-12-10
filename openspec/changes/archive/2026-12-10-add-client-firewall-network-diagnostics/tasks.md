# Tasks: add-client-firewall-network-diagnostics

> 分支模式：Mode A（Trunk-direct），改动仓 `repos/MaterialClient` 与 `repos/UrbanManagement` 须在首次改代码前切至同名分支 `add-client-firewall-network-diagnostics`。

## 1. MaterialClient Firewall Probe & Heartbeat (`repos/MaterialClient`)

- [x] 1.1 在 `ClientNetworkQualityModels.cs` 中新增 `InboundFirewallStatus` 常量（`Ok` / `Blocked` / `Unknown`），并在 `ClientNetworkDiagnosticsPayload` 中新增可选字段 `FirewallStatus`、`FirewallDetail`、`FirewallListenPort`。
- [x] 1.2 新增 `MaterialClient.Common/Services/WindowsInboundFirewallProbe.cs`，实现只读 `HNetCfg.FwPolicy2` COM 读取与纯静态 `Evaluate` 判定逻辑（支持程序级 Block、端口级 Block、默认拒绝缺 Allow、端口列表与区间匹配、非 Windows/异常安全降级 `Unknown`）。
- [x] 1.3 更新 `ClientHeartbeatBackgroundWorker.cs`：在会话注册或 `_healthProbeInterval` 周期刷新防火墙探测结果（端口由 `SystemSettings.Urls` 经 `HikvisionListenEndpointParser.ParseUrl` 解析），通过 `with` 附加到心跳 `NetworkDiagnostics`。
- [x] 1.4 新增单元测试 `WindowsInboundFirewallProbeTests.cs`，覆盖显式程序 Block 覆盖 Allow、端口 Block（含范围/逗号列表）、默认拒绝有/无 Allow、防火墙关闭、大小写与路径匹配。

## 2. UrbanManagement Backend Passthrough & Hover Tooltip (`repos/UrbanManagement`)

- [x] 2.1 在 `ClientSessionDtos.cs`（`ClientNetworkDiagnosticsDto`）、`ClientConnectionCacheItem.cs`（`ClientNetworkDiagnosticsCacheItem`）、`ClientConnectionDto.cs`（`ClientNetworkDiagnosticsSummaryDto`）新增可选字段 `FirewallStatus`、`FirewallDetail`、`FirewallListenPort` 并完成 `FromDto` / `FromCacheItem` 映射。
- [x] 2.2 更新 `UrbanManagement.Admin/client/src/api/projects.ts` 中 `ClientNetworkDiagnosticsDto` 类型定义。
- [x] 2.3 更新 `UrbanManagement.Admin/client/src/views/ProjectListView.vue`：新增 `formatFirewallSummary` 辅助函数，在两处网络状态 `<el-tooltip>`（`.net-tip`）中渲染客户端入站防火墙描述文案（`Blocked` 高亮告警色，缺省不渲染）。
- [x] 2.4 在 `UrbanManagement.Core.Tests` 中补充 `ClientNetworkDiagnosticsCacheItem` / `ClientNetworkDiagnosticsSummaryDto` 防火墙字段透传与老客户端 `null` 兼容单元测试。

## 3. Build & Test Verification

- [x] 3.1 运行 `repos/MaterialClient` 单元测试确认通过。
- [x] 3.2 运行 `repos/UrbanManagement` 后端单元测试及前端 `UrbanManagement.Admin/client` 类型检查/构建确认通过。
