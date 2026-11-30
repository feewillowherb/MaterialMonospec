# Change: 解耦客户端在线判定窗口与 Redis 缓存保留期，避免超时退化为「未安装」

## Why

当前 `DeviceStatusService` 将在线状态的 Redis Key 过期时间直接设为短存活窗口（2.0 心跳客户端 `120s`）。当客户端异常离线（强杀、断电、断网或服务端重启未触发 `OnDisconnectedAsync`）超过 `120s` 时，Redis 会**直接删除该连接 Key**。若此时 24 小时一次的 EF 快照任务尚未将该工控机落库到 `ClientOnlineStatuses`，`GetLiveClientConnectionsAsync()` 在 Redis 与数据库中均查不到记录，导致 Admin 页面把已注册工控机错误显示为 **「未安装」（`Unregistered`）** 而非 **「离线」（`Offline`）**。

## What Changes

- 修改 `repos/UrbanManagement/src/UrbanManagement.Core/Services/DeviceStatusService.cs`：
  - `SetConnectionCacheAsync` 统一使用 `OfflineRetentionDays`（默认 7 天）作为 Redis Key 存储保留期，不再因短在线 TTL 删除连接记录。
  - 新增静态判定方法 `IsLiveConnectionActive(ClientConnectionCacheItem item, SignalROptions options, DateTime nowUtc)`，按 `ResolveLiveTtl(options, item.ClientId, item.HasHeartbeat)`（2.0 心跳 `120s` / 1.0 老客户端 `ClientTimeoutIntervalSeconds × 2` / `legacy:` 30 分钟）与 `LastSeenAt ?? ConnectedAt` 实时计算在线状态。
  - `ToConnectionDto` 对已超过存活窗口的记录返回 `IsConnected = false` 与推导的 `DisconnectedAt`，保留 `ClientId`、`ProName`、`LastSeenAt`，使前端稳定显示 **「离线」** 而非「未安装」。
  - `TouchOnlineAsync` 在心跳续期时直接刷新 `LastSeenAt = now`，并在已超时记录重新接入时按重连重置 `ConnectedAt`。
- 补充 `repos/UrbanManagement/tests/UrbanManagement.Core.Tests/DeviceStatusLegacyLiveTtlTests.cs` 单元测试，覆盖 2.0 心跳超时转离线（保留记录）与 1.0 老客户端长窗口兼容。

## Capabilities

### Modified Capabilities
- `client-session-heartbeat`: 在线连接在 Redis 中按 `OfflineRetentionDays` 保留，超过协议对应的在线窗口后按「离线」输出而非删除 Key 退化为「未安装」。

## Impact

- **受影响子仓库**：仅 `repos/UrbanManagement`（`UrbanManagement.Core` 与单元测试）。
- **老客户端兼容性**：1.0 老客户端与 `legacy:` 的在线窗口判定不变；同时在超时后也能保留离线状态不丢记录。
- **分支模式**：Mode A（自 `main` 切出 `decouple-client-liveness-ttl-from-retention`，验证后 squash 合入 `main`）。
