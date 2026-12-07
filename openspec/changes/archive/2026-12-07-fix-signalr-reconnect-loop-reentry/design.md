# Design: 修复 DeviceStatusSignalRClient 重连循环不可重入缺陷

## Context

`DeviceStatusSignalRClient` 管理 `HubConnection` 生命周期。当首次启动失败或 `HubConnection.Closed` 触发时，调用 `StartReconnectLoop()` 启动后台重连任务 `ReconnectLoopAsync`。

当前实现存在以下状态泄漏：

```csharp
private void StartReconnectLoop()
{
    lock (_lock)
    {
        if (_isStopped) return;
        if (_reconnectCts != null && !_reconnectCts.IsCancellationRequested) return;

        _reconnectCts = new CancellationTokenSource();
    }

    _ = ReconnectLoopAsync(_reconnectCts.Token);
}
```

`ReconnectLoopAsync` 在 `reconnected == true` 或达到非持久重试上限直接 `return` 时，没有清除 `_reconnectCts`。因此 `_reconnectCts` 长期保持非 `null` 且 `IsCancellationRequested == false`，导致下一次 `StartReconnectLoop()` 误判为“已有重连循环在运行”而直接返回。

## Decisions

1. **在 `ReconnectLoopAsync` 的 `finally` 块中按引用比对清理 `_reconnectCts`**
   - `StartReconnectLoop()` 在 `_lock` 内创建局部 `cts = new CancellationTokenSource()`，赋值给 `_reconnectCts = cts`，并把 `cts` 传入 `ReconnectLoopAsync(cts)`。
   - `ReconnectLoopAsync(CancellationTokenSource loopCts)` 使用 `try { ... } finally { ... }`：退出时在 `lock (_lock)` 内检查 `if (ReferenceEquals(_reconnectCts, loopCts)) { _reconnectCts = null; }`，随后 `loopCts.Dispose()`。
   - 这样既避免覆盖其他新启动的 CTS，又确保在任何退出路径（重连成功、取消、达到重试上限、未预期异常）后 `_reconnectCts` 都被清理，后续 `Closed` 事件可无障碍重入。

2. **`StopAsync` 与 `DisposeAsync` 安全协同**
   - `StopAsync()` 在 `lock (_lock)` 内设置 `_isStopped = true` 并取出当前 `_reconnectCts`（或调用 `Cancel()`），避免与 `finally` 中 `Dispose()` 发生竞态抛出 `ObjectDisposedException`。
   - 具体做法：`StopAsync` 与 `DisposeAsync` 在 `lock (_lock)` 内取走 `var cts = _reconnectCts; _reconnectCts = null;` 后调用 `cts?.Cancel()`，而在 `ReconnectLoopAsync` 的 `finally` 中仅当 `ReferenceEquals(_reconnectCts, loopCts)` 时清空，或由持有方统一安全 `Cancel` + `Dispose`（推荐：仅在 `finally` 中 `Dispose`，`StopAsync` 在 `lock` 内对 `_reconnectCts?.Cancel()` 调用，因为 `finally` 清除引用也在 `lock` 内，确保 `Cancel()` 不会碰到已 `Dispose` 的实例）。

3. **可测性设计**
   - 为避免单元测试依赖真实网络或反射 hack，给 `DeviceStatusSignalRClient` 增加 `internal` 钩子委托（如 `internal Func<CancellationToken, Task>? ReconnectConnectOverride` 或将 `ReconnectLoopAsync` 内部实际连接步骤抽取为 `internal` / `protected virtual` 方法，并暴露 `internal void TriggerReconnectForTesting()` 与 `internal Task? ActiveReconnectTask`），在不改变任何 `public` API 和 DI 签名的前提下，精确测试多轮“断连 → 重连成功 → 再次断连 → 再次重连成功”与并发防重入。

## Risks / Trade-offs

- **风险极低**：仅修改 `DeviceStatusSignalRClient` 内部重连循环的状态清理与可测试钩子，不改变 `HubConnection` 配置、不改变 `SignalRClientOptions`、不改变服务端协议。
- **并发安全性**：`Cancel()` 与 `_reconnectCts = null` 均在 `lock (_lock)` 内执行，`loopCts.Dispose()` 在锁外执行（此时引用已从 `_reconnectCts` 移除，不会有新线程再访问该 `loopCts`），彻底杜绝 `ObjectDisposedException`。
