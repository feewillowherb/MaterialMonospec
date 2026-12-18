## Why

当前 `UrbanManagement.Recycle` 通过环境变量 `RecyclePersistence:BoundSourceProId` 将整个进程写死在单一 `5020` 项目上，无法支撑多客户共用一套 Recycle Web，也无法让拥有多个资源化项目权限的账号在同一站点内切换项目；且 PC 顶栏右上角未展示当前项目名称（`ProName`），当 `BoundSourceProId` 未匹配时业务接口直接抛出 500。

## What Changes

- **BasePlatform PublicApi**：在 `ProjectCatalogController` 新增服务间只读接口 `GET /api/ProjectCatalog/ListUserProjects`，严格按 `JC_Role.ProductId = 5041` 查用户的 `JC_UserRole` → `JC_Corporation` 授权（公司级 `CoId` 当 `ProId` 为空时自动展开 `RootCoId == CoId` 下的所有项目），再与 `JC_ProductAuthority`（`ProductCode = 5020`）及 `JC_Project` 取交集返回授权项目列表。
- **UrbanManagement.Recycle 后端**：
  - 登录后按 `UserId` 拉取授权 5020 项目列表（并与本地 `GovProjects` 有效 5020 行求交集），默认选中首个项目写入 `Recycle.Session` Cookie 的 `active_pro_id` Claim；
  - 扩展 `GET /api/session` 返回 `activeProId`、`projectName` 与 `projects` 列表；新增 `POST /api/session/switch-project`（服务端校验目标 `proId` 属于该用户已授权集合，通过后重签 Cookie）；
  - 改造 `IRecycleProjectContext`：优先读取当前 HTTP 会话的 `active_pro_id`（仍保留 `BoundSourceProId` 作为无会话或显式兜底）；
  - 手机扫码一次性 Ticket 携带 PC 当前选中的 `active_pro_id`，扫码登录后保持同一项目上下文。
- **UrbanManagement.Recycle 前端（PC + Mobile H5）**：
  - PC 顶栏右上角（`Shell.vue`）展示当前 `ProName`：多项目时提供宽弹层可搜索下拉切换器，单项目时只读徽标展示，零项目时展示友好引导提示；切换项目后自动刷新当前业务页；
  - Mobile H5（`MobileHome.vue` / `MobileProfile.vue`）在多项目时支持点击项目卡片唤起底部切换面板。

## Capabilities

### New Capabilities

### Modified Capabilities

- `recycle-project-persistence`: 支持基于 BasePlatform 用户授权的动态多项目上下文与项目切换（替代对单项目 `BoundSourceProId` 的硬绑定）。
- `recycle-mobile-session-display`: 扩展 `/api/session` 输出多项目列表与切换能力，PC 右上角与手机端同步展示并切换当前 `ProName`。

## Impact

- `repos/FdSoft.BasePlatform.PublicApi`：`ProjectCatalogController.cs` 新增 `ListUserProjects` 端点与 DTO。
- `repos/UrbanManagement`：`UrbanManagement.Core`（PublicApi 客户端、项目上下文）、`UrbanManagement.Recycle`（SSO 会话 Cookie、扫码 Ticket、Session/Switch 端点、PC `Shell.vue` 与 Mobile H5 视图）及单元测试。不修改数据库表结构，不修改 `MaterialClient`。
