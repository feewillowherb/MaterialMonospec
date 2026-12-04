## Why

当前 Admin 项目管理页仅能反映工控机的二元在线态（`在线` / `离线` / `未注册`），无法识别工地专线网络「显示在线但实际高延迟、频繁闪断或上行拥塞」的亚健康状态。现网工控机通过专线直连业务中心（生产默认 `http://191.12.234.212:5233`），同时具备公网出口；现场排查常出现“远程协助走公网流畅、但到业务中心的专线已劣化导致抓拍超时或照片上传卡顿”的问题。需要为工控机补充面向业务中心专线的轻量常态网络质量诊断与 3 档信号展示，帮助运维快速识别专线通讯质量，同时避免告警疲劳。

> 调研与已确认决策（D1–D4，经人工确认）见 [`docs/2026-12-04-ipc-network-status-quality/00-调研总览.md`](../../../docs/2026-12-04-ipc-network-status-quality/00-调研总览.md)。

## What Changes

- **MaterialClient (`repos/MaterialClient`)**：
  - 在 `MaterialClient.Common` 新增共享轻量网络质量采集与内存滑动窗口状态机（供 `MaterialClient.Urban` 接入并可供后续 `MaterialClient.Recycle` 复用），目标 100% 锚定客户端已配置的业务中心地址（不探测公网、不硬编码 IP、不以 ICMP 作为常态主判据、零 SQLite 写入）。
  - 采集三类轻量信号：① 复用既有 SignalR 长连接在心跳周期调用服务端无载荷 `Ping` 采样业务通道 RTT / P95 / 抖动与探测超时率；② 订阅 `DeviceStatusSignalRClient` 断连/重连事件统计近 15 分钟重连频次；③ 通过轻量 `DelegatingHandler` 挂载到 `IUrbanManagementApi`、`UrbanTusAttachmentClient`、`IUrbanAuthApi` 被动统计真实业务 HTTP 网络失败率与大包（≥50KB）有效上行吞吐（零额外流量）。
  - 通过纯静态/类型归属滞回评级算法（支持可配置专线阈值）输出 3 档在线质量（`Good` / `Degraded` / `Poor`）或 `Unknown`（采样不足），并生成简明中文诊断原因摘要，随 30 秒 `ClientHeartbeatPayload` 上报。
- **UrbanManagement (`repos/UrbanManagement`)**：
  - 在 `DeviceStatusHub` 新增极简无状态 `Ping(long clientTimestampMs)` 方法（零 IO，不碰 Redis/DB），向后兼容老版本客户端。
  - 扩展 `ClientHeartbeatDto`、`ClientConnectionCacheItem`、`ClientConnectionDto` 持久化与透传可空网络质量摘要（仅存 Redis，零 SQL Server 表结构变更、零 EF 热路径写入）；当连接离线或超过动态存活窗口时，投影状态自动收敛为 `Offline`，不残留离线前的良好信号。
  - 在 `ProjectIpcStatusAggregator` 扩展 `ProjectIpcSummaryDto`（单机 `networkStatus` + `networkDiagnostics`）及 `ProjectStatusSummaryDto`（项目级聚合 `networkStatus`，多机在线取最差档位），诚实区分 `V1` / `Legacy` 客户端为 `Unsupported`。
  - 在 Admin Vue 项目管理页（`ProjectListView.vue`）的**项目主列表**（「工控机」与「抓拍机」之间）与**展开的「项目下工控机明细」**均新增独立「网络」/「网络状态」列，统一展示 3 档信号强度图标（📶）及悬停诊断详情 Tooltip；**不触发告警**（不改变项目主表异常行高亮与「仅看异常」筛选逻辑）。

## Capabilities

### New Capabilities

- `ipc-network-quality-diagnostics`: 客户端面向业务中心专线的轻量常态网络质量采集、有界内存滑动窗口、业务 HTTP 被动观测、专线滞回 3 档评级与向后兼容探测降级。

### Modified Capabilities

- `client-session-heartbeat`: 在 2.0 心跳通道增加无载荷 `Ping` 往返探测端点与心跳网络质量字段透传，在 Redis 连接缓存中保存最新网络质量摘要并在离线/超时时收敛状态，保持 1.0 与 `legacy:` 兼容且无 EF 热路径写入。
- `admin-vue-workspace`: 扩展 `/api/admin/projects/status-summary` 项目与单机聚合 DTO 的网络质量字段，并在 Vue 项目管理页主列表与展开的工控机明细表新增 3 档信号强度独立列与悬停诊断详情（不触发告警与异常筛选）。

## Impact

- **受影响子仓库**：
  - `repos/MaterialClient`（`MaterialClient.Common`、`MaterialClient.Urban` 及对应单元测试）：新增纯内存网络采样/评级类型、`DelegatingHandler`、SignalR `Ping` 调用与心跳扩展；无 SQLite 架构变更，无 SQLite 写入。
  - `repos/UrbanManagement`（`UrbanManagement.Core`、`UrbanManagement.Admin` 及对应单元测试）：Hub `Ping`、Redis 缓存与聚合 DTO 扩展、Vue `ProjectListView.vue` 及 API 类型扩展；无 SQL Server 迁移。
- **配置与向后兼容**：新增可选配置项（专线 RTT/重连/滞回阈值均提供内置默认值，未配置时零侵入生效）；新 JSON 字段全部可空，老客户端（`V1` / `Legacy`）及旧 Redis 缓存条目反序列化无破坏；若客户端连上尚未升级 `Ping` 方法的旧服务端，静默降级跳过 `Ping` 不刷错误日志。
- **Git 工作流**：Mode A（Trunk-direct），实施阶段在 `repos/MaterialClient`、`repos/UrbanManagement` 及主仓切出同名分支 `add-ipc-network-quality-status`，验证通过后 squash 单提交合入各仓 trunk。
