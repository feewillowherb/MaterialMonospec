## ADDED Requirements

### Requirement: 重连循环可重复启动

`DeviceStatusSignalRClient` 在一次重连循环结束（包括重连成功、取消或达到非持久重试上限）后，SHALL 清理当前重连循环的运行状态与取消令牌资源，确保后续再次发生连接断开（`Closed` 事件）时能够重新启动新的重连循环，同时在同一时刻仍 MUST 防止并发启动多个重连循环。

#### Scenario: 首次重连成功后再次断连可重新启动重连循环

- **GIVEN** 客户端已通过重连循环恢复过一次连接并退出该轮重连循环
- **WHEN** 连接后续再次断开并触发 `Closed` 事件（且客户端未调用 `StopAsync()`）
- **THEN** `DeviceStatusSignalRClient` SHALL 启动新一轮重连循环并尝试重新建立连接
- **AND** 不得因上一轮遗留的 `CancellationTokenSource` 而静默跳过重连

#### Scenario: 活动重连循环运行期间忽略重复触发

- **GIVEN** 当前已有一轮重连循环正在执行中
- **WHEN** 再次触发重连启动请求
- **THEN** `DeviceStatusSignalRClient` SHALL 忽略重复启动请求，保持仅有一个活动重连循环
- **AND** 待该轮重连循环退出后，后续新的断连事件仍可再次启动重连循环

#### Scenario: 停止客户端后不再启动新的重连循环

- **GIVEN** 已调用 `DeviceStatusSignalRClient.StopAsync()`
- **WHEN** `Closed` 事件在停止过程中或停止后到达
- **THEN** 客户端 SHALL 取消活动重连循环并释放资源
- **AND** 不得启动新的重连循环
