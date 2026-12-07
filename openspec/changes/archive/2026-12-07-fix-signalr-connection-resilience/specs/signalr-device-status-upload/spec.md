## ADDED Requirements

### Requirement: 服务端断连缓存写入脱离请求取消令牌

服务端 `DeviceStatusService.UpsertClientDisconnectedAsync` 在 `DeviceStatusHub.OnDisconnectedAsync` 期间更新 Redis 连接缓存、连接注册表及外设离线状态时，MUST 使用独立于 `HttpContext.RequestAborted` 的未取消超时 `CancellationToken`，不得因连接已中止而取消断连状态落盘。

#### Scenario: 客户端断连时请求令牌已取消仍完成 Redis 离线状态写入

- **GIVEN** 客户端 SignalR 连接已断开且当前 `HttpContext.RequestAborted` 已处于取消状态
- **WHEN** `DeviceStatusHub.OnDisconnectedAsync` 调用 `DeviceStatusService.UpsertClientDisconnectedAsync`
- **THEN** 服务端 SHALL 使用独立未取消的 `CancellationToken` 执行 Redis 读写
- **AND** 将 `ClientConnectionCacheItem.IsConnected` 更新为 `false` 并写入 `DisconnectedAt`
- **AND** 将该客户端在缓存中仍为在线的外设状态标记为 `Offline`
- **AND** 不因 `RequestAborted` 触发 `OperationCanceledException`

### Requirement: 客户端启动状态幂等与停止后可恢复重连

`DeviceStatusSignalRClient.StartAsync()` SHALL 在创建 `HubConnection` 前原子性地标记启动状态并重置停止标记，确保首次建连失败时不会因重复调用覆盖连接实例，且在 `StopAsync()` 之后重新 `StartAsync()` 时能够恢复自动重连能力。

#### Scenario: 首次建连失败期间重复调用 StartAsync 不覆盖连接

- **GIVEN** 客户端首次调用 `StartAsync()` 建连失败并已进入重连循环
- **WHEN** 外部再次调用 `StartAsync()`
- **THEN** 客户端 SHALL 直接返回，不得创建新的 `HubConnection` 覆盖现有实例

#### Scenario: StopAsync 后重新调用 StartAsync 恢复重连能力

- **GIVEN** 客户端曾调用 `StopAsync()` 停止连接
- **WHEN** 再次调用 `StartAsync()` 并发生断连
- **THEN** 客户端 SHALL 重置停止标记并允许启动新的重连循环

### Requirement: 重连后会话注册失败自动补发

`ClientHeartbeatBackgroundWorker` SHALL 跟踪当前 SignalR 连接是否已成功完成 `RegisterSessionAsync`；当重连瞬间的会话注册失败时，后续周期心跳 MUST 自动补发 `RegisterSessionAsync` 直至成功。

#### Scenario: 重连瞬间 RegisterSessionAsync 失败后由周期心跳补发成功

- **GIVEN** SignalR 重连触发 `SignalRConnectionRestoredEventData`，但当次 `RegisterSessionAsync` 调用抛出瞬时异常
- **WHEN** 后续定时心跳周期触发且连接仍处于 `Connected` 状态
- **THEN** `ClientHeartbeatBackgroundWorker` SHALL 自动重新调用 `RegisterSessionAsync`
- **AND** 注册成功后标记当前连接已完成会话注册，后续周期心跳不再重复发送 `RegisterSessionAsync` 直至下一次重连
