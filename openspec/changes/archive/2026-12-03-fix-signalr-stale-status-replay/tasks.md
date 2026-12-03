# Implementation Tasks: fix-signalr-stale-status-replay

> Git Workflow: **Mode A（Trunk-direct）**。首次修改 `repos/MaterialClient` 代码前，自 trunk 创建并切换到同名分支 `fix-signalr-stale-status-replay`；验收后 squash 单提交合入主干。

## 1. Configuration & Buffer Implementation (`repos/MaterialClient`)

- [x] 1.1 在 `src/MaterialClient.Common/Configuration/SignalRClientOptions.cs` 中新增 `MaxQueuedMessageAgeSeconds`（默认 `300`，注释说明合法范围 `10..3600` 秒）。
- [x] 1.2 在 `src/MaterialClient.Common/Services/PendingDeviceStatusBuffer.cs` 中实现无 DI 的内部线程安全缓冲类 `PendingDeviceStatusBuffer` 及命名结果记录 `PendingStatusEnqueueResult` / `PendingStatusDrainResult`（不使用 tuple），支持：
  - 按 `DeviceType`（忽略大小写）仅保留最新时间戳的状态消息；
  - 基于传入 `DateTime nowUtc` 与 `TimeSpan maxAge` 剔除过期或无效时间戳消息（包括 `default` 与超前/滞后超阈值）；
  - 保留 `MessageQueueSize` 容量上限（FIFO 淘汰最旧项）与 80% 警告阈值判断；
  - `DrainFresh(DateTime nowUtc)` 原子取出未过期条目并返回被丢弃的过期数量。
- [x] 1.3 更新 `src/MaterialClient.Common/Services/DeviceStatusSignalRClient.cs`：
  - 在构造函数中校验 `MaxQueuedMessageAgeSeconds`（非法值回退为 `300`）并初始化 `PendingDeviceStatusBuffer`；
  - `EnqueueMessage` 改用 `PendingDeviceStatusBuffer.Enqueue(message, DateTime.UtcNow)` 并保留 80% 容量告警；
  - `FlushMessageQueueAsync` 改用 `PendingDeviceStatusBuffer.DrainFresh(DateTime.UtcNow)`，存在过期消息时输出汇总日志；发送失败时仅将剩余未过期消息放回缓冲并中止本轮刷新。

## 2. Unit Tests (`repos/MaterialClient`)

- [x] 2.1 在 `tests/MaterialClient.Common.Tests/Services/PendingDeviceStatusBufferTests.cs` 中编写单元测试覆盖：
  - 超过 `maxAge`（含 24 小时以上、未来时间超阈值、`default` 时间戳）的消息在入队及 `DrainFresh` 时被丢弃并准确统计 `DiscardedExpiredCount`；
  - 同一 `DeviceType`（含大小写不同）多次入队时仅保留最新时间戳消息，不覆盖更新状态；
  - 达到容量上限时按 FIFO 淘汰最旧设备条目，超过 80% 返回告警标记；
  - `SignalRClientOptions.MaxQueuedMessageAgeSeconds` 边界回退（`<= 0`、`5`、`3601` 回退到 `300`，`10` 与 `3600` 保持原值）。

## 3. Build & Verification (`repos/MaterialClient`)

- [x] 3.1 在 `repos/MaterialClient` 运行相关单元测试（`dotnet test tests/MaterialClient.Common.Tests/MaterialClient.Common.Tests.csproj --filter PendingDeviceStatusBuffer`）并全部通过。
- [x] 3.2 验证 `src/MaterialClient.Urban/MaterialClient.Urban.csproj` 编译通过（若文件被占用则使用 `-o .build-verify`）。
- [x] 3.3 核对改动文件遵守 `AGENTS.md`（无 tuple、无冗余 DI、无中文标识符）。
