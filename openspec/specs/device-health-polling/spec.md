# device-health-polling Specification

## Purpose
TBD - created by archiving change enhance-device-health-and-camera-polling. Update Purpose after archive.
## Requirements
### Requirement: 摄像头、LPR 与道闸 IO 定时健康巡检

客户端 SHALL 定期巡检已配置的摄像头、车牌识别设备与道闸 IO 状态，并发布结构化健康快照。LPR 健康 `AdditionalData` items **SHALL NOT** be required to carry `siteType` / `urbanSiteType`；场地与站点由 ClientConfigSnapshot 提供。

#### Scenario: 摄像头定时巡检与多路明细聚合
- **WHEN** 定时巡检周期到达且客户端配置了多路摄像头
- **THEN** 系统 SHALL 逐路调用 `IHikvisionService.IsOnline` 探测连通性
- **AND** 若全部在线则聚合状态为 `Online`，部分在线为 `Degraded`，全部离线为 `Offline`
- **AND** 系统 SHALL 在 `AdditionalData` 中以结构化 JSON 携带 `onlineCount`、`totalCount` 与每路 `name`、`endpoint`、`isOnline`、`detail`

#### Scenario: 道闸 IO 纳入统一设备健康上报
- **WHEN** 客户端存在启用 `EnableGateIo` 的车牌识别配置
- **THEN** 系统 SHALL 结合 `IGateIoControlService.GetHealthSnapshot()` 与关联 LPR 在线状态生成 `DeviceType = "GateIo"` 的健康快照并上报
- **WHEN** 客户端未配置任何 `EnableGateIo` 设备
- **THEN** 系统 SHALL 不上报 `GateIo` 离线告警，避免无道闸站点产生误报

#### Scenario: LPR health items do not require site fields
- **WHEN** 客户端巡检车牌识别设备并生成结构化 `AdditionalData`
- **THEN** items MAY omit `siteType` and `urbanSiteType`
- **AND** Admin 场地/站点展示 SHALL NOT depend on these health fields

### Requirement: 服务端支持 GateIo 与结构化明细解析

服务端与 Admin SHALL 接受 `GateIo` 设备类型与 `Degraded` 状态，并解析展示多路外设明细与异常筛选视图。

#### Scenario: Admin 设备详情弹窗展示多路明细与异常筛选
- **WHEN** 管理员在项目管理页打开设备详情弹窗
- **THEN** 弹窗 SHALL 正确显示 `GateIo`（道闸IO）与 `Degraded`（部分离线）状态
- **AND** 当 `AdditionalData` 包含结构化 `items` 时 SHALL 列出每路设备的名称、地址与在线/离线状态
- **AND** 管理员 SHALL 可切换「仅看异常」筛选视图以快速定位离线或部分离线设备
- **AND** 对 1.0 客户端无结构化 `AdditionalData` 的记录 SHALL 正常降级展示基础状态，不报错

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

