# Tasks: 购买方管理分页与运力宽抽屉布局升级

## 1. Backend Paged Buyer Query APIs (`repos/UrbanManagement`)

- [x] 1.1 在 `UrbanManagement.Core/Models/Recycle/RecycleDtos.cs` 新增购买方分页、运输方分页、车辆分页的命名 `record` 输入/输出 DTO 及静态 `FromEntity` 投影方法。
- [x] 1.2 在 `UrbanManagement.Core/Services/RecycleBuyerAppService.cs` 实现 `GetPagedListAsync`、`GetTransportersAsync`、`GetTransporterVehiclesAsync`（支持跨层关键词反查、合同/运力状态筛选、分页与未绑定计数）。
- [x] 1.3 在 `UrbanManagement.Recycle/RecycleWebEndpoints.cs` 暴露 `GET /api/buyers`、`GET /api/buyers/{id:guid}/transporters`、`GET /api/buyers/unbound-transporters`、`GET /api/buyers/transporters/{transporterId:guid}/vehicles` 及对应分页响应 `record`。

## 2. Frontend Layout 1 Upgrade (`repos/UrbanManagement/src/UrbanManagement.Recycle/client`)

- [x] 2.1 在 `client/src/main.ts` 注册 `ElDrawer`，并在 `client/src/mock/seed.ts` 新增分页响应 TypeScript 类型定义。
- [x] 2.2 重构 `client/src/views/Buyers.vue` 为全宽分页购买方主表 + 顶部未绑定运输方入口 + 右侧运力宽抽屉（内嵌左栏运输方分页筛选与右栏单运输方车辆分页与行内连录），并保持所有新建/编辑/改绑/解绑/合同跳转功能可用。

## 3. Verification

- [x] 3.1 在 `UrbanManagement.Core.Tests/Services/RecycleBuyerBindingAndBatchingTests.cs` 补充购买方、运输方、未绑定池与车辆分页及反查单元测试。
- [x] 3.2 运行 `dotnet test --filter Recycle` 与 Recycle 前端 `npm run build` 确认全部通过。
