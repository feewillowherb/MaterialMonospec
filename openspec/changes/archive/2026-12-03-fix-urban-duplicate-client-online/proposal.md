# Change Proposal: 修复 191 城管项目多设备重复在线与历史 ClientId 残留

## Why

2026-12-03 排查正式环境 191（Redis + SQL Server `ClientOnlineStatuses`）发现，城管项目管理列表大量项目出现「多设备同时在线（如 `在线 2/2`）」以及长期「部分离线（如 `异常 1/2`、`异常 1/3`）」，经现场数据与代码核查，共有四项根因叠加：

1. **Redis Key 格式升级未去重（同 `ClientId` 被重复计数）**：15:20 发版将连接缓存 Key 从 `{ProId}:{ClientId}` 升级为 `{ProId}:{ProductCode}:{ClientId}`，但 `__connection_registry__` 同时留存新旧两种 Key。`DeviceStatusService.GetRedisClientConnectionsAsync()` 遍历注册表直接累加结果，未按 `(ProId, ProductCode, ClientId)` 去重；在 1.0 实时在线窗口（`ClientTimeoutIntervalSeconds × 2 = 7200s`）内，同一 `ClientId`（如 `杭州中意机械设备有限公司新建厂房项目` 的 `DESKTOP-MA15UL8`）被统计为 2 台同时在线。
2. **同一物理工控机历史身份分裂（64 位机器码哈希 vs 裸机器名 vs `legacy:` vs V2 机器名-8位码）**：
   - 191 SQL `ClientOnlineStatuses` 表 44 个项目中已有 **14 个项目**存在 2~3 条不同 `ClientId`；
   - 发版前旧版 `um-ingest` 的 HTTP `/receive` 曾将 64 位 `SubmitMachineCode` 哈希写入在线状态（如 `e471e7f8...`、`98da1c74...`），与同机 SignalR 上报的裸机器名（`DESKTOP-ETME5LV`、`DESKTOP-FN60I88`）同时在线；
   - 曾使用旧版 `/Api/Post` 的项目在切换新版后仍残留离线 `legacy:<AccessCode>` 记录；
   - V2 客户端采用 `ClientIdentityResolver` 生成 `{MachineName}-{8位机器码}`（如 `LITHOPS-7ee9a79a`），未来 1.0 工控机陆续升级到 V2 后，若不抑制/清理旧裸机器名记录，每升级一台都会新增一条永久离线“幽灵工控机”。
3. **注册表缺少失效与旧格式 Key 清理**：`__connection_registry__` 只增不减，包含大量已过期 Key、测试 `e2e-*` Key 及无 `:{ProductCode}:` 的遗留 Key。
4. **缺少安全移除废弃离线工控机的运维能力**：对于真实更换主机或演示测试遗留的离线 `ClientId`（如 `DESKTOP-NH96BIF`），管理员无法在后台安全清理其 Redis 与 SQL 记录。

## What Changes

1. **连接查询按 `(ProId, ProductCode, ClientId)` 去重并清理遗留注册表 Key**：
   - `DeviceStatusService.GetRedisClientConnectionsAsync()` 按 `(ProId, ProductCode, ClientId)`（忽略大小写）合并重复条目：优先保留规范 Key（`{ProId}:{ProductCode}:{ClientId}`），其次取 `LastSeenAt ?? ConnectedAt` 最新者（时间戳相同时优先 `IsConnected = true`）。
   - 读取/维护 `__connection_registry__` 时自动剔除已在 Redis 过期缺失的 Key 以及已被规范 Key 取代的旧格式 Key（`{ProId}:{ClientId}`）。
   - `ProjectIpcStatusAggregator.Aggregate()` 增加同项目同 `ClientId` 防御性去重，确保同一实例永远只计一次。
2. **项目聚合层的历史分裂 `ClientId` 自动抑制规则（纯静态逻辑，不新增 DI 服务）**：
   - **抑制 64 位纯十六进制哈希 `ClientId`**：当同一 `(ProId, ProductCode)` 已存在任意非 64 位哈希的 `ClientId`（如 SignalR 机器名、V2 标识或 `legacy:`）时，聚合结果自动抑制旧版 HTTP 产生的 64 位哈希条目。
   - **抑制已被 V2 取代的离线裸机器名**：当同一 `(ProId, ProductCode)` 存在 `{HostName}-{8位十六进制}` 格式的 V2 条目，且存在同前缀 `{HostName}` 的**离线**条目时，聚合结果自动抑制该离线裸机器名条目（若裸名条目仍在线则保留）。
   - **抑制已被现代客户端取代的离线 `legacy:*` 条目**：当同一 `(ProId, ProductCode)` 存在任意非 `legacy:` 的 SignalR/2.0 客户端条目，且 `legacy:*` 条目为**离线**时，聚合结果自动抑制该离线 `legacy:*` 条目（若 `legacy:*` 仍在线则保留）。
3. **对齐 HTTP 称重接收的在线触摸规范**：更新 `device-online-status-persistence` 规范，明确 `ReceiveAsync` 仅对 `legacy:` 前缀的 `SubmitMachineCode` 触摸在线态，不再把非 `legacy:` 的 64 位机器码哈希写入在线状态。
4. **新增安全移除离线废弃工控机的服务与 Admin BFF 端点**：
   - 在 `IDeviceStatusService` / `DeviceStatusService` 中提供 `RemoveOfflineClientAsync(Guid proId, string clientId, int? productCode = null)`，仅允许移除当前**非在线**实例（若仍在线返回冲突拒绝），同步清理 Redis（新旧格式连接 Key、注册表项、设备详情中该 `ClientId` 消息、配置快照）及 EF（`ClientOnlineStatus` 与 `ClientDeviceOnlineStatus`）。
   - 在 `AdminBffEndpoints` 暴露 `DELETE /api/admin/projects/{proId:guid}/clients/{clientId}` 供运维/后续 Admin UI 调用。
5. **项目工控机/设备详情新增「客户端类型」字段（老客户端 / V1客户端 / V2客户端）**：
   - 在 `ClientConnectionDto` 透传 `HasHeartbeat`，在 `ProjectIpcSummaryDto` 新增 `clientType` 字段（枚举值 `Legacy` / `V1` / `V2`），并在 `ProjectListView.vue` 的「项目下工控机明细」（设备详情）中新增「客户端类型」列，分别展示为 **`老客户端`**、**`V1客户端`**、**`V2客户端`**，方便运维一眼识别现场升级进度与新老设备混跑状态。

## Capabilities

### Modified Capabilities

- `device-online-status-persistence`：明确 Redis 连接查询与项目聚合按 `(ProId, ProductCode, ClientId)` 去重与遗留 Key 清理、HTTP `ReceiveAsync` 仅触摸 `legacy:` 在线态、聚合层自动抑制已被取代的历史分裂 `ClientId`、设备详情输出客户端类型分类（`Legacy` / `V1` / `V2`），以及新增移除废弃离线工控机能力。

## Impact

- **受影响子仓库**：仅 `repos/UrbanManagement`（`UrbanManagement.Core`、`UrbanManagement.Admin`、`UrbanManagement.Core.Tests`）。
- **Git 工作流与分支约定**：按用户显式要求，本变更作为独立 OpenSpec change 管理，实施阶段在 `repos/UrbanManagement` 使用与 `fix-signalr-stale-status-replay` **相同的分支名 `fix-signalr-stale-status-replay`**（自 trunk 切出，验证通过后 squash 单提交合入主干）。
- **数据库兼容**：不改数据库表结构，无需新增 EF Core 迁移。
- **191 存量脏数据**：代码上线后即可消除重复计数与历史分裂条目展示；如需同时物理清理 191 Redis 旧格式 Key 与 SQL 历史 64 位哈希行，作为独立人工确认运维步骤执行。
