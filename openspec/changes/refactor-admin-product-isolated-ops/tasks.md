# Implementation Tasks: refactor-admin-product-isolated-ops

> **Git Workflow**: Mode A (Trunk-direct) — 分支 `refactor-admin-product-isolated-ops`（`repos/UrbanManagement`）。

- [x] 1.1 更新 `UrbanManagement.Core/Models/ClientInfoDto.cs`、`Hubs/DeviceStatusHub.cs`、`Services/ClientLogAppService.cs` 与 `Services/ClientOtaAppService.cs`：为日志能力注册记录 `ProductCode`，并支持 `GetOnlineClientsAsync(int? productCode = null)` 按产品过滤
- [x] 1.2 更新 `UrbanManagement.Admin/AdminBffEndpoints.cs`：`/api/admin/client-logs/online-clients` 与 `/api/admin/client-ota/online-clients` 接收可选 `int? productCode` 查询参数
- [x] 1.3 更新 `UrbanManagement.Admin/client/src/router.ts` 与 `layouts/AdminShell.vue`：移除「工控机运维」公共组，按方案 C 在 `城管 · 5001` 与 `资源化 · 5020` 组内分别挂载独立的 `client-logs` / `client-updates` 路由，保留 `/ops/*` 重定向兼容
- [x] 1.4 更新 `client/src/api/clientLogs.ts`、`api/clientOta.ts`、`views/ClientLogsView.vue`、`views/ClientUpdatesView.vue` 与 `views/ProjectListView.vue`：两页改为 `productCode` prop 驱动、移除更新页内产品 Tab、日志与更新按 `productCode` 查询、项目页跨页跳转直达对应产品域路由
- [x] 1.5 补充单元测试覆盖按 `productCode` 过滤在线 OTA / 日志客户端，运行 `npm run build`、`dotnet test` 与 `openspec validate refactor-admin-product-isolated-ops --strict`
- [x] 2.1 扩展 `RecycleCityReportAppService` 支持按指定 `proId` 上报单据（`ReportForProjectAsync`），并在 `AdminBffEndpoints` 新增跨项目 5020 称重记录查询（`GET /api/admin/recycle-weighing`）、附件预览（`GET /api/admin/recycle-attachments/{id}`）与重试上报（`POST /api/admin/recycle-weighing/{id}/retry-report`）接口
- [x] 2.2 在 Admin 前端新增 `views/RecycleWeighingView.vue` 与 `api/recycleWeighing.ts`，挂载 `/recycle/weighing` 路由与 `资源化 · 5020 / 称重记录` 菜单，字段与名称对齐 Recycle Web 并支持重试上报；在 `ProjectListView.vue` 的 5020 行操作增加「称重记录」便捷入口
- [x] 2.3 构建 Admin 前端、运行后端单元测试与 `openspec validate refactor-admin-product-isolated-ops --strict`，并发布到 138 验证上线状态
