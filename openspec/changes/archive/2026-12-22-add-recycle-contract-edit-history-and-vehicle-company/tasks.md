# Tasks

## 1. 领域模型与数据库迁移（UrbanManagement.Core）
- [x] 1.1 修改 `RecycleCompany.Address` 为可空，更新 `RecycleDbContext` 配置与 `RecycleCompanyAppService`
- [x] 1.2 新增 `RecycleCompanyManager`（`DomainService`）提供项目内按名 Find-or-Create 解析
- [x] 1.3 扩展 `RecycleVehicle`（`TransporterCompanyId`、`TransporterCompanyName`），保留 `TransporterName`
- [x] 1.4 调整 `RecycleContract`、`RecycleContractMaterial`（元/吨金额计算与行更新方法）、新增 `RecycleContractHistory` 实体
- [x] 1.5 扩展 `RecycleTransportRecord`（`UnitPricePerTonne`、`Amount` 事实价格锁定）
- [x] 1.6 生成 EF Core 迁移 `AddRecycleContractHistoryAndVehicleCompany`（含存量已收货运输单事实金额一次性回填 SQL）

## 2. 应用服务与 BFF 端点（UrbanManagement.Core / UrbanManagement.Recycle）
- [x] 2.1 更新 `RecycleVehicleAppService`：所属运输方必填 + Find-or-Create + 车牌重复提示附带所属运输方
- [x] 2.2 更新 `RecycleTransportAppService`：收货完成时锁定事实单价与金额，已锁定不重算
- [x] 2.3 扩展 `RecycleContractAppService`：合同编号唯一、编辑合同（不可改编号、保留被引用明细 ID、总重量可小于累计重量、单价与总量非负）、累计货物重量与事实金额统计、变更历史流水写入与查询
- [x] 2.4 扩展 `RecycleWebEndpoints.cs`：新增 `GET /api/companies`、`GET /api/contracts/{id}`、`PUT /api/contracts/{id}`、`GET /api/contracts/{id}/histories`，透传车辆与合同新字段

## 3. 前端界面（UrbanManagement.Recycle/client）
- [x] 3.1 更新 `seed.ts` 类型定义与 `Contracts.vue`：公司可输入/选择 Combobox、单价(元/吨)、累计履约列、合同详情弹窗、编辑合同弹窗、变更历史时间线抽屉
- [x] 3.2 更新 `Vehicles.vue`、`MobileVehicles.vue`、`MobileVehicleForm.vue`：所属运输方筛选/列表列/必填 Combobox，保留运输人姓名

## 4. 验证与 138 发布
- [x] 4.1 补充并运行 `UrbanManagement.Core.Tests` 单元测试，`dotnet build` 与前端 `npm run build` 通过
- [x] 4.2 通过 `pipelines/graphs/ops/deploy-recycle-web-lab-138` 执行 `-Mode deploy -Apply -WithMigrator` 发布到 138 并验证 `/health/live` 200
