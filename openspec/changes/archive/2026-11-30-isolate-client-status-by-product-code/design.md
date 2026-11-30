# Design: 按 `ProductCode` 隔离在线状态与老客户端兼容

## Key Decisions

1. **缺省值归一（兼容 1.0 老客户端与旧 Redis 数据）**
   - 定义 `ClientConnectionCacheItem.DefaultProductCode = 5001`。
   - `DeviceStatusService.NormalizeProductCode(int? productCode)`：`productCode is > 0 ? productCode.Value : 5001`。
   - 老 1.0 客户端不发 `RegisterSession` / `ClientHeartbeat`，其 `UploadStatus` 与 `UrbanWeighingRecordAppService.ReceiveAsync` 均不传 `productCode`，自然归一为 `5001`。
   - Redis 中尚未过期的旧键 `{proId}:{clientId}` 对应的 JSON 无 `productCode` 字段，反序列化后 `ClientConnectionCacheItem.ProductCode` 自动取默认值 `5001`，`GetLiveClientConnectionsAsync` 仍能读出并归类到 `5001`，升级过程零中断。

2. **连接键与重连保护升级为三元组**
   - Redis 连接缓存键：`BuildConnectionCacheKey(Guid proId, string clientId, int? productCode = null)` → `"{proId}:{NormalizeProductCode(productCode)}:{clientId}"`。
   - `DeviceStatusHub._activeClientConnections` 键：`BuildActiveClientKey(proId, clientId, productCode)` → `"{normalizedProId}:{NormalizeProductCode(productCode)}:{clientId}"`。
   - `ConnectionProIdMapping` 记录 `ProductCode`，确保同连接先 `RegisterSession(5020)` 后 `UploadStatus` 时不会被重置回 `5001`，断开时也能精准离线对应 `(ProId, ProductCode, ClientId)`。

3. **Admin 状态汇总接口向后兼容**
   - `GET /api/admin/projects/status-summary?productCode=5001`：
     - `productCode` 可选；传值时 `ProjectIpcStatusAggregator.Aggregate(connections, devices, productCode)` 仅筛选 `NormalizeProductCode(c.ProductCode) == productCode.Value` 的连接。
     - 返回值仍为 `Dictionary<proId, ProjectStatusSummaryDto>`，前端仅需在 `getProjectStatusSummary(props.productCode)` 中透传当前页的 `productCode`。
