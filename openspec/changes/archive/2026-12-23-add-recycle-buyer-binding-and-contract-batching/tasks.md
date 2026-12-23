# Tasks: add-recycle-buyer-binding-and-contract-batching

## 1. Backend Entities, DbContext & Migration (`repos/UrbanManagement`)

- [x] 1.1 在 `RecycleCompany.cs` 新增 `BuyerCompanyId` 及 `BindToBuyer` / `UnbindBuyer` 实例方法
- [x] 1.2 在 `RecycleContractMaterial.cs` 新增 `SortOrder`、`AddedAt`、`IsArchived`、`ArchivedAt` 及 `Archive` / `SetSortOrder` 实例方法
- [x] 1.3 在 `RecycleTransportRecord.cs` 新增 `ApplyAutoMatchedContract` / `ClearContractMatch` 实例方法，并在 `RecycleVehicle.cs` 规范化车牌（去空格转大写）
- [x] 1.4 更新 `RecycleDbContext.cs` 实体配置与过滤唯一索引（无外键），新增 EF Core Migration `AddRecycleBuyerBindingAndContractBatching` 并更新 `RecycleDbContextModelSnapshot.cs`

## 2. Backend DTOs, Services & Recycle BFF (`repos/UrbanManagement`)

- [x] 2.1 在 `RecycleDtos.cs` 扩展购买方工作台 DTO、车辆绑定字段、合同明细批次字段、添加数量 DTO、运单合同/产品 Id 字段及 `RecycleAutoContractMatch` record
- [x] 2.2 新增 `RecycleBuyerAppService.cs`（购买方列表/工作台、新建/编辑购买方、绑定/自动新建/改绑/解绑运输方）
- [x] 2.3 更新 `RecycleVehicleAppService.cs`（输出绑定购买方/合同信息，创建/更新时支持顺手绑定未绑定运输方至目标购买方）
- [x] 2.4 更新 `RecycleContractAppService.cs` 与 `RecycleCityReportAppService.cs`（1 购买方 ↔ 1 合同唯一校验、按购买方自动汇总所有绑定运输方、已归档行只读、禁止重复启用同材料、新增 `AddMaterialQuantityAsync` 归档换批与 `SortOrder` 继承）
- [x] 2.5 更新 `RecycleTransportAppService.cs`（过磅接入自动按 车牌→运输方→购买方→唯一合同→SortOrder 最小启用产品 填充、缺口平滑降级、收货兼容在途已归档原绑定批次）
- [x] 2.6 更新 `UrbanManagement.Recycle/RecycleWebEndpoints.cs` 新增 `/api/buyers/*`、`/api/contracts/{id}/materials/{lineId}/add-quantity` 并扩展车辆/合同/运单响应与入参

## 3. Recycle Vue Frontend — Desktop & Mobile (`repos/UrbanManagement`)

- [x] 3.1 新增 `views/Buyers.vue` 并接入 `router.ts` 与 `Shell.vue`（左购买方列表 + 未绑定运输方分组 + 车牌/运输方反查 + 右侧购买方/运输方/行内快录与编辑车牌 + 改绑/解绑 + 一键新建合同）
- [x] 3.2 升级 `views/Vehicles.vue`（新增绑定购买方/合同列、仅看未绑定筛选、行内立即绑定、弹窗动态识别绑定与顺手绑定、保存并继续录入）
- [x] 3.3 升级 `views/Contracts.vue`（自动只读展示购买方绑定的所有运输方、支持 `?createForBuyerId=` 预填、产品明细展示排序/状态/添加时间、每条使用中行提供「添加数量」弹窗、底部保留「添加产品」并拦截重复材料）
- [x] 3.4 升级 `views/Transports.vue`、`views/mobile/MobileUnload.vue`、`views/mobile/MobileVehicleForm.vue`（收货/卸货自动预填已定位合同与产品并兼容在途已归档原批次；手机录车支持顺手绑定购买方）

## 4. Tests & Build Verification

- [x] 4.1 在 `UrbanManagement.Core.Tests` 新增/更新单元测试覆盖：购买方 1:N 运输方唯一绑定与改绑、购买方-合同 1:1 校验、添加数量按行归档与 `SortOrder` 继承、添加产品去重、过磅自动定位首产品与异常降级、在途运单跨归档窗口按原批次锁价
- [x] 4.2 运行 `dotnet test`、`dotnet build` 与 Recycle 前端 `npm run build` 验证全部通过
