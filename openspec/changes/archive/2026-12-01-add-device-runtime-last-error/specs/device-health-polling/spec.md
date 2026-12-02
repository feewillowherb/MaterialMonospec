## ADDED Requirements

### Requirement: 外设运行态最后错误有界内存记录与截断上报

客户端 SHALL 在进程内存中有界地维护各外设端点的最后一次运行态错误，且不得将该错误写入 SQLite 设备配置（`SettingsEntity`）或配置快照（`ClientConfigSnapshotPayload`）。

#### Scenario: 超过长度上限时静默截断且使用本地时间
- **WHEN** 外设探活或运行期记录错误，且错误消息超过 256 个字符或错误代码超过 64 个字符
- **THEN** 系统 SHALL 静默截断错误消息至不超过 256 个字符、错误代码至不超过 64 个字符，不抛出异常且不丢弃状态上报
- **AND** `LastErrorAt` SHALL 记录为客户端本地时间（非 UTC）

#### Scenario: 内存占用有界不溢出
- **WHEN** 同一外设端点连续多次报错，或设备配置被移除后再次巡检
- **THEN** 运行态错误存储 SHALL 按 `(DeviceType, EndpointKey)` 仅覆盖保留最新 1 条记录，不累积历史列表
- **AND** 巡检完成时 SHALL 清理已不在当前配置中的旧端点记录，且总条目数 SHALL 受硬上限（100 条）保护

#### Scenario: 随 SignalR 即时上报与心跳周期携带
- **WHEN** 客户端上报设备健康快照（即时 `UploadStatus` 或周期性 `ClientHeartbeatPayload.Devices`）
- **THEN** `DeviceEndpointHealthItem` SHALL 在 `AdditionalData` JSON 中携带可选的 `lastError`、`lastErrorCode` 与 `lastErrorAt` 字段
- **AND** 服务端 `DeviceHealthDetailParser` 与 `ProjectIpcStatusAggregator` SHALL 兼容解析上述字段，并对未上报该字段的旧客户端保持向后兼容
