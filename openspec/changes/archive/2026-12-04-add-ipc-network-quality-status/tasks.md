## 1. Branch Setup (Mode A — Trunk-direct)

- [x] 1.1 在实际改动 `repos/MaterialClient` 代码前，自 trunk 切出同名分支 `add-ipc-network-quality-status`
- [x] 1.2 在实际改动 `repos/UrbanManagement` 代码前，自 trunk 切出同名分支 `add-ipc-network-quality-status`

## 2. MaterialClient: 专线网络质量采集与滞回评级 (`repos/MaterialClient`)

- [x] 2.1 在 `MaterialClient.Common/Configuration/` 新增 `NetworkQualityOptions`（绑定配置节 `NetworkQuality`，提供专线保守默认阈值与滞回周期配置，禁止硬编码服务器 IP）
- [x] 2.2 在 `MaterialClient.Common/Models/` 新增命名 `record` 模型：`ClientNetworkDiagnosticsPayload`、`NetworkPingResult`、`NetworkQualityHysteresisState`、`NetworkQualityEvaluationResult`（禁止使用 C# tuple），并扩展 `ClientHeartbeatPayload` 增加可空 `NetworkDiagnostics` 属性
- [x] 2.3 在 `MaterialClient.Common/Models/`（或同域静态类型）实现纯静态/类型归属评级与滞回方法 `ClientNetworkQualitySnapshot.Evaluate(...)`（不注册 DI），完成窗口 P50/P95/Jitter 计算、3 档在线评级（`Good` / `Degraded` / `Poor` / `Unknown`）、连续降级/恢复滞回及英文 `ReasonCode` 生成（遵循子仓零中文字符约定）
- [x] 2.4 在 `MaterialClient.Common/Services/` 新增 `IClientNetworkQualityTracker` / `ClientNetworkQualityTracker`（`ISingletonDependency`，维护线程安全有界内存环形缓冲：Ping 样本上限 10、重连时间戳上限 64、HTTP 样本上限 20，零 SQLite 写入），以及 `NetworkQualityHttpObserverHandler : DelegatingHandler`（仅计入传输异常、非取消超时与 `502`/`503`/`504`，排除 `4xx`，请求体 >=50KB 成功时估算 `LastUploadKbps`，内部异常静默不干扰业务）
- [x] 2.5 扩展 `IDeviceStatusSignalRClient` / `DeviceStatusSignalRClient`：新增 `PingAsync(CancellationToken)`（通过 `InvokeAsync<long>("Ping", ...)` + 5s 超时 + `Stopwatch.GetTimestamp()` 计时，识别旧服务端方法缺失 `HubException` 并静默降级至下次重连再探），并在连接断连/重连事件中向 `IClientNetworkQualityTracker` 记录重连事件与重置 Ping 降级标记
- [x] 2.6 在 `MaterialClient.Urban/MaterialClientUrbanModule.cs` 绑定 `NetworkQualityOptions` 并将 `NetworkQualityHttpObserverHandler` 挂载到 `IUrbanManagementApi`、`UrbanTusAttachmentClient`、`IUrbanAuthApi` 的 `HttpClient` 管道；在 `ClientHeartbeatBackgroundWorker.cs` 的 30 秒心跳周期中触发 `PingAsync` 并将评估生成的 `ClientNetworkDiagnosticsPayload` 附带至 `ClientHeartbeatPayload`
- [x] 2.7 在 `repos/MaterialClient/tests/` 补充单元测试，覆盖滞回防抖（单次毛刺不降级、连续 2 周期降级、连续 3 周期更严格恢复）、采样不足返回 `Unknown`、HTTP 被动观测排除 `4xx` 与大包吞吐估算、15 分钟重连窗口裁剪，以及 `dotnet test` 通过

## 3. UrbanManagement: Hub Ping、Redis 缓存与聚合 DTO (`repos/UrbanManagement`)

- [x] 3.1 在 `UrbanManagement.Core/Hubs/DeviceStatusHub.cs` 新增无状态 `Task<long> Ping(long clientTimestampMs)`，直接返回 `DateTimeOffset.UtcNow.ToUnixTimeMilliseconds()`（不访问 Redis 或数据库）
- [x] 3.2 扩展 `ClientHeartbeatDto`、`ClientConnectionCacheItem`、`ClientConnectionDto` 增加可空网络质量摘要类型（命名 `record` / 缓存项）；通过类型归属方法（如 `ApplyNetworkDiagnostics`）更新 Redis 缓存并通过 `From*` 投影透传，确保零 SQL Server 变更且兼容旧版缓存反序列化与 1.0/`legacy:` 客户端
- [x] 3.3 扩展 `ProjectIpcSummaryDto`（新增 `networkStatus` 与可空 `networkDiagnostics`）和 `ProjectStatusSummaryDto`（新增项目级聚合 `networkStatus`），在 `ProjectIpcStatusAggregator` 实现纯静态语义收敛（`V1`/`Legacy` -> `Unsupported`；离线 `V2` -> `Offline`；多在线 `V2` 取最差档位 `Poor` > `Degraded` > `Good`；在线无样本 -> `Unknown`）
- [x] 3.4 在 `repos/UrbanManagement/tests/UrbanManagement.Core.Tests/` 补充单元测试，覆盖心跳写入 Redis 网络诊断、缺省字段向前兼容、离线/存活窗口超时强制投影 `Offline`、`V1`/`Legacy` 输出 `Unsupported`、多工控机项目最差档位聚合，以及 `dotnet test` 通过

## 4. UrbanManagement.Admin: 项目主表与工控机明细 3 档信号展示 (`repos/UrbanManagement`)

- [x] 4.1 更新 `UrbanManagement.Admin/client/src/api/projects.ts` 类型定义，为 `ProjectIpcSummaryDto` 增加 `networkStatus` / `networkDiagnostics`，为 `ProjectStatusSummaryDto` 增加 `networkStatus`
- [x] 4.2 新增纯展示组件 `UrbanManagement.Admin/client/src/components/NetworkSignalBadge.vue`，使用内联 SVG 渲染 3 档信号格（`Good` 3/3 绿、`Degraded` 2/3 琥珀、`Poor` 1/3 红、`Unknown`/`Offline`/`Unsupported` 灰态），支持主表紧凑图标模式与明细表图标+中文标签模式（文案完全去技术化）
- [x] 4.3 更新 `UrbanManagement.Admin/client/src/views/ProjectListView.vue`：在主列表「工控机」与「抓拍机」之间新增可调宽 `网络` 列（默认宽度约 `82px`，悬停 Tooltip 分组列出项目下每台工控机的档位、延迟、重连次数与原因），并在展开表「项目下工控机明细」的「工控机状态」右侧新增 `网络状态` 列（3 档信号格 + 标签 + 悬停详情含本地采样时间）；**保持 `isAbnormal`、`rowClassName` 与「仅看异常」筛选逻辑不变（不触发告警）**
- [x] 4.4 执行前端类型检查与构建（`npm run build` 或项目既有校验命令）确认无 TypeScript/Vue 错误

## 5. 验证与合规检查

- [x] 5.1 分别运行 `repos/MaterialClient` 与 `repos/UrbanManagement` 目标单元测试与构建
- [x] 5.2 运行 `scripts/validate-agents-implementation.ps1` 检查改动符合跨仓 C# 约定（无 tuple、`type-owned-methods`、`minimal-di`、无 SQLite/EF 违规写入）
