# Design: 加固 SignalR 断连状态落盘与客户端启动/会话注册韧性

## Context

本次变更覆盖同一条 SignalR 设备状态与控制链路上的 3 个边界问题，分别位于 `UrbanManagement` 服务端与 `MaterialClient` 客户端。

## Decisions

### 1. 服务端断连 Redis 写入脱离 `HttpContext.RequestAborted`

- **问题根源**：ABP `IDistributedCache<T>` 在收到 `token == default || token == CancellationToken.None` 时，会经 `ICancellationTokenProvider.FallbackToProvider(token)` 回退到 `HttpContext.RequestAborted`。在 `DeviceStatusHub.OnDisconnectedAsync` 中，连接已关闭，`RequestAborted` 必然处于已取消状态。
- **方案**：在 `DeviceStatusService.UpsertClientDisconnectedAsync` 内创建局部 `using var disconnectCts = new CancellationTokenSource(TimeSpan.FromSeconds(10));`，将 `disconnectCts.Token` 作为显式参数传入 `GetAsync`、`SetConnectionCacheAsync`、`UpdateConnectionRegistryAsync`、`MarkInstanceDevicesOfflineInCacheAsync`、`SetDeviceStatusCacheAsync`、`SetRegistryCacheAsync`。
- **优势**：
  - `disconnectCts.Token` 非 `default` 且 `CanBeCanceled == true`、`IsCancellationRequested == false`，ABP 不会回退到 `RequestAborted`。
  - 10 秒超时上限避免 Redis 异常时无限阻塞断连清理。
  - 不修改 `DeviceStatusService` 或 `DeviceStatusHub` 构造函数签名，零破坏性。

### 2. 客户端 `StartAsync` 状态机幂等与停止后可重启

- 在 `DeviceStatusSignalRClient.StartAsync()` 校验配置后、创建 `HubConnection` 前，在 `lock (_lock)` 内检查 `if (_isStarted) return;`，随即置 `_isStarted = true; _isStopped = false;`。
- 若后续首次 `_connection.StartAsync` 抛出异常，进入 `StartReconnectLoop()` 时 `_isStarted` 已为 `true`，可防止重复调用 `StartAsync()` 覆盖 `_connection`；若先调用 `StopAsync()`（`_isStopped = true; _isStarted = false;`）再调用 `StartAsync()`，`_isStopped` 会被正确重置为 `false`。

### 3. 客户端 `ClientHeartbeatBackgroundWorker` 会话注册自动补发

- 在 `ClientHeartbeatBackgroundWorker` 中增加 `private int _sessionRegistered;`（使用 `Volatile.Read` / `Interlocked.Exchange` 保证线程安全，0 表示未注册，1 表示已注册）。
- 收到 `SignalRConnectionRestoredEventData` 时先置 `Interlocked.Exchange(ref _sessionRegistered, 0)`，再调用 `SendSessionAndHeartbeatAsync(forceRegisterSession: true, ...)`。
- 在 `SendSessionAndHeartbeatAsync` 中计算 `var shouldRegisterSession = forceRegisterSession || Volatile.Read(ref _sessionRegistered) == 0;`；仅在 `RegisterSessionAsync` 成功返回后置 `Interlocked.Exchange(ref _sessionRegistered, 1)`。
- 若重连瞬间 `RegisterSessionAsync` 抛异常，`_sessionRegistered` 保持 `0`，下一轮 30 秒定时心跳自动补发，直至注册成功。

## Risks / Trade-offs

- 服务端 `disconnectCts` 10s 超时后若 Redis 仍不可用，行为与现有 `hideErrors` 保护一致，不影响其他连接。
- 客户端 `RegisterSessionAsync` 在服务端是幂等 upsert（按 `ClientId`/`ConnectionId` 覆盖注册），定时补发无副作用。
