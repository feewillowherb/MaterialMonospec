# Design: 在线判定窗口与 Redis 保留期解耦

## Key Decisions

1. **Redis Key 保留期统一为 `OfflineRetentionDays`（7 天）**
   - `SetConnectionCacheAsync` 始终使用 `CreateOfflineCacheOptions()`（7 天 TTL），确保曾经接入过的工控机记录不会在 120 秒后被 Redis 蒸发。
   - `__connection_registry__` 与连接 Key 生命周期完全对齐（均为 7 天）。

2. **读取时实时计算在线状态（`ToConnectionDto` / `IsLiveConnectionActive`）**
   - `liveTtl = ResolveLiveTtl(options, item.ClientId, item.HasHeartbeat)`：
     - `legacy:*` → `LegacyLiveTtlMinutes`（默认 30 分钟）
     - `HasHeartbeat == true`（2.0 客户端）→ `HeartbeatLiveTtlSeconds`（默认 120 秒）
     - 其他（1.0 老客户端）→ `max(60, ClientTimeoutIntervalSeconds) × 2`（不变）
   - 若 `item.IsConnected == true` 且 `referenceTime = item.LastSeenAt ?? item.ConnectedAt` 距当前超过 `liveTtl`：
     - `IsLiveConnectionActive` 返回 `false`；
     - `ToConnectionDto` 输出 `IsConnected = false`、`DisconnectedAt = referenceTime + liveTtl`，保留 `ClientId`、`ProductCode`、`ProName`、`LastSeenAt`。
   - 前端 `ProjectIpcStatusAggregator` 收到 `IsConnected = false` 的记录后，准确汇总为 **`Offline`（离线）**，不会退化为 `Unregistered`（未安装）。

3. **心跳续期精确刷新 `LastSeenAt`**
   - `TouchOnlineAsync` 当 `hasHeartbeat == true` 时每次心跳均更新 `existing.LastSeenAt = now`，避免 `LastSeenThrottle` 导致有效窗口被压缩。
   - 若旧记录在逻辑上已超时（`!IsLiveConnectionActive(...)`），再次 `TouchOnlineAsync` 时视同重新上线，刷新 `ConnectedAt = now` 与 `DisconnectedAt = null`。
