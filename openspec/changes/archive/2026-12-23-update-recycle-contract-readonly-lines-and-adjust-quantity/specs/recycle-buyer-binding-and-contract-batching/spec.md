# Delta Specification: recycle-buyer-binding-and-contract-batching

## MODIFIED Requirements

### Requirement: 合同产品明细同时保留添加产品与行内添加数量（归档换批）

`RecycleContractMaterial` SHALL 新增 `SortOrder`、`AddedAt`、`IsArchived`、`ArchivedAt` 字段。同一合同下同一种材料同一时刻 SHALL 最多存在 1 条「使用中（`IsArchived = false`）」明细。合同同时保留底部「添加产品」与每条已保存使用中明细的行内「调整数量」；已保存的产品明细在编辑合同表格中 SHALL 默认只读锁定，不得原地覆盖修改。

#### Scenario: 行内调整数量支持修改用途并自动记录当前时间、归档同产品旧明细并继承排序位
- **WHEN** 合同同时存在 `#1 机制砂（使用中）` 与 `#2 再生骨料（使用中）`，运营对 `#1 机制砂` 点击「调整数量」填写新数量、新单价并可修改用途提交
- **THEN** 弹窗 SHALL 锁定产品名称不可改、预填当前批次用途且允许修改，并 SHALL NOT 显示「添加时间」输入框（保存时由后端自动记录当前时间）
- **AND** 系统 SHALL 仅将 `#1 机制砂` 旧明细置为 `IsArchived = true` 并记录 `ArchivedAt`（旧批次用途保持不变），创建新明细继承 `SortOrder = 1`、应用新用途且 `IsArchived = false`
- **AND** `#2 再生骨料` SHALL 保持 `IsArchived = false` 不受影响
- **AND** 旧批次与新批次的履约重量和金额 SHALL 分段独立统计不结转余量，合同顶部汇总全部批次

#### Scenario: 已保存产品明细在编辑合同时只读锁定且后端拒绝原地篡改
- **WHEN** 运营打开「编辑合同」弹窗
- **THEN** 所有已保存的产品明细行 SHALL 以只读形式展示产品名称、用途、单价与总量，仅新建合同或通过「添加产品」新加的未保存行允许行内录入
- **WHEN** 尝试通过编辑合同保存接口原地修改已保存产品明细的材料、用途、数量或单价
- **THEN** 系统 SHALL 拒绝保存并提示通过「调整数量」进行变更
- **WHEN** 尝试删除已有历史归档批次的产品明细
- **THEN** 系统 SHALL 拒绝删除

#### Scenario: 添加产品新增其他材料并阻止重复启用同材料
- **WHEN** 运营通过「添加产品」向合同新增尚未处于「使用中」的材料 M3
- **THEN** 系统 SHALL 创建 `SortOrder = 当前最大排序 + 1`、`AddedAt = 当前时间`、`IsArchived = false` 的新明细
- **WHEN** 尝试通过「添加产品」添加已在合同内处于「使用中」的材料
- **THEN** 系统 SHALL 拒绝并提示通过该行「调整数量」变更

#### Scenario: 已归档产品明细作为对应最新使用中产品的可展开子集只读展示
- **WHEN** 运营编辑或查看合同详情
- **THEN** 产品明细主表 SHALL 仅展示各材料当前使用中的最新批次
- **AND** 同一材料的历史已归档明细（`IsArchived = true`）SHALL 作为对应最新产品主行的可展开只读子集展示，不可修改或删除
