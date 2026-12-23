# Tasks: 购买方与车辆管理交互重设计及移除前端上报 UI

## 1. Backend Transporter CRUD & Batch-Bind APIs (`repos/UrbanManagement`)

- [x] 1.1 在 `UrbanManagement.Core/Entities/Recycle/RecycleVehicle.cs` 新增类型归属方法 `UpdateTransporterCompanyName`。
- [x] 1.2 在 `UrbanManagement.Core/Models/Recycle/RecycleDtos.cs` 新增运输方分页查询、写入与批量绑定的命名 `record` DTO 及静态 `FromEntity` 投影方法。
- [x] 1.3 在 `UrbanManagement.Core/Services/RecycleBuyerAppService.cs` 实现 `GetAllTransportersAsync`、`CreateTransporterAsync`、`UpdateTransporterAsync`、`BatchBindTransportersAsync`。
- [x] 1.4 在 `UrbanManagement.Recycle/RecycleWebEndpoints.cs` 暴露 `GET /api/transporters`、`POST /api/transporters`、`PUT /api/transporters/{id:guid}`、`POST /api/buyers/{id:guid}/transporters/batch-bind`。

## 2. Frontend Redesign & Remove Manual Report UI (`repos/UrbanManagement/src/UrbanManagement.Recycle/client`)

- [x] 2.1 更新 `client/src/mock/seed.ts` 补充运输方分页响应类型。
- [x] 2.2 升级 `client/src/views/Buyers.vue`：宽抽屉顶部拆分为独立「新建运输方并绑定」输入与「绑定已有运输方」多选勾选弹窗；顶部「未绑定运输方」入口直达车辆管理未绑定筛选视图。
- [x] 2.3 重构 `client/src/views/Vehicles.vue` 为「左：运输方分页列表 + 新增运输方 + 全部车辆入口 / 右：该运输方车辆增删改快录 + 全局反查」，移除 `批量上报` 按钮及单车弹窗里的绑定购买方下拉框。
- [x] 2.4 移除 `client/src/views/Contracts.vue` 与 `client/src/views/Productions.vue` 中的所有「批量上报」「刷新上报」按钮与「上报状态 / 发送状态 / 发送时间」筛选与展示列。

## 3. Verification & Release

- [x] 3.1 在 `UrbanManagement.Core.Tests/Services/RecycleBuyerBindingAndBatchingTests.cs` 补充运输方分页、新增/改名同步车辆、批量绑定与冲突校验单元测试。
- [x] 3.2 运行 `dotnet test --filter Recycle`、`dotnet build UrbanManagement.Recycle` 与前端 `vite build` 验证全部通过。
