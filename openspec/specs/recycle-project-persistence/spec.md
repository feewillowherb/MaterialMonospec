# recycle-project-persistence Specification

## Purpose
TBD - created by archiving change add-recycle-business-persistence. Update Purpose after archive.
## Requirements
### Requirement: 独立持久化和审计
系统 SHALL 使用 Recycle 独立表、DbContext 和迁移，同库同表，以 Guid 为新表主键并复用 ABP 完整审计和软删除字段；SHALL NOT 引入 PlantId 或照搬旧 Material 模型。

#### Scenario: 数据库升级
- **WHEN** 在已有 Urban 数据库执行 Recycle 迁移
- **THEN** 新增 Recycle 表且旧 Urban 业务数据不变，新记录含审计字段并可在重启后查询

### Requirement: 按 ProId 授权隔离
所有 Recycle 数据 SHALL 归属必填 ProId；服务 SHALL 校验可信项目权限及关联对象同项目；关联 SHALL 仅使用逻辑 Id，不创建 FK 或 EF 关系。

#### Scenario: 跨项目访问被拒绝
- **WHEN** 项目 A 的用户提交项目 B 的业务 Id 或材料/公司 Id
- **THEN** 系统拒绝读取或修改且项目 B 数据保持不变

### Requirement: 同库多项目
系统 SHALL 支持每个 ProId 维护自身资料及业务，不分库分表。

#### Scenario: 同名资料共存
- **WHEN** 两个项目分别创建同名材料和公司
- **THEN** 各自可保存且查询仅返回授权项目数据

### Requirement: Recycle 项目就绪验证

Recycle 联调环境 SHALL 使用有效的 5020 项目及可信 SourceProId，并验证已授权用户可以读取该项目业务台账。

#### Scenario: 有效项目已绑定

- **WHEN** 已应用 Recycle 迁移且授权用户访问已绑定的有效 5020 项目
- **THEN** 业务列表成功读取，仅返回该项目数据

#### Scenario: 项目缺失或绑定错误

- **WHEN** 配置项无法解析到有效 5020 项目
- **THEN** 业务请求返回明确的项目未绑定错误，且无业务记录写入

### Requirement: User-scoped multi-project resolution via BasePlatform PublicApi

`FdSoft.BasePlatform.PublicApi` SHALL expose `GET /api/ProjectCatalog/ListUserProjects` accepting `userId`, `roleProductCode` (default `5041`), and `projectProductCode` (default `5020`). The endpoint SHALL resolve corporations from active `JC_UserRole` rows matching `JC_Role.ProductId == roleProductCode`, directly include project-level corporations (`JC_Corporation.ProId != null`), automatically expand company-level corporations (`JC_Corporation.ProId == null`) to all active child projects where `JC_Corporation.RootCoId == corp.CoId`, and intersect with active `JC_ProductAuthority` rows matching `projectProductCode` and active `JC_Project` rows.

#### Scenario: Company-level role expands authorized 5020 projects

- **WHEN** a user has an active `5041` role on a company-level corporation (`ProId == null`, `CoId = C`) whose `RootCoId = C` has two active projects authorized for `5020`
- **THEN** `ListUserProjects` SHALL return both `5020` projects with their `proId` and `proName`

### Requirement: Recycle session stores and validates active project switching

`UrbanManagement.Recycle` SHALL resolve authorized `5020` projects for the authenticated `userId`, store the active project's `SourceProId` in the signed session cookie (`active_pro_id`), and expose `POST /api/session/switch-project` that verifies the requested `proId` belongs to the user's authorized project set before re-issuing the session cookie.

#### Scenario: Switching to an authorized project updates session context

- **WHEN** an authenticated user with access to projects A and B posts `{ "proId": B }` to `/api/session/switch-project`
- **THEN** the server SHALL re-issue the `Recycle.Session` cookie with `active_pro_id = B`
- **AND** subsequent requests to `/api/transports` and `/api/vehicles` SHALL read and write only project B data

#### Scenario: Switching to an unauthorized project is rejected

- **WHEN** an authenticated user posts a `proId` not in their authorized `5020` project set to `/api/session/switch-project`
- **THEN** the server SHALL return HTTP `403` and keep the existing active project unchanged

