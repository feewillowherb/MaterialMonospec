# Change: 按 `ProductCode` 隔离客户端在线状态并兼容 1.0 老客户端

## Why

同一个项目（`SourceProId`）可以同时开通多个产品（例如城管 `5001` 与资源化 `5020`）。当前 `DeviceStatusHub` 收到 2.0 客户端 `RegisterSession` / `ClientHeartbeat` 携带的 `ProductCode` 后直接丢弃，Redis 在线连接键与 Admin 的 `/api/admin/projects/status-summary` 汇总接口均仅以 `ProId` 为键，导致只启动城管（`5001`）工控机时，资源化（`5020`）项目列表中的同项目行也错误显示在线。

同时，历史上所有 1.0 老客户端（仅发送 `UploadStatus` 或经称重上报保活，未携带 `ProductCode`）均属于城管（`5001`），需要在不修改任何老客户端的前提下平滑兼容。

## What Changes

- 在 `repos/UrbanManagement/src/UrbanManagement.Core`：
  - `ClientConnectionCacheItem` 与 `ClientConnectionDto` 增加 `ProductCode` 属性（默认值 `5001`，反序列化旧 Redis 数据自动兼容）。
  - `DeviceStatusService` 增加 `NormalizeProductCode(int? productCode)`（缺省或 `<= 0` 归一为 `5001`），将 Redis 在线连接键升级为 `{proId}:{productCode}:{clientId}`，并在 `UpsertClientConnectedAsync`、`TouchOnlineAsync`、`UpsertClientDisconnectedAsync`、`HandleHeartbeatAsync` 中透传和持久化 `ProductCode`。
  - `DeviceStatusHub` 在 `ConnectionProIdMapping` 和 `_activeClientConnections` 中记录 `ProductCode`：`RegisterSession` 与 `ClientHeartbeat` 透传 `ProductCode`，`UploadStatus` 复用同连接已记录的 `ProductCode`（无记录时默认 `5001`），`OnDisconnectedAsync` 按 `(ProId, ProductCode, ClientId)` 精准离线。
  - `ProjectIpcStatusAggregator.Aggregate` 新增可选参数 `int? productCode = null`，传入时仅聚合对应 `ProductCode` 的连接，不传时保持全量聚合向后兼容。
- 在 `repos/UrbanManagement/src/UrbanManagement.Admin`：
  - `GET /api/admin/projects/status-summary` 新增可选查询参数 `productCode` 并透传给 `ProjectIpcStatusAggregator.Aggregate`。
  - 前端 `api/projects.ts` 与 `views/ProjectListView.vue` 按当前页面 `props.productCode`（`5001` / `5020`）查询状态汇总。
- 在 `repos/UrbanManagement/tests/UrbanManagement.Core.Tests`：
  - 更新 `DeviceStatusConnectionCacheKeyTests` 并补充 `ProjectIpcStatusAggregatorTests`，验证 `5001` / `5020` 隔离及 1.0 老客户端默认归属 `5001`。

## Capabilities

### Modified Capabilities
- `client-session-heartbeat`: 在线连接追踪与聚合按 `(ProId, ProductCode, ClientId)` 隔离；未携带 `ProductCode` 的 1.0 老客户端及存量缓存默认归属 `5001`。

## Impact

- **受影响子仓库**：仅 `repos/UrbanManagement`（后端 Core / Admin BFF / Realtime 与 Admin Vue 前端）。
- **老客户端兼容性**：无需修改老客户端；未传 `ProductCode` 的老客户端与 Redis 存量旧键自动归类为 `5001`。
- **分支模式**：Mode A（自 `main` 切出 `isolate-client-status-by-product-code`，验证后 squash 合入 `main`）。
