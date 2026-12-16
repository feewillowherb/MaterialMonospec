# 技术设计：固废偏差正常化与企业端发料明细/详情修复

## Context

- 固废称重（`WeighingMode = 1`）与标准物料称重（`WeighingMode = 0 / null`）在 `MaterialClient` 称重计算链路与 `FdSoft.Material` 订单同步/查询链路中高度共用。
- 当前故障由两处独立问题叠加：
  1. 客户端 `MaterialMath.CalculatePlanWeight` 对计划重量固定做 2 位小数舍入，而实际净重保留 3~4 位小数（地磅 5kg = `0.005t` 分度值），导致固废净重末位为 `.xx5` 时恒出现 `-0.0050` 差值并触发 `OffsetResult = 3`（超负差）及服务端超负差预警。
  2. 企业端发料查询后端已升级为 `GetListBill` 卡片 DTO（`MaterialOrderQueryListView`），前端 `company/querycenter/sendindex.vue` 与 `senddetail.vue` 未同步升级，且存在 `row.oId` 传 `0`、后端 `GetDetail` 未判空、详情页 `=` 误写赋值、`imageUrl` 字段名错误等问题。

## Goals / Non-Goals

**Goals**
- 固废模式在客户端与服务端双向保证 `OffsetResult = 2`（正常），无超正差/超负差与对应预警。
- 标准物料称重的偏差计算、超差判定与预警行为保持零回归。
- 企业端发料明细页完整展示发料单卡片及商品明细，点击「查看详情」正常进入详情页并正确渲染偏差结果、图片与固废信息。
- 服务端 `GetDetail(int id)` 对不存在的 ID 返回安全空对象而非 500 异常。

**Non-Goals**
- 不改动标准模式 `MaterialMath.CalculatePlanWeight` 的 2 位舍入规则（避免影响现有标准物料单据精度约定）。
- 不重构 `FdSoft.Material.Vue` 整体菜单路由或项目端发料页（项目端 `project/querycenter/sendindex.vue` 已是卡片布局）。
- 不在本次变更中新增独立 DI 服务或映射器（遵循 `minimal-di` 与 `type-owned-methods` 约定）。

## Decisions

### 1. 客户端：`Waybill` 类型归属方法按 `WeighingMode` 分流
- **位置**：`repos/MaterialClient/src/MaterialClient.Common/Entities/Waybill.cs` 的 `CalculateMaterialWeight(decimal? lowerLimit, decimal? upperLimit)`。
- **做法**：
  - 当 `WeighingMode == WeighingMode.SolidWaste` 时，若 `OrderGoodsWeight.HasValue` 且 `MaterialUnitRate` 有效（`> 0`）：
    - `OrderPlanOnWeight = OrderGoodsWeight.Value`（不做 2 位舍入截断，与实际净重完全一致）；
    - `OrderPcs = MaterialMath.CalculateActualQuantity(OrderGoodsWeight, MaterialUnitRate)`；
    - `OrderPlanOnPcs = OrderPcs`；
    - `OffsetCount = 0m`；
    - `OffsetRate = 0m`；
    - `OffsetResult = OffsetResultType.Normal`（`2`）。
  - 当 `WeighingMode != WeighingMode.SolidWaste` 时，完全沿用现有 `MaterialCalculation` 逻辑。
- **同步联动**：`WaybillMaterial.UpdateOffsetFromWaybill(Waybill waybill)` 已从 `waybill` 派生 `OffsetWeight = OrderGoodsWeight - OrderPlanOnWeight`（固废下为 `0`）、`OffsetResult`（`Normal`）、`OffsetRate`（`0`）、`GoodsPlanOnWeight`（与 `GoodsWeight` 一致），无需在 Service 层逐字段赋值。

### 2. 服务端：`OrderService` 固废同步兜底与预警豁免
- **位置**：`repos/FdSoft.Material/FdSoft.Service/APIService/OrderService.cs`。
- **做法**：
  - 抽取私有静态辅助方法 `NormalizeSolidWasteOffset(OrderDTO order)`，在 `SynchronizationOrder` 与 `SynchronizationModifyOrder` 校验通过后、落库前调用：
    - 若 `(order.WeighingMode ?? 0) == 1`：
      - `order.OffsetResult = (int)OffsetResult.正常`（`2`）；
      - 若 `order.OrderGoodsWeight.HasValue`，将 `order.OrderPlanOnWeight = order.OrderGoodsWeight`；
      - 遍历 `order.OrderGoodList`（若非空）：将每项的 `OffsetResult = (int)OffsetResult.正常`（`2`）、`OffsetWeight = 0`、`OffsetRate = 0`、`OffsetCount = 0`，若 `GoodsWeight.HasValue` 则 `GoodsPlanOnWeight = GoodsWeight`。
  - 在 `UpdateEarlyWarning(OrderDTO order, out string msg)` 中：
    - 当 `(order.WeighingMode ?? 0) == 1` 时，跳过 `GoodsWeightLowerSetting`（超负差）与 `GoodsWeightUpperSetting`（超正差）预警判断（车辆进出场超时预警 `TruckInOutSetting` 不受影响）。
- **理由**：线上工控机可能滞后升级，服务端兜底可立即阻断新的超负差写入与预警产生。

### 3. 服务端：`MaterialOrderService.GetDetail` 空值保护
- **位置**：`repos/FdSoft.Material/FdSoft.Service/Material/MaterialOrderService.cs`。
- **做法**：
  - `var o = list?.FirstOrDefault();`
  - 若 `o == null`，直接返回空的 `MaterialOrderDetailView`（`BasicInfo = new MaterialOrderDetailViewBasic()` 等默认集合），不再访问 `o.ProId` 导致 `NullReferenceException`。

### 4. Web 前端：企业端发料明细与详情页修复
- **`company/querycenter/sendindex.vue`**：
  - 参考 `company/querycenter/receiveindex.vue`（企业端卡片结构）与 `project/querycenter/sendindex.vue`（固废筛选），将表格替换为卡片视图遍历 `receiveBillList`（来自 `GET /Company/MaterialOrder/query` 的 `GetListBill` 结果），展示 `orderNo`、`providerName`、`truckNo`、`outTime`、`childNode` 商品明细、偏差结果标签与单据来源。
  - `ViewDetail(item)` 改为 `const id = item.id || 0`，跳转 `/company/querycenter/senddetail/${id}/0`。
  - 增加 `getSolidWasteMode()` 判断，固废模式下展示 `solidWasteType`、`solidWasteStreet`、`solidWasteOrderNumber` 筛选项，并将 `未知` 映射为 `未设置偏差`。
- **`company/querycenter/senddetail.vue`**：
  - 将第 22–33 行 `v-if="(detail.basicInfo.offsetResult = '超正差')"` 等全部改为严格比较 `==`。
  - 图片展示对齐 `project/querycenter/senddetail.vue`：使用 `item.comImage || item.fullImage` 作为缩略图、`item.fullImage` 作为预览大图。
  - 接入 `getSolidWasteMode()`，固废模式下若存在固废字段则展示固废类型、街道、固废单号。

### 5. 129 存量数据订正方案（仅在用户确认后执行）
- 先做只读统计快照，再在事务内执行：
  - 更新 `Material_Order`（`ProId = '08de483e-d34f-e8a5-1999-0d1458021df0'` 且 `WeighingMode = 1` 且 `OffsetResult = 3`；若用户确认含历史未知单据，则扩展为 `OffsetResult != 2`）置 `OffsetResult = 2`、`OrderPlanOnWeight = OrderGoodsWeight`。
  - 更新对应 `Material_OrderGoods` 置 `OffsetResult = 2`、`OffsetWeight = 0`、`OffsetRate = 0`、`OffsetCount = 0`、`GoodsPlanOnWeight = GoodsWeight`。
  - 清理/关闭对应的 `Material_EarlyWarning`（`ProId = '08de483e-d34f-e8a5-1999-0d1458021df0'` 且 `EarlyWarnType IN (1, 3)` 且关联订单 `WeighingMode = 1`）。

## Risks / Trade-offs

- **风险 1**：客户端 `OrderPlanOnWeight` 在固废模式下改为保留 3~4 位小数（与 `OrderGoodsWeight` 一致）后，SQL Server `Material_Order.OrderPlanOnWeight` 若列定义为 `decimal(18,2)` 会自动四舍五入存储，而 `Material_OrderGoods.GoodsPlanOnWeight` 为 `decimal(18,4)` 保留原精度。
  - **缓解**：客户端与服务端均显式置 `OffsetResult = 2`、`OffsetWeight = 0`、`OffsetRate = 0`，不再依赖入库后反算偏差结果。
- **风险 2**：企业端 `sendindex.vue` 改版后需确保 `company` 端无其他页面依赖其旧表格内部状态。
  - **缓解**：`sendindex.vue` 为独立路由页，导出接口 `/Company/MaterialOrder/Export` 与统计接口 `/Company/MaterialOrder/getStatics` 参数保持完全兼容。
