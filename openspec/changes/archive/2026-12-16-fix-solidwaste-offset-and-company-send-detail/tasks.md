# 实施任务清单

> 分支模式：Mode A（Trunk-direct），各实际改动仓在首次修改前切出同名分支 `fix-solidwaste-offset-and-company-send-detail`。

## 1. 客户端（`repos/MaterialClient`）

- [x] 1.1 在 `MaterialClient.Common/Entities/Waybill.cs` 的 `CalculateMaterialWeight` 中对 `WeighingMode.SolidWaste` 分流：令 `OrderPlanOnWeight = OrderGoodsWeight`、`OffsetCount = 0`、`OffsetRate = 0`、`OffsetResult = OffsetResultType.Normal`（`2`），标准模式保持不变
- [x] 1.2 核对 `WaybillMaterial.UpdateOffsetFromWaybill` 与 `WeighingMatchingService.TryCalculateMaterialAsync` 在固废模式下 `GoodsPlanOnWeight == GoodsWeight`、`OffsetWeight == 0`、`OffsetResult == Normal`
- [x] 1.3 补充单元测试覆盖：固废 `.xx5` 净重（如 `2.905` 吨、`LowerLimit = 0, UpperLimit = 0`）计算为 `Normal` 且 `OffsetWeight = 0`；标准模式超负差判定无回归
- [x] 1.4 运行 `MaterialClient` 相关单元测试确认通过

## 2. 服务端（`repos/FdSoft.Material` 后端）

- [x] 2.1 在 `FdSoft.Service/APIService/OrderService.cs` 新增固废规范化逻辑，在 `SynchronizationOrder` 与 `SynchronizationModifyOrder` 中对 `WeighingMode == 1` 强制 `OffsetResult = 2`（主表与 `Material_OrderGoods`）、`OffsetWeight = 0`、`OffsetRate = 0`、`OffsetCount = 0`、`PlanOnWeight = GoodsWeight`
- [x] 2.2 在 `OrderService.UpdateEarlyWarning` 中对 `WeighingMode == 1` 跳过超负差（`GoodsWeightLowerSetting`）与超正差（`GoodsWeightUpperSetting`）预警
- [x] 2.3 在 `FdSoft.Service/Material/MaterialOrderService.cs` 的 `GetDetail(int id)` 增加 `o == null` 判空保护，避免无效 `id` 抛出 `NullReferenceException`
- [x] 2.4 构建并运行 `FdSoft.Material` 后端单元测试验证通过

## 3. Web 前端（`repos/FdSoft.Material/FdSoft.Material.Vue`）

- [x] 3.1 升级 `src/views/company/querycenter/sendindex.vue` 对齐 `GetListBill` 卡片布局，修复 `ViewDetail` 使用 `item.id`，并补齐固废模式筛选（`solidWasteType`、`solidWasteStreet`、`solidWasteOrderNumber`）与 `未知 -> 未设置偏差` 映射
- [x] 3.2 修复 `src/views/company/querycenter/senddetail.vue`：修复 `v-if` 中 `=` 赋值缺陷为 `==`、图片字段改为 `comImage`/`fullImage`、补齐固废信息展示
- [x] 3.3 构建 `FdSoft.Material.Vue` 确认无编译/语法错误

## 4. 129 存量数据订正（需用户确认范围后执行）

- [x] 4.1 确认是否将 2026-01~05 的 `OffsetResult = 0` 历史固废单据一并订正为 `2`（正常）
- [x] 4.2 在事务内订正 `FD_Material` 中 `ProId = '08de483e-d34f-e8a5-1999-0d1458021df0'` 的异常 `Material_Order` / `Material_OrderGoods` 偏差字段，并清理/关闭对应的 605 条超负差误报 `Material_EarlyWarning`
- [x] 4.3 复查 129 数据库统计，确认固废单据超正差 = 0、超负差 = 0、未处理超差预警 = 0
