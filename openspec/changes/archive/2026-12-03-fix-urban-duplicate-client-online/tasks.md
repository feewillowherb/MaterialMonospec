# Implementation Tasks: fix-urban-duplicate-client-online

> **Git Workflow 与分支约定**：Mode A（Trunk-direct），按用户明确指定，本变更在 `repos/UrbanManagement` 中与 `fix-signalr-stale-status-replay` **共用同一分支名 `fix-signalr-stale-status-replay`**（首次修改 `repos/UrbanManagement` 代码前自 trunk 切出 `fix-signalr-stale-status-replay`；验证通过后 squash 单提交合入主干）。
> **编码红线**：多值组合一律使用命名 `record`（禁止 tuple）；不新增冗余 DI 服务；纯识别/过滤规则用静态方法；写库操作使用 `[UnitOfWork]`。

## 1. Redis 去重与注册表清理 (`repos/UrbanManagement`)

- [x] 1.1 在 `src/UrbanManagement.Core/Services/DeviceStatusService.cs` 中更新 `GetRedisClientConnectionsAsync()`：
  - 使用内部命名 `record` 按 `(ProId, ProductCode, ClientId)`（忽略大小写）对 Redis 命中记录去重；
  - 优先保留规范 Key（`{ProId}:{ProductCode}:{ClientId}`），其次按 `LastSeenAt ?? ConnectedAt` 最新者与 `IsConnected == true` 优先；
  - 自动清理 `__connection_registry__` 中已过期（Redis miss）以及已被规范 Key 取代的旧格式 Key（`{ProId}:{ClientId}`）。
- [x] 1.2 在 `SnapshotLiveStatusToEfAsync()` 中基于去重后的连接结果执行快照，并跳过同项目已有非哈希客户端时的 64 位哈希条目，避免脏哈希被再次回写至 SQL。

## 2. 历史分裂 `ClientId` 聚合抑制 (`repos/UrbanManagement`)

- [x] 2.1 在 `src/UrbanManagement.Core/Services/DeviceStatusService.cs`（或静态 helper）中实现纯静态识别方法：
  - `IsLegacyMachineCodeHashClientId(string? clientId)`（恰好 64 位 ASCII 十六进制字符）；
  - `TryExtractV2MachineNamePrefix(string? clientId, out string machineNamePrefix)`（匹配 `{Prefix}-{8位十六进制}`）。
- [x] 2.2 更新 `src/UrbanManagement.Core/Models/ProjectIpcStatusSummaryDtos.cs` 中的 `ProjectIpcStatusAggregator.Aggregate()`：
  - 在每个 `ProId` 分组内先按 `ClientId`（忽略大小写）防御性去重；
  - 按设计文档应用规则 A（64 位哈希抑制）、规则 B（已被 V2 取代的离线裸机器名抑制）、规则 C（已被现代客户端取代的离线 `legacy:` 抑制），同时保证真实多工控机与仅含单一历史记录的项目不受误伤。

## 3. 设备详情客户端类型分类 (`repos/UrbanManagement`)

- [x] 3.1 在 `src/UrbanManagement.Core/Models/ClientConnectionDto.cs` 新增 `HasHeartbeat` 属性，并在 `DeviceStatusService.ProjectConnectionDto` 中透传 `ClientConnectionCacheItem.HasHeartbeat`（EF 离线兜底保持 `false`）。
- [x] 3.2 在 `src/UrbanManagement.Core/Models/ProjectIpcStatusSummaryDtos.cs` 中为 `ProjectIpcSummaryDto` 新增 `ClientType` 字段（JSON 属性 `clientType`，取值 `Legacy` / `V1` / `V2`），并实现纯静态判定方法 `ResolveClientType(ClientConnectionDto connection)`。
- [x] 3.3 更新 Admin Vue 前端：
  - `src/UrbanManagement.Admin/client/src/api/projects.ts` 为 `ProjectIpcSummaryDto` 增加 `clientType` 类型定义；
  - `src/UrbanManagement.Admin/client/src/views/ProjectListView.vue` 在展开行「项目下工控机明细」表格新增「客户端类型」列，映射显示 `老客户端` / `V1客户端` / `V2客户端`。

## 4. 安全移除废弃离线工控机 (`repos/UrbanManagement`)

- [x] 4.1 在 `src/UrbanManagement.Core/Models/ClientConnectionDto.cs`（或同模块 DTO 文件）新增 `RemoveOfflineClientResultDto`（命名 `record`）。
- [x] 4.2 在 `IDeviceStatusService` / `DeviceStatusService` 中实现 `[UnitOfWork] RemoveOfflineClientAsync(Guid proId, string clientId, int? productCode = null)`：
  - 若规范 Key 或旧格式 Key 仍处于在线状态，拒绝删除并返回 `RejectedBecauseOnline = true`；
  - 若离线，同步清理 Redis（规范/旧格式连接 Key、注册表项、该 `ClientId` 设备状态消息、配置快照）与 EF（`ClientOnlineStatus`、`ClientDeviceOnlineStatus`）。
- [x] 4.3 在 `src/UrbanManagement.Admin/AdminBffEndpoints.cs` 新增 `DELETE /api/admin/projects/{proId:guid}/clients/{clientId}`（支持可选 `productCode` 查询参数；在线冲突返回 `409 Conflict`，其余返回 `200 OK`）。

## 5. 单元测试与构建验证 (`repos/UrbanManagement`)

- [x] 5.1 扩展 `tests/UrbanManagement.Core.Tests/ProjectIpcStatusAggregatorTests.cs`，覆盖：
  - 同 `ClientId` 重复条目（新旧 Key 混入）合并为 1 条不双倍计数；
  - 同项目存在非哈希 `ClientId` 时抑制 64 位哈希，仅存在 64 位哈希时保留；
  - V2 `{HostName}-{8hex}` 存在时抑制离线 `{HostName}`，但保留在线 `{HostName}`，且不误伤 `ipc-north` / `ipc-south` 等普通多机命名；
  - 现代客户端存在时抑制离线 `legacy:*`，但保留在线 `legacy:*`；
  - `ClientType` 分类覆盖：`legacy:*` → `Legacy`、`HasHeartbeat=true` / `ProductCode=5002` / `{HostName}-{8hex}` → `V2`、普通 1.0 SignalR → `V1`。
- [x] 5.2 新增 `DeviceStatusService` 单测覆盖：
  - Redis 新旧格式 Key 去重优先规范 Key，且自动从 `__connection_registry__` 裁剪过期和旧格式 Key；
  - `RemoveOfflineClientAsync` 正常移除离线客户端，并拒绝移除在线客户端。
- [x] 5.3 运行 `dotnet test tests/UrbanManagement.Core.Tests/UrbanManagement.Core.Tests.csproj`（相关 23 条全部通过；`AdminSsoSessionTests` 存在主干既有失败）并确认 `UrbanManagement.Admin` 后端编译及 `client` 前端构建（`npm run build`）通过。

## 6. 生产 191 存量清理（人工确认闸门，发版后按需执行）

- [ ] 6.1 发版至 191 后，经用户确认再执行一次性只读核对与清理：删除 Redis 遗留无 `:5001:` 连接 Key，并按需清理 SQL `ClientOnlineStatuses` 中已废弃的 64 位哈希及旧测试机器记录。
