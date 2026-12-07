# Proposal: 修复 DeviceStatusSignalRClient 重连循环不可重入缺陷

## Why

生产环境（191）工控客户端（`MaterialClient.Urban` v2.0.1，`DESKTOP-FN60I88-98da1c74`）在启用 `PersistentReconnect = true` 的情况下，于 2026-12-06 02:00:34 SignalR 断连后超过 36 小时未再发起任何重连，导致后台项目列表一直显示离线，而独立 HTTP 称重上报却正常持续工作。

排查 `DeviceStatusSignalRClient` 发现致命状态残留缺陷：`StartReconnectLoop()` 通过 `if (_reconnectCts != null && !_reconnectCts.IsCancellationRequested) return;` 防重入，但 `ReconnectLoopAsync()` 在重连成功退出（或异常退出、非持久模式达到上限退出）时从未清理 `_reconnectCts`。导致重连循环在整个进程生命周期内最多只能执行一次；首次通过重连循环恢复后，后续再次触发 `Closed` 事件时 `StartReconnectLoop()` 会直接静默返回，SignalR 长连接永久停止重连直至重启进程。

## What Changes

- 在 `DeviceStatusSignalRClient` 中修复重连循环生命周期管理：
  - 将 `ReconnectLoopAsync` 接收当前轮次创建的 `CancellationTokenSource`，并在 `try / finally` 中加锁清理：若 `_reconnectCts` 仍指向当前轮次实例，将其置为 `null` 并释放资源。
  - 确保后续任意次 `Closed` 事件（或再次触发重连）都能正常启动新的重连循环，同时保留同一时刻仅允许一个活动重连循环的防并发语义。
  - 保持 `StopAsync` / `DisposeAsync` 取消并清理活动重连循环的语义不变。
- 在 `MaterialClient.Common.Tests` 中新增单元测试，覆盖“首次重连循环成功退出后，再次断连仍可重新启动重连循环”以及“并发调用不重复启动”场景。

## Capabilities

### New Capabilities

（无）

### Modified Capabilities

- `signalr-device-status-upload`：补充客户端重连循环在完成或退出后必须释放状态、支持后续断连重复启动的契约要求。

## Impact

- 受影响子仓库：`repos/MaterialClient`
  - `src/MaterialClient.Common/Services/DeviceStatusSignalRClient.cs`
  - `tests/MaterialClient.Common.Tests/Services/DeviceStatusSignalRClientReconnectTests.cs`
- 无数据库变更、无协议变更、无配置文件变更，向后兼容现有 `SignalRClientOptions` 配置。
