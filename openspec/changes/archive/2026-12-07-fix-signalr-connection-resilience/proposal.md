# Proposal: 加固 SignalR 断连状态落盘与客户端启动/会话注册韧性

## Why

在 191 生产环境对 SignalR 链路进行全量排查时，除重连循环不可重入缺陷外，又确认了 3 处同类连接边界缺陷：

1. **服务端断连状态写 Redis 被 `RequestAborted` 取消（UrbanManagement）**：`DeviceStatusHub.OnDisconnectedAsync` 触发时 `HttpContext.RequestAborted` 已取消。`DeviceStatusService.UpsertClientDisconnectedAsync` 内部调用 ABP `IDistributedCache` 时未提供独立的非取消 `CancellationToken`，ABP 默认回退到 `HttpContext.RequestAborted`，导致每次客户端断连时 5 处 Redis 读写全部抛 `OperationCanceledException`（191 `um-realtime` 48h 产生 80 条 `WRN`），`c:ClientConnection` 仍残留 `isConnected: true`，外设离线状态也无法即时同步。
2. **客户端 `StartAsync` 首次失败或停止重启后的状态边界（MaterialClient）**：`DeviceStatusSignalRClient.StartAsync()` 仅在首次 `HubConnection.StartAsync` 成功后才置 `_isStarted = true`，且未在启动前重置 `_isStopped = false`。若开机首次建连失败后被再次调用 `StartAsync()` 会覆盖 `_connection` 造成句柄泄漏；若 `StopAsync()` 后重新调用 `StartAsync()`，`_isStopped` 仍为 `true` 会导致后续断连不再触发重连循环。
3. **客户端重连后 `RegisterSessionAsync` 偶发失败不补发（MaterialClient）**：`ClientHeartbeatBackgroundWorker` 仅在收到 `SignalRConnectionRestoredEventData` 时发送一次 `RegisterSessionAsync`，若该次调用瞬时失败被捕获吞掉，后续每 30 秒定时心跳固定传 `registerSession: false`，导致在下次断连重连前远程日志、OTA 控制与远程抓拍能力一直处于未注册状态。

## What Changes

- **UrbanManagement**（`repos/UrbanManagement`）：
  - 在 `DeviceStatusService.UpsertClientDisconnectedAsync` 中创建独立的超时 `CancellationTokenSource`（非 `default` / 非 `CancellationToken.None`），透传至 `GetAsync`、`SetConnectionCacheAsync`、`UpdateConnectionRegistryAsync`、`MarkInstanceDevicesOfflineInCacheAsync`、`SetDeviceStatusCacheAsync`、`SetRegistryCacheAsync`，确保断连清理不受已取消的 `HttpContext.RequestAborted` 影响。
  - 新增单元测试验证在调用方处于已取消上下文时 `UpsertClientDisconnectedAsync` 仍能完整写入离线状态。
- **MaterialClient**（`repos/MaterialClient`）：
  - 在 `DeviceStatusSignalRClient.StartAsync()` 中加锁置 `_isStarted = true` 并重置 `_isStopped = false`，保证首次建连失败时不重复创建 `HubConnection`，且 `StopAsync()` 后再次 `StartAsync()` 可恢复自动重连。
  - 在 `ClientHeartbeatBackgroundWorker` 中维护 `_sessionRegistered` 状态标记：收到 `SignalRConnectionRestoredEventData` 时置 `false`，`RegisterSessionAsync` 成功后置 `true`；每轮 30 秒定时心跳若 `!_sessionRegistered` 自动补发 `RegisterSessionAsync`。
  - 补充对应单元测试。

## Capabilities

### New Capabilities

（无）

### Modified Capabilities

- `signalr-device-status-upload`：补充服务端断连缓存写入脱离请求取消令牌、客户端启动状态幂等与重启恢复、以及心跳会话注册自动补发的契约要求。

## Impact

- `repos/UrbanManagement`：
  - `src/UrbanManagement.Core/Services/DeviceStatusService.cs`
  - 对应单元测试
- `repos/MaterialClient`：
  - `src/MaterialClient.Common/Services/DeviceStatusSignalRClient.cs`
  - `src/MaterialClient.Urban/Backgrounds/ClientHeartbeatBackgroundWorker.cs`
  - `tests/MaterialClient.Common.Tests/Services/DeviceStatusSignalRClientReconnectTests.cs`
- 无数据库迁移、无协议字段变更、无配置变更。
