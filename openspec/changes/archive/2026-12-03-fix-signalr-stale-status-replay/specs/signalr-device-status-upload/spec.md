# Delta Specification: SignalR Device Status Upload

## MODIFIED Requirements

### Requirement: 设备状态上报

桌面端 SHALL 通过 ILocalEventBus 订阅设备状态变化事件，将事件转换为包含 ProId 和 ProName 的 SignalR 消息发送至服务端；在连接断开或发送失败时 MUST 按 `DeviceType` 仅缓冲未过期的最新状态消息。

#### Scenario: 订阅设备状态事件

- **WHEN** MaterialClient 应用初始化
- **THEN** `DeviceStatusEventHandler` SHALL 注册为 ITransientDependency
- **AND** 实现 `ILocalEventHandler<DeviceStatusChangedEventData>` 接口
- **AND** 自动订阅所有设备状态变化事件

#### Scenario: 处理设备状态事件

- **假设** 设备状态事件包含设备类型和在线状态
- **WHEN** `DeviceStatusEventHandler` 接收到 `DeviceStatusChangedEventData` 事件
- **THEN** 处理器 SHALL 从 `ILicenseService.GetCurrentLicenseAsync()` 读取 LicenseInfo
- **AND** 设置 `ProId` 为 `LicenseInfo.ProjectId.ToString()`（主键）
- **AND** 设置 `ProName` 为 `LicenseInfo.ProName`（展示名称）
- **AND** 设置 `ClientId` 为本地机器码或配置值
- **AND** 设置 `DeviceType` 为事件中的设备类型
- **AND** 设置 `Status` 为 "Online" 或 "Offline"
- **AND** 设置 `Timestamp` 为当前 UTC 时间
- **AND** 调用 `DeviceStatusSignalRClient.UploadStatusAsync()`

#### Scenario: 发送状态消息至服务端

- **假设** SignalR 连接状态为 Connected
- **WHEN** `DeviceStatusSignalRClient.UploadStatusAsync()` 被调用
- **THEN** 客户端 SHALL 调用 HubConnection.SendAsync()
- **AND** 方法名为 "UploadStatus"
- **AND** 参数为序列化后的 `DeviceStatusMessage`
- **AND** 发送成功后返回

#### Scenario: 连接断开时按设备类型缓存最新状态消息

- **假设** SignalR 连接状态为 Disconnected 或 Reconnecting
- **WHEN** `DeviceStatusSignalRClient.UploadStatusAsync()` 被调用
- **THEN** 客户端 SHALL 将未过期的消息写入内存缓冲
- **AND** 同一 `DeviceType`（忽略大小写）SHALL 仅保留时间戳最新的状态消息，覆盖已被取代的历史状态
- **AND** 缓冲最大容量默认为 100 条（受 `SignalR:MessageQueueSize` 约束）
- **AND** 超过容量时移除最旧消息（FIFO）
- **AND** 记录警告日志

### Requirement: 自动重连机制

客户端 SHALL 实现指数退避重连策略，在网络中断或服务重启场景下自动恢复连接，并在重连刷新缓冲时 MUST 丢弃超过有效期的陈旧设备状态消息，不得向服务端重放过期状态。

#### Scenario: 检测连接断开

- **WHEN** HubConnection 触发 `Closed` 事件
- **THEN** `DeviceStatusSignalRClient` SHALL 更新连接状态为 Disconnected
- **AND** 启动重连任务
- **AND** 记录警告日志

#### Scenario: 指数退避重连

- **假设** 连接已断开
- **WHEN** 重连任务执行
- **THEN** 客户端 SHALL 首次重连延迟 0 秒立即尝试
- **AND** 后续重连延迟按指数增长：0s、2s、10s、30s
- **AND** 最大延迟不超过 60 秒
- **AND** 每次重连前记录调试日志

#### Scenario: 重连成功仅刷新未过期最新状态

- **假设** 连接处于 Reconnecting 状态，或内存缓冲中滞留了断线/发送失败期间的状态消息
- **WHEN** HubConnection 成功重新连接
- **THEN** 客户端 SHALL 更新连接状态为 Connected
- **AND** 清空重连计数器
- **AND** 刷新缓冲前 SHALL 丢弃时间戳超出 `SignalR:MaxQueuedMessageAgeSeconds` 有效期的陈旧消息，不得调用 `UploadStatus` 重放过期消息
- **AND** 若存在被丢弃的过期消息，SHALL 记录汇总日志包含丢弃数量
- **AND** 仅发送未过期且按 `DeviceType` 合并后的最新状态消息（如有）
- **AND** 记录信息日志

#### Scenario: 重连刷新遇到发送失败时不回放过期消息

- **假设** 重连刷新期间 `SendAsync("UploadStatus", ...)` 抛出异常
- **WHEN** 客户端中止本轮刷新并重新暂存未发送消息
- **THEN** 客户端 SHALL 仅将仍处于 `SignalR:MaxQueuedMessageAgeSeconds` 有效期内的未发送消息放回缓冲
- **AND** SHALL 丢弃已过期的消息

#### Scenario: 重连失败达到上限

- **假设** 连续重连失败 10 次
- **WHEN** 重连任务执行第 11 次尝试
- **THEN** 客户端 SHALL 停止自动重连
- **AND** 更新连接状态为 Disconnected
- **AND** 记录错误日志
- **AND** 触发 `ConnectionFailed` 事件

#### Scenario: 应用关闭时停止重连

- **WHEN** 应用正在关闭（`CancellationToken` 被取消）
- **THEN** 重连任务 SHALL 检测到取消信号
- **AND** 立即退出重连循环
- **AND** 不再尝试新的连接

### Requirement: 可配置性

系统 SHALL 支持通过配置文件调整关键参数（包含 `SignalR:MaxQueuedMessageAgeSeconds` 离线状态消息最大存活时间），无需重新编译即可适配不同环境。

#### Scenario: 配置服务端 URL

- **WHEN** MaterialClient 应用启动
- **THEN** 系统 SHALL 从 `appsettings.json` 读取 `SignalR:ServerUrl` 配置
- **AND** 默认值为 `"http://localhost:5000/hubs/devicestatus"`
- **AND** 支持完整 URL 格式（包含协议和路径）

#### Scenario: 配置重连参数

- **WHEN** DeviceStatusSignalRClient 初始化
- **THEN** 系统 SHALL 从配置读取重连参数
- **AND** `SignalR:ReconnectDelays` 为数组格式 `[0, 2, 10, 30]`
- **AND** `SignalR:MaxReconnectAttempts` 默认为 10
- **AND** 配置无效时使用默认值

#### Scenario: 配置消息队列大小

- **WHEN** DeviceStatusSignalRClient 初始化
- **THEN** 系统 SHALL 从配置读取队列大小限制
- **AND** `SignalR:MessageQueueSize` 默认为 100
- **AND** 配置值必须大于 0 且不超过 1000
- **AND** 超出范围时使用默认值

#### Scenario: 配置离线状态消息最大存活时间

- **WHEN** DeviceStatusSignalRClient 初始化
- **THEN** 系统 SHALL 从配置读取 `SignalR:MaxQueuedMessageAgeSeconds`
- **AND** 默认值为 `300`（5 分钟）
- **AND** 合法范围为 `10` 到 `3600` 秒（严格小于服务端 ±24 小时校验窗口）
- **AND** 配置值小于 `10` 或大于 `3600` 时回退使用默认值 `300`

#### Scenario: 配置服务端 CORS

- **WHEN** UrbanManagement 应用启动
- **THEN** 系统 SHALL 从配置读取允许的来源
- **AND** `SignalR:AllowedOrigins` 为数组格式
- **AND** 默认包含 `http://localhost:*` 和 `http://127.0.0.1:*`
- **AND** 空数组时拒绝所有跨域请求
