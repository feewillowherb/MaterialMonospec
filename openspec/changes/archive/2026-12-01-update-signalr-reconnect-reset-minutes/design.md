## Context

`MaterialClient.Urban` 在 SignalR 一轮重试耗尽后，若 `PersistentReconnect = true`，会等待 `ReconnectResetHours` 再开启新一轮尝试。当前属性以整小时为单位，运行时 `Math.Max(1, …)` 使最短等待为 1 小时，无法表达 30 分钟默认与 15 分钟下限。

配置路径：`SignalRClientOptions` → Urban Module 先写内置默认再 `Bind("SignalR")` → `DeviceStatusSignalRClient.ReconnectLoopAsync`。

## Goals / Non-Goals

**Goals:**

- 重置等待以分钟配置与计量
- 内置默认 **30** 分钟；运行时有效值不低于 **15** 分钟
- Urban 无 `SignalR` 段时仍自动启用 `PersistentReconnect` + 新默认

**Non-Goals:**

- 不改变 `ReconnectDelays` / `MaxReconnectAttempts` / `MessageQueueSize`
- 不做小时→分钟的配置自动换算兼容层
- 不改 UrbanManagement 服务端

## Decisions

1. **属性改名 `ReconnectResetMinutes`（int）**  
   - 替代 `ReconnectResetHours`，避免小数小时与配置歧义。  
   - 配置键：`SignalR:ReconnectResetMinutes`。  
   - 常量：`DefaultUrbanSignalRReconnectResetMinutes = 30`（替换 `…Hours`）。

2. **最小值在客户端钳制为 15**  
   - `DeviceStatusSignalRClient` 使用 `Math.Max(15, options.ReconnectResetMinutes)`，再 `TimeSpan.FromMinutes(...)`。  
   - 不在 Bind 时抛错；过小配置静默抬升，日志用分钟单位。

3. **不兼容旧键**  
   - 删除 `ReconnectResetHours`；现场若曾手写该键需改为分钟键。仓库内 `appsettings` 默认不包含该键。

## Risks / Trade-offs

- [现场仍写 `ReconnectResetHours`] → 被忽略并回落到 30；部署说明 / changelog 标明 **BREAKING**  
- [误配极大分钟数导致长等待] → 保持与原先「可配置上限由运维自行负责」一致，本 change 只约束下限

## Migration Plan

1. MaterialClient 合入后发布 Urban 客户端  
2. 若外部配置使用 `SignalR:ReconnectResetHours`，改为 `SignalR:ReconnectResetMinutes`（小时×60）  
3. 回滚：恢复旧属性与小时默认（不推荐；仅紧急路径）

## Open Questions

（无）
