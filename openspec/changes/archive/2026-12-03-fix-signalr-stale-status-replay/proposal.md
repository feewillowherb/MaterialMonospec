# Change Proposal: 修复 SignalR 设备状态离线队列过期重放

## Why

2026-12-03 排查正式环境 191（`um-realtime-1`）后台日志发现，`DESKTOP-FN60I88`、`DESKTOP-MA15UL8` 在重连瞬间频繁触发服务端 `DeviceStatusHub.UploadStatus` 异常拒收：

```text
System.ArgumentException: Timestamp is out of range. Must be within ±24 hours of server time.
```

进一步比对同连接紧随其后的正常上报时间戳发现，两台工控机本地系统时钟是准确的（误差 < 1 秒），根因在客户端 `MaterialClient.Common` 的 `DeviceStatusSignalRClient`：

1. 离线或单次 `SendAsync` 异常时，携带当时 `Timestamp` 的 `DeviceStatusMessage` 会进入内存队列 `_messageQueue`。
2. `_messageQueue` 仅在下次 `OnConnectionRestoredAsync()`（重连）时才由 `FlushMessageQueueAsync()` 消费，且**没有任何过期时间过滤或按设备类型合并**。
3. 若消息入队后连接保持在线超过 24 小时（或停机/断网超过 24 小时），下次重连时会把 24 小时甚至数天前的陈旧状态原样重放给 191，直接触发服务端 ±24h 校验报错。
4. V2 新客户端（`MaterialClient.Urban`）虽然新增了无队列的 30 秒心跳通道（`ClientHeartbeatBackgroundWorker.SendHeartbeatAsync`），但仍复用公共层的 `DeviceStatusEventHandler` + `DeviceStatusSignalRClient.UploadStatusAsync`，同样受此缺陷影响。

设备在线状态是实时状态快照（最新态覆盖旧态），而非事务流水；重连后 `SignalRConnectionRestoredEventData` 与 `_republishTrigger.RepublishActiveStatuses()` 会立即上报当前实时状态，重放过期队列消息既无业务价值，还会污染状态并制造服务端错误日志。

## What Changes

1. **增加待发状态消息有效期（TTL）**：在 `SignalRClientOptions` 中新增 `MaxQueuedMessageAgeSeconds`（默认 `300` 秒，合法区间 `10..3600` 秒，远小于服务端 ±24h 窗口）；重连刷新队列或入队清理时，丢弃超过有效期的陈旧消息，不再调用 `UploadStatus`。
2. **按 `DeviceType` 合并待发状态（最新覆盖旧态）**：当断线或发送失败暂存 `DeviceStatusMessage` 时，同一 `DeviceType`（忽略大小写）仅保留最新一条状态消息，避免重连时回放大量陈旧的历史状态切换；队列总量仍受 `MessageQueueSize` 约束。
3. **抽取无 DI 依赖的内部缓冲类型**：将待发消息的入队、按 `DeviceType` 合并、容量裁剪、过期丢弃与取出逻辑封装为纯内存内部类型（不注册 DI），由 `DeviceStatusSignalRClient` 持有并调用，并在 `MaterialClient.Common.Tests` 补充单元测试覆盖过期丢弃、同设备覆盖合并、容量上限及配置边界。
4. **更新规格**：同步更新 `signalr-device-status-upload` 中关于离线缓存、重连刷新与可配置性的需求与场景。

## Capabilities

### Modified Capabilities

- `signalr-device-status-upload`：明确客户端离线状态缓存按 `DeviceType` 保留最新状态、增加 `MaxQueuedMessageAgeSeconds` 有效期配置、重连刷新时自动丢弃过期消息且不再重放超过有效期的历史状态。

## Impact

- **受影响子仓库**：仅 `repos/MaterialClient`（`MaterialClient.Common` 与 `MaterialClient.Common.Tests`）。`MaterialClient.Urban`（V2）、`MaterialClient`、`MaterialClient.Recycle`、`MaterialClient.SolidWaste` 共享 `MaterialClient.Common`，均自动受益。
- **服务端兼容性**：不修改 `repos/UrbanManagement`，完全兼容现有 `DeviceStatusHub.UploadStatus` 与 ±24h 校验契约。
- **Git 工作流模式**：Mode A（Trunk-direct），实施阶段在 `repos/MaterialClient` 自 trunk 创建同名分支 `fix-signalr-stale-status-replay`，验证通过后 squash 合入主干。
- **向后兼容**：`SignalR:MaxQueuedMessageAgeSeconds` 为可选配置项，未配置时使用默认值 `300` 秒，不影响现有 `appsettings.json`。
