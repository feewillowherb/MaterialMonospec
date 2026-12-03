# Design: 修复 SignalR 设备状态离线队列过期重放

## Context

### 生产证据（191 `um-realtime-1`）

- `2026-12-02 09:07:10`：`DESKTOP-MA15UL8` 重连瞬间上报 3 条 `Timestamp = 2026-11-28T01:49:28Z` 的消息（滞后 4 天），被服务端拒绝；此前在线时其时间戳与服务端误差仅 `0.28s`。
- `2026-12-03 02:02:09.450`：`DESKTOP-FN60I88` 重连瞬间上报 3 条 `Timestamp = 2026-12-01T18:02:09Z` 的消息（滞后 24 小时），被服务端拒绝；15ms 后（`02:02:09.465`）同连接发来的实时消息时间戳为 `2026-12-02T18:00:27Z`，时钟完全准确。
- `2026-12-03 14:05:56`：`DESKTOP-MA15UL8` 重连瞬间再次上报 3 条 `Timestamp = 2026-12-02T01:07:10Z` 的消息（滞后 29 小时），再次被服务端拒绝。

### 代码根因

在 `repos/MaterialClient/src/MaterialClient.Common/Services/DeviceStatusSignalRClient.cs` 中：

- `_messageQueue` 为 `ConcurrentQueue<DeviceStatusMessage>`，仅在 `OnConnectionRestoredAsync()` → `FlushMessageQueueAsync()` 时出队。
- 无论消息因断线入队还是在线期间单次 `SendAsync` 异常入队，只要未发生下一次重连，消息就会一直滞留在内存中；下次重连超过 24 小时后原样发送，必然触发 `UrbanManagement` 侧 `DeviceStatusService.ValidateMessage` 的 ±24h 校验异常。
- 此外，发送失败时 `FlushMessageQueueAsync()` 将消息重新入队且不检查是否过期，也会把陈旧状态继续留存到下一次重连。

## Goals / Non-Goals

### Goals

- 彻底消除客户端重连时向 `DeviceStatusHub.UploadStatus` 重放过期设备状态消息的问题（覆盖 V2 `MaterialClient.Urban` 及所有共享 `MaterialClient.Common` 的桌面端）。
- 同一 `DeviceType` 在离线缓冲期间仅保留最新状态，避免重连时回放已被覆盖的历史状态波动。
- 提供可配置且带安全边界的队列过期阈值（`SignalR:MaxQueuedMessageAgeSeconds`），确保永不超过服务端校验窗口。
- 以纯内存内部类型承接缓冲逻辑，提供确定性单元测试（支持注入当前 UTC 时间进行验证）。

### Non-Goals

- 不新增自动修改 Windows 系统时钟的功能（系统时钟漂移与本次问题无关，且受限于普通用户权限模型）。
- 不修改 `UrbanManagement` 服务端 ±24h 校验规则，不改动 V2 `ClientHeartbeatBackgroundWorker` 的 30 秒心跳协议。
- 不引入持久化离线存储（设备实时状态不需跨进程持久化）。

## Decisions

### Decision 1: 新增 `SignalRClientOptions.MaxQueuedMessageAgeSeconds`

- 在 `SignalRClientOptions` 中新增属性：
  ```csharp
  public int MaxQueuedMessageAgeSeconds { get; set; } = 300;
  ```
- 构造函数内与 `MessageQueueSize` 一致执行边界钳位/回退：合法范围为 `10..3600` 秒（10 秒 ~ 1 小时）；超出范围或 `<= 0` 时回退为默认值 `300` 秒（5 分钟）。
- 过期判断采用绝对时间差：`Math.Abs((nowUtc - message.Timestamp.ToUniversalTime()).TotalSeconds) > maxAgeSeconds`（同时防历史过期和异常未来时间戳；若 `message.Timestamp == default` 也视为无效/过期丢弃）。

### Decision 2: 抽取无 DI 的内部缓冲类 `PendingDeviceStatusBuffer`（遵循 `minimal-di` 与 `type-owned-methods`）

- 不注册为 ABP DI Service（纯内存状态容器，无外部 I/O 或 Repository）。
- 位置：`MaterialClient.Common/Services/PendingDeviceStatusBuffer.cs`（`internal sealed class PendingDeviceStatusBuffer`，若单文件简洁且 < 1000 行，亦可独立文件以便测试直接访问 `InternalsVisibleTo` 或作为同命名空间 internal 类型）。
- 核心数据结构与操作（线程安全 `lock`）：
  - 维护按 `DeviceType`（`StringComparer.OrdinalIgnoreCase`）去重、保留插入/更新顺序的最新消息集合，容量上限 `maxCapacity`（与 `MessageQueueSize` 对齐）。
  - `EnqueueResult Enqueue(DeviceStatusMessage message, DateTime nowUtc)`：
    - 先剔除已过期条目；若当前 `message` 本身已过期则直接丢弃并返回 `Enqueued = false`；
    - 若同 `DeviceType` 已存在缓冲条目，仅当新消息 `Timestamp >= 现有条目 Timestamp` 时替换为最新条目（并刷新顺序）；
    - 超出 `maxCapacity` 时按最旧条目淘汰（FIFO），并返回当前队列计数与告警标记（遵循 `> 0.8 * maxCapacity` 警告阈值）。
  - `DrainResult DrainFresh(DateTime nowUtc)`：
    - 原子清空缓冲，分离有效条目（按 `Timestamp` 升序）与被丢弃的过期条目数量，返回命名 `record`：
      ```csharp
      internal sealed record PendingStatusEnqueueResult(
          bool Enqueued,
          int CurrentCount,
          bool ExceededWarningThreshold,
          int EvictedCount);

      internal sealed record PendingStatusDrainResult(
          IReadOnlyList<DeviceStatusMessage> Messages,
          int DiscardedExpiredCount);
      ```
    - 严禁使用 C# tuple（遵循跨子仓库 `Record 替代 Tuple` 约定）。

### Decision 3: `DeviceStatusSignalRClient` 刷新与失败回退策略

- `UploadStatusAsync` 在连接未初始化、非 `Connected` 或 `SendAsync` 抛异常时，调用 `_pendingStatusBuffer.Enqueue(message, DateTime.UtcNow)`。
- `FlushMessageQueueAsync()`：
  1. 先调用 `_pendingStatusBuffer.DrainFresh(DateTime.UtcNow)` 一次性取出未过期且按 `DeviceType` 合并后的最新消息。
  2. 若 `DiscardedExpiredCount > 0`，记录一条汇总信息/调试日志（例如 `Discarded {Count} expired queued device status messages before flush.`），不逐条刷屏。
  3. 逐条调用 `SendAsync("UploadStatus", message)`；若某条发送失败，仅将**该条及剩余未发送且尚未过期**的消息通过 `Enqueue` 放回缓冲并中止本轮刷新，防止把已过期消息继续滞留。
- `OnConnectionRestoredAsync()` 保持现有调用顺序（`FlushMessageQueueAsync` → `SyncProjectLicenseFromServerAsync` → `SignalRConnectionRestoredEventData` → `RepublishActiveStatuses`），重连后不会再向 191 发出过期时间戳消息，随后实时心跳与 `RepublishActiveStatuses` 仍按既有逻辑立即同步最新设备状态。

## Risks / Trade-offs

- **短时间断网（< 5 分钟）**：缓冲中各 `DeviceType` 的最新状态仍会在重连时发送，兼容未接入 `_republishTrigger` 或 V2 心跳的宿主场景。
- **长时间断网或在线偶发失败后超过 5 分钟才重连**：旧消息在刷新时自动丢弃，由重连后的 `RepublishActiveStatuses()` 与 `ClientHeartbeatBackgroundWorker` 负责上报当前真实状态，不会丢失设备当前在线状态。
- **多项目/非 V2 共享影响**：`MaterialClient.Common` 被多个桌面端复用；保留 `MessageQueueSize` 配置与容量告警日志，确保既有配置与日志监控无破坏性变更。
