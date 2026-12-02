## ADDED Requirements

### Requirement: 只读配置视图关联展示外设运行态最后错误

`UrbanManagement` SHALL 在返回客户端只读配置快照时，从现有 Redis 设备状态缓存中拼接该客户端的外设运行态状态与最后错误，供管理端只读配置弹窗关联展示，且不得修改配置快照内容或 `ConfigHash`。

#### Scenario: 管理端只读配置接口返回运行态外设错误明细
- **WHEN** 管理员请求 `GET /api/admin/clients/{productCode}/{clientId}/config`
- **THEN** 响应 SHALL 在保留原有配置快照不变的前提下，附带该客户端从 Redis 设备状态缓存解析出的 `deviceStatuses`（包含 `deviceType`、`name`、`endpoint`、`isOnline`、`lastError`、`lastErrorCode`、`lastErrorAt`）
- **AND** 当无运行态错误记录时 SHALL 返回空列表或空字段，不影响配置快照展示

#### Scenario: 管理端只读配置弹窗展示摄像头与车牌识别最后错误
- **WHEN** 管理员打开客户端只读配置弹窗查看摄像头或车牌识别列表
- **THEN** 表格 SHALL 展示各设备对应的「最后错误」（含可选错误码、错误消息与发生时间），无错误时显示 `-`
- **AND** 弹窗仍保持只读，不提供配置编辑或下发操作
