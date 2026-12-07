# Tasks: fix-signalr-connection-resilience

## 1. 服务端断连缓存隔离取消令牌（`repos/UrbanManagement`）

- [x] 1.1 在 `src/UrbanManagement.Core/Services/DeviceStatusService.cs` 中为 `SetConnectionCacheAsync`、`SetDeviceStatusCacheAsync`、`SetRegistryCacheAsync`、`UpdateConnectionRegistryAsync`、`MarkInstanceDevicesOfflineInCacheAsync` 支持可选 `CancellationToken` 参数，并在 `UpsertClientDisconnectedAsync` 内使用独立的 10 秒超时 `CancellationTokenSource` 透传到所有 Redis 缓存读写。
- [x] 1.2 补充单元测试验证 `UpsertClientDisconnectedAsync` 向 `IDistributedCache` 传递非默认、未取消的 `CancellationToken` 并正确写入 `IsConnected = false` 及外设离线状态。

## 2. 客户端启动幂等与会话注册补发（`repos/MaterialClient`）

- [x] 2.1 修改 `src/MaterialClient.Common/Services/DeviceStatusSignalRClient.cs`，在 `StartAsync()` 建连前于 `_lock` 内原子校验 `_isStarted`、设置 `_isStarted = true` 并重置 `_isStopped = false`。
- [x] 2.2 修改 `src/MaterialClient.Urban/Backgrounds/ClientHeartbeatBackgroundWorker.cs`，增加线程安全的 `_sessionRegistered` 状态标记：重连恢复事件置 `0`，`RegisterSessionAsync` 成功后置 `1`，周期心跳中若为 `0` 则自动补发 `RegisterSessionAsync`。
- [x] 2.3 在 `tests/MaterialClient.Common.Tests/Services/` 中补充单元测试覆盖 `StartAsync` 停止后重启恢复重连、以及 `ClientHeartbeatBackgroundWorker` 会话注册失败后周期心跳自动补发。

## 3. 验证与 OpenSpec 校验

- [x] 3.1 运行 `repos/UrbanManagement` 对应单元测试与构建验证通过。
- [x] 3.2 运行 `repos/MaterialClient` 对应单元测试与构建验证通过。
- [x] 3.3 执行 `openspec validate fix-signalr-connection-resilience --strict` 确认通过。
