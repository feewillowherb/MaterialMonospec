# Tasks: fix-signalr-reconnect-loop-reentry

## 1. 修复 MaterialClient 重连循环状态残留（`repos/MaterialClient`）

- [x] 1.1 修改 `src/MaterialClient.Common/Services/DeviceStatusSignalRClient.cs`，在 `StartReconnectLoop()` / `ReconnectLoopAsync()` 中将当前轮次 `CancellationTokenSource` 传入循环，并在 `try / finally` 中加锁清理 `_reconnectCts` 与活动任务引用后再释放 `CancellationTokenSource`。
- [x] 1.2 确保 `StopAsync()` 与 `DisposeAsync()` 在 `_lock` 内安全取消当前活动 `_reconnectCts`，避免与 `finally` 释放发生竞态。
- [x] 1.3 提供最小化的 `internal` 测试钩子（不改变公共接口与 DI 签名），使单元测试可直接驱动多轮断连与重连验证。

## 2. 单元测试与构建验证（`repos/MaterialClient`）

- [x] 2.1 新增 `tests/MaterialClient.Common.Tests/Services/DeviceStatusSignalRClientReconnectTests.cs`，覆盖：
  - 首次重连循环成功退出后，再次断连可启动第二轮重连循环并成功重连
  - 活动重连循环执行期间重复触发不会并发启动第二个循环
  - `StopAsync()` 后不再启动新的重连循环且无未处理异常
- [x] 2.2 运行 `dotnet test tests/MaterialClient.Common.Tests/MaterialClient.Common.Tests.csproj --filter DeviceStatusSignalRClientReconnectTests` 与 `dotnet build src/MaterialClient.Urban/MaterialClient.Urban.csproj` 验证全部通过。

## 3. OpenSpec 校验（主仓库）

- [x] 3.1 执行 `openspec validate fix-signalr-reconnect-loop-reentry --strict` 确认零错误。
