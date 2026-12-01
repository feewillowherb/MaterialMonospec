## Why

Urban SignalR 在耗尽一轮重试窗口后，持久重连的「重置等待」当前以整小时为单位，最短也被钳制在 1 小时，对现场短暂断网或服务重启过长；需要以分钟粒度控制，并把默认重置等待缩短到半小时。

## What Changes

- 将持久重连重置等待从小时配置改为**分钟**配置（`ReconnectResetMinutes`）
- Urban / 共享默认值设为 **30 分钟**
- 运行时钳制最小值设为 **15 分钟**（低于该值按 15 处理）
- **BREAKING**：移除 `SignalRClientOptions.ReconnectResetHours` 与 `SignalR:ReconnectResetHours` 配置键；既有按小时的外部配置需改为分钟键

## Capabilities

### New Capabilities

（无）

### Modified Capabilities

- `client-configuration-defaults`: Urban SignalR 持久重连重置等待改为分钟默认 30，并约定最小值 15

## Impact

- 子仓库：`MaterialClient`（`SignalRClientOptions`、`MaterialClientConfigurationDefaults`、`MaterialClientUrbanModule`、`DeviceStatusSignalRClient`）
- 配置：`SignalR:ReconnectResetMinutes`；文档与 `client-configuration-defaults` 主规格
- 不影响 UrbanManagement / FdSoft.BasePlatform
