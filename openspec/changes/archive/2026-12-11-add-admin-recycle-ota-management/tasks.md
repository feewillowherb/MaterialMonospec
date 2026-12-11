# Implementation Tasks: add-admin-recycle-ota-management

> **Git Workflow**: Mode A (Trunk-direct) — 分支 `add-admin-recycle-ota-management`。

- [x] 1.1 更新 `UrbanManagement.Admin/Services/OtaPackageCatalogService.cs`：支持按 `productCode`（`5001` / `5020`）解析包源路径、包名与安装包文件名，保留 `GetUrbanCatalogAsync` 兼容
- [x] 1.2 更新 `UrbanManagement.Admin/AdminBffEndpoints.cs`：`GET /api/admin/client-ota/catalog` 接收可选 `int? productCode`
- [x] 1.3 更新 `UrbanManagement.Core/Models/ClientOtaDtos.cs`、`Hubs/DeviceStatusHub.cs` 与 `Services/ClientOtaAppService.cs`：新增 `ExpectedProductCode`、在线客户端查询与跨产品防错推守卫
- [x] 1.4 更新 `UrbanManagement.Admin/client/src/api/clientOta.ts` 与 `views/ClientUpdatesView.vue`：新增产品切换 Tab（城管端 `5001` / 资源化利用 `5020`），隔离包源、在线列表与推送校验
- [x] 1.5 编写单元测试覆盖 `OtaPackageCatalogService.ResolveChannel` 与 `ClientOtaAppService` 跨产品拦截
- [x] 1.6 构建 Admin Vue 前端、运行 `dotnet test` 并通过 `openspec validate add-admin-recycle-ota-management --strict`
