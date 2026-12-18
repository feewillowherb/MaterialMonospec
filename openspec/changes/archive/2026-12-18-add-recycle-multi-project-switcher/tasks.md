# Implementation Tasks: add-recycle-multi-project-switcher

> **Git Workflow**: Mode A (Trunk-direct) — 分支 `add-recycle-multi-project-switcher`（`repos/FdSoft.BasePlatform.PublicApi` 与 `repos/UrbanManagement`）。

## 1. FdSoft.BasePlatform.PublicApi

- [x] 1.1 在 `Controllers/ProjectCatalogController.cs` 新增 `GET /api/ProjectCatalog/ListUserProjects`（按 `userId`、`roleProductCode=5041`、`projectProductCode=5020`，支持项目级直接绑定与公司级 `RootCoId` 自动展开，并与 `JC_ProductAuthority` 5020 取交集）

## 2. UrbanManagement 后端（Core + Recycle）

- [x] 2.1 在 `UrbanManagement.Core` 扩展 `IBasePlatformProjectHttpClient` 与 DTO：新增 `ListUserProjectsAsync(int userId, int roleProductCode = 5041, int projectProductCode = 5020)`
- [x] 2.2 在 `UrbanManagement.Recycle` 新增 `RecycleUserProjectAccessService`（按 `userId` 缓存查询 PublicApi 并与本地 `GovProjects` 5020 行求交集；无 PublicApi 配置时兼容回退 `BoundSourceProId`）
- [x] 2.3 扩展 `RecycleSessionCookie` 与 `RecycleMobileAuthTicketStore` 支持 `active_pro_id` Claim；新增 `RecycleHttpProjectContext`（覆盖 `IRecycleProjectContext`，优先读设备上下文 / 会话 `active_pro_id` / 首个授权项目 / 兜底 `BoundSourceProId`）
- [x] 2.4 扩展 `GET /api/session` 返回 `activeProId`、`projectName`、`projects`；新增 `POST /api/session/switch-project`（强校验目标 `proId` 属于用户授权集合后重签 Cookie）

## 3. UrbanManagement.Recycle 前端（PC + Mobile H5）

- [x] 3.1 更新 `client/src/layouts/Shell.vue`：右上角展示当前 `ProName`（多项目可搜索宽弹层切换器、单项目只读徽标、零项目友好引导态），切换后重建 `<router-view :key="activeProId" />` 刷新业务页
- [x] 3.2 更新 `client/src/views/mobile/MobileHome.vue` 与 `MobileProfile.vue`：多项目时支持点击切换项目并刷新当前页数据

## 4. 构建与验证

- [x] 4.1 补充单元测试覆盖会话 `active_pro_id` Claim、扫码 Ticket 传递 `activeProId` 与切换项目越权拦截
- [x] 4.2 运行 `npm run build`（Recycle 前端）、`dotnet test` 与 `openspec validate add-recycle-multi-project-switcher --strict`
