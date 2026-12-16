# 修复固废模式误判超差与企业端发料明细/详情故障

## Why

129 环境 `FD_Material` 库中 `杭州萧山城市运营管理有限公司`（`CoId = 1798`）下属 `东部临时资源化处置点`（`ProId = 08de483e-d34f-e8a5-1999-0d1458021df0`，全部 `WeighingMode = 1` 固废单据）存在两类线上业务故障：

1. **固废数据存在超负差与误报预警（且企业端详情误显超正差）**：
   - 固废业务不存在“运单重量 vs 实际称重”的正负差考核，所有固废单据均应为**正常（`OffsetResult = 2`）**。
   - 实际上，客户端 `MaterialClient` 的称重计算链路与标准物料完全共用，`MaterialMath.CalculatePlanWeight` 将净重四舍五入至 2 位小数（如 `2.905 -> 2.91`），导致所有末位为 `.xx5` 吨（5kg 分度值）的固废单据全部产生 `-0.0050` 差值，并在 `LowerLimit = 0` 下被判为 `OffsetResult = 3`（超负差）。自 2026-11-03 起共产生 **605 条**超负差单据与 **605 条**未处理超负差预警（另 2026-01~05 有 1,876 条历史 `OffsetResult = 0` 未知单据）。
   - 服务端 `OrderService.SynchronizationOrder` / `SynchronizationModifyOrder` 未对固废模式兜底，原样落库并触发了 `UpdateEarlyWarning`。
2. **企业端发料明细列表空白且无法查看详情**：
   - 后端 `Company/MaterialOrderController.Query` 已切换为 `GetListBill` 卡片结构（主键 `id`、商品明细在 `childNode`），但前端企业端发料页 `company/querycenter/sendindex.vue` 仍使用旧版 `<el-table>` 扁平字段导致列表几乎全空；且点击详情时读取不存在的 `row.oId`，导致 `id = 0`，后端 `MaterialOrderService.GetDetail(0)` 未判空抛出 `NullReferenceException`（500）。
   - 连带 `company/querycenter/senddetail.vue` 存在 `v-if` 误用赋值号 `=`（导致偏差结果恒显「超正差」）、图片字段误用 `imageUrl`（应为 `fullImage`/`comImage`）及缺少固废字段展示等缺陷。

## What Changes

1. **客户端（`repos/MaterialClient`）**：
   - 在 `Waybill.CalculateMaterialWeight` 等领域计算方法中按 `WeighingMode == WeighingMode.SolidWaste` 分流：固废模式不执行上下限偏差判定，固定 `OffsetResult = OffsetResultType.Normal (2)`、`OffsetRate = 0`、`OffsetCount = 0`，并保持 `OrderPlanOnWeight` 与 `OrderGoodsWeight` 一致（消除 2 位舍入差）；标准模式保持原有逻辑不变。
2. **服务端（`repos/FdSoft.Material` 后端）**：
   - 在 `OrderService.SynchronizationOrder` 与 `SynchronizationModifyOrder` 中，当 `WeighingMode == 1` 时，对主表 `MaterialOrder` 与子表 `MaterialOrderGoods` 强制兜底 `OffsetResult = 2`（正常）、`OffsetWeight = 0`、`OffsetRate = 0`、`OffsetCount = 0`。
   - 在 `OrderService.UpdateEarlyWarning` 中，当 `WeighingMode == 1` 时跳过超正差与超负差预警生成。
   - 在 `MaterialOrderService.GetDetail` 中对 `list.FirstOrDefault() == null` 增加判空保护，避免无效 `id` 触发 500 异常。
3. **Web 前端（`repos/FdSoft.Material/FdSoft.Material.Vue`）**：
   - 升级企业端发料明细页 `src/views/company/querycenter/sendindex.vue` 对齐 `GetListBill` 卡片数据结构，修正 `ViewDetail` 使用 `row.id`，并补齐固废模式筛选条件。
   - 修复企业端发料详情页 `src/views/company/querycenter/senddetail.vue` 的 `=` 赋值缺陷、图片字段（`fullImage`/`comImage`）与固废信息展示。
4. **129 存量数据订正（`FD_Material`，需用户确认后执行）**：
   - 将 `东部临时资源化处置点`（`ProId = 08de483e-d34f-e8a5-1999-0d1458021df0`）异常固废单据的 `OffsetResult` 统一订正为 `2`（正常），`OffsetWeight = 0`、`OffsetRate = 0`，并清理/关闭对应的 605 条超负差误报预警。

## Capabilities

### New Capabilities
- `company-send-bill-query-detail`: 企业端发料明细卡片列表查询、详情跳转、偏差结果与图片正确渲染、固废字段展示及服务端详情接口空值保护。

### Modified Capabilities
- `solid-waste-order-sync`: 扩展固废模式称重计算与订单同步契约——客户端固废模式固定正常偏差且消除舍入差，服务端对 `WeighingMode == 1` 的同步写入强制正常并豁免超正差/超负差预警。

## Impact

- **受影响仓库**（Mode A — Trunk-direct）：
  - `repos/MaterialClient`：`Waybill`、`WaybillMaterial`、`WeighingMatchingService` 及单元测试。
  - `repos/FdSoft.Material`：`OrderService`、`MaterialOrderService`、`FdSoft.Material.Vue` 企业端发料列表与详情页。
- **兼容性**：
  - 标准物料称重（`WeighingMode = Standard / 0 / null`）的偏差计算、预警和审批逻辑完全不受影响。
  - 服务端兜底兼容尚未升级的旧版固废桌面客户端，避免新写入的超负差与预警。
  - 企业端发料页面修复同时改善标准模式与固废模式的企业端发料查看体验。
- **数据影响**：129 库存量数据订正属于可审计的定向 `UPDATE`/`DELETE`，须在执行前由用户确认范围（是否包含 2026-01~05 的 `OffsetResult = 0` 历史数据）。
