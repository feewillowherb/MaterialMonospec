# Tasks: isolate-client-status-by-product-code

## 1. Backend ProductCode Isolation (`repos/UrbanManagement`)

- [x] 1.1 在 `repos/UrbanManagement` 自 `main` 切出同名分支 `isolate-client-status-by-product-code`
- [x] 1.2 为 `ClientConnectionCacheItem` 与 `ClientConnectionDto` 增加 `ProductCode`（默认 `5001`）
- [x] 1.3 更新 `DeviceStatusService` 与 `IDeviceStatusService`，按 `(ProId, ProductCode, ClientId)` 隔离 Redis 在线连接键，缺省 `ProductCode` 归一为 `5001`
- [x] 1.4 更新 `DeviceStatusHub` 的 `RegisterSession`、`ClientHeartbeat`、`UploadStatus` 与 `OnDisconnectedAsync`，保留并透传 `ProductCode`
- [x] 1.5 更新 `ProjectIpcStatusAggregator.Aggregate` 与 `AdminBffEndpoints`（`/api/admin/projects/status-summary`）支持可选 `productCode` 过滤

## 2. Admin Frontend (`repos/UrbanManagement`)

- [x] 2.1 更新 `src/UrbanManagement.Admin/client/src/api/projects.ts` 与 `views/ProjectListView.vue`，按 `props.productCode` 查询项目在线状态汇总

## 3. Tests, Merge, Archive & Deploy

- [x] 3.1 更新 `DeviceStatusConnectionCacheKeyTests` 并补充 `ProjectIpcStatusAggregatorTests` 的多产品隔离与老客户端默认 `5001` 单元测试，运行后端与前端构建确认通过
- [x] 3.2 将 `repos/UrbanManagement` 的 `isolate-client-status-by-product-code` 分支 squash 合入 `main` 并清理临时分支
- [x] 3.3 运行 `openspec validate isolate-client-status-by-product-code --strict` 并归档变更（同步 specs）
- [x] 3.4 通过 `deploy-urban-lab-138` 部署到 138 并验证 `5001` / `5020` 隔离生效
