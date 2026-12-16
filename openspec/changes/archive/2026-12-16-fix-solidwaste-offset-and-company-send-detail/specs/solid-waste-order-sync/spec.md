## ADDED Requirements

### Requirement: 客户端固废模式称重偏差固定为正常
当 `Waybill.WeighingMode` 为 `WeighingMode.SolidWaste` 时，`Waybill.CalculateMaterialWeight()` SHALL 不执行标准物料的正负差上下限判定，MUST 将 `OffsetResult` 置为 `OffsetResultType.Normal`（`2`）、`OffsetRate` 置为 `0`、`OffsetCount` 置为 `0`，并使 `OrderPlanOnWeight` 等于 `OrderGoodsWeight`（不因 2 位小数四舍五入产生差值）。标准模式（`WeighingMode.Standard`）的偏差计算行为 SHALL 保持不变。

#### Scenario: 固废净重末位为 .xx5 吨时仍判定为正常
- **WHEN** 一个 `WeighingMode.SolidWaste` 的 `Waybill` 净重 `OrderGoodsWeight` 为 `2.905` 吨、换算率 `MaterialUnitRate` 为 `1`、物料上下限均为 `0` 并调用 `CalculateMaterialWeight(0, 0)`
- **THEN** `OrderPlanOnWeight` 等于 `2.905`，`OffsetRate` 等于 `0`，`OffsetCount` 等于 `0`，`OffsetResult` 为 `OffsetResultType.Normal`（`2`）

#### Scenario: 固废 WaybillMaterial 同步更新后差值为零且结果为正常
- **WHEN** 上述固废 `Waybill` 通过 `WaybillMaterial.UpdateOffsetFromWaybill(waybill)` 更新物料明细
- **THEN** `WaybillMaterial.GoodsWeight` 等于 `2.905`，`GoodsPlanOnWeight` 等于 `2.905`，`OffsetWeight` 等于 `0`，`OffsetResult` 为 `OffsetResultType.Normal`（`2`）

#### Scenario: 标准模式称重仍按上下限计算超正差与超负差
- **WHEN** 一个 `WeighingMode.Standard` 的 `Waybill` 净重低于 `OrderPlanOnWeight` 且偏差率小于 `LowerLimit` 并调用 `CalculateMaterialWeight(lowerLimit, upperLimit)`
- **THEN** `OffsetResult` 仍判定为 `OffsetResultType.OverNegativeDeviation`（`3`）

### Requirement: 服务端固废订单同步强制正常并豁免超差预警
`OrderService.SynchronizationOrder()` 和 `OrderService.SynchronizationModifyOrder()` 在处理 `WeighingMode == 1` 的固废订单时，SHALL 强制将写入 `Material_Order` 与 `Material_OrderGoods` 的 `OffsetResult` 规范化为 `2`（正常），`OffsetWeight`、`OffsetRate`、`OffsetCount` 规范化为 `0`，且 `UpdateEarlyWarning()` SHALL 跳过固废订单的超正差与超负差预警生成。

#### Scenario: 旧版客户端上传固废超负差订单时服务端自动规范化为正常
- **WHEN** 服务端 `SynchronizationOrder` 收到 `WeighingMode = 1` 且客户端传入 `OffsetResult = 3`、`OffsetWeight = -0.005` 的订单
- **THEN** 写入 `Material_Order` 与 `Material_OrderGoods` 的 `OffsetResult` 均为 `2`（正常），`OffsetWeight` 与 `OffsetRate` 均为 `0`

#### Scenario: 固废订单同步不生成超正差或超负差预警
- **WHEN** 项目已开启 `GoodsWeightLowerSetting` 或 `GoodsWeightUpperSetting` 预警配置，且服务端同步一条 `WeighingMode = 1` 的固废订单
- **THEN** `UpdateEarlyWarning()` 不为该订单插入 `EarlyWarnType` 为超负差（`1`）或超正差（`3`）的 `Material_EarlyWarning` 记录

#### Scenario: 标准订单同步仍正常保留偏差结果并触发预警
- **WHEN** 项目已开启 `GoodsWeightLowerSetting` 预警配置，且服务端同步一条 `WeighingMode = 0`（或 `null`）且 `OffsetResult = 3` 的标准订单
- **THEN** 数据库保留 `OffsetResult = 3`，且 `UpdateEarlyWarning()` 正常生成超负差预警记录
