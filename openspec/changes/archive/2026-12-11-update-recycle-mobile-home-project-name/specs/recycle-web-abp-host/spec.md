## ADDED Requirements

### Requirement: Session API exposes bound project display name

`GET /api/session` SHALL 在已认证会话下返回用户名以及当前 `RecyclePersistence:BoundSourceProId` 对应 5020 `GovProject` 的展示名称（`ProName`）。项目归属 MUST 仍只由服务端绑定配置决定；请求体、查询或客户端字段 MUST NOT 选择项目。响应 MUST 使用命名类型字段，MUST NOT 使用 tuple。

#### Scenario: Authenticated session includes project name

- **WHEN** 带有效 `Recycle.Session` 的客户端调用 `GET /api/session`，且 `BoundSourceProId` 绑定到有效 5020 `GovProject`
- **THEN** 响应 SHALL 包含非空用户名对应字段与该项目的 `ProName`
- **AND** 响应 MAY 包含只读 `SourceProId` 供展示或诊断

#### Scenario: Binding missing does not invent a project name

- **WHEN** 带有效会话调用 `GET /api/session`，但绑定缺失或不是有效 5020 SourceProId
- **THEN** 响应 SHALL 仍可返回用户名
- **AND** 项目名称字段 SHALL 为空字符串
- **AND** 服务端 MUST NOT 用产品品牌文案填充项目名称字段
