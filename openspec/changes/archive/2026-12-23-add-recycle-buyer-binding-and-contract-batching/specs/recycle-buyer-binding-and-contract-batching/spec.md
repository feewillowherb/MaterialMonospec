# recycle-buyer-binding-and-contract-batching Specification

## Purpose

定义资源化（`UrbanManagement.Recycle`）购买方信息与运输方唯一归属管理、购买方三层聚合工作台与车辆补绑、购买方与合同 1:1 唯一约束、合同产品「添加数量（归档换批 + 排序继承）」与「添加产品」并存，以及称重数据自动定位合同与默认首产品的完整业务契约。

## ADDED Requirements

### Requirement: 购买方信息管理与运输方反向唯一绑定

系统 SHALL 在 `RecycleCompany` 上提供逻辑列 `BuyerCompanyId`（仅用于 `Role = Transporter`），支持 1 家购买方绑定多个运输方，且同一项目内每个运输方最多只能绑定 1 家购买方。系统 SHALL 提供「购买方管理」页面（`/buyers`）聚合维护 `购买方 → 运输方 → 车辆` 三层资料。

#### Scenario: 在购买方下直接新建运输方并自动绑定
- **WHEN** 运营在购买方管理页选中购买方 A 并输入不存在的运输方名称提交绑定
- **THEN** 系统 SHALL 在当前项目创建 `Role = Transporter` 的运输方并立即将 `BuyerCompanyId` 设为购买方 A
- **AND** 该购买方下可直接行内连续录入归属该运输方的车牌（车牌自动去空格转大写）

#### Scenario: 阻止重复绑定已被其他购买方占用的运输方
- **WHEN** 运输方 T 已绑定购买方 A，运营以普通绑定模式将其绑定到购买方 B
- **THEN** 系统 SHALL 拒绝操作并明确提示当前所属购买方 A
- **WHEN** 运营明确执行「改绑」将运输方 T 调整至购买方 B
- **THEN** 系统 SHALL 更新运输方 T 的 `BuyerCompanyId` 为购买方 B，且不修改历史已生成的运单归属

#### Scenario: 未绑定运输方可见且支持一键归户
- **WHEN** 当前项目存在 `BuyerCompanyId` 为空的运输方
- **THEN** 购买方管理页左侧 SHALL 展示「未绑定运输方」分组及数量提示
- **AND** 运营可在购买方管理页或车辆管理页将其直接分配给目标购买方

### Requirement: 购买方与合同 1:1 唯一且合同自动列出绑定运输方

同一项目内每家购买方 SHALL 最多对应 1 份有效合同。合同详情、列表、编辑界面及市平台合同上报 SHALL 自动展示该购买方绑定的所有运输方，不再在合同表单内手动维护多条运输方。

#### Scenario: 同一购买方重复创建合同被拒绝
- **WHEN** 购买方 A 在当前项目已存在有效合同，运营再次为购买方 A 新建合同
- **THEN** 系统 SHALL 拒绝创建并返回业务错误提示

#### Scenario: 购买方绑定变更后合同自动同步展示所有运输方
- **WHEN** 运营在购买方管理页为购买方 A 绑定了运输方 T1 与 T2
- **THEN** 购买方 A 的合同详情与列表 SHALL 自动列出 T1 与 T2
- **AND** 市平台合同上报 SHALL 携带 T1 与 T2 的名称

### Requirement: 合同产品明细同时保留添加产品与行内添加数量（归档换批）

`RecycleContractMaterial` SHALL 新增 `SortOrder`、`AddedAt`、`IsArchived`、`ArchivedAt` 字段。同一合同下同一种材料同一时刻 SHALL 最多存在 1 条「使用中（`IsArchived = false`）」明细。合同同时保留底部「添加产品」与每条使用中明细的行内「添加数量」。

#### Scenario: 行内添加数量归档同产品旧明细并继承排序位
- **WHEN** 合同同时存在 `#1 机制砂（使用中）` 与 `#2 再生骨料（使用中）`，运营对 `#1 机制砂` 点击「添加数量」并仅填写新数量与新单价提交
- **THEN** 弹窗 SHALL 锁定产品名称不可改且添加时间由系统自动取当前时间（不允许手填）
- **AND** 系统 SHALL 仅将 `#1 机制砂` 旧明细置为 `IsArchived = true` 并记录 `ArchivedAt`，创建新明细继承 `SortOrder = 1` 且 `IsArchived = false`
- **AND** `#2 再生骨料` SHALL 保持 `IsArchived = false` 不受影响
- **AND** 旧批次与新批次的履约重量和金额 SHALL 分段独立统计不结转余量，合同顶部汇总全部批次

#### Scenario: 添加产品新增其他材料并阻止重复启用同材料
- **WHEN** 运营通过「添加产品」向合同新增尚未处于「使用中」的材料 M3
- **THEN** 系统 SHALL 创建 `SortOrder = 当前最大排序 + 1`、`AddedAt = 当前时间`、`IsArchived = false` 的新明细
- **WHEN** 尝试通过「添加产品」添加已在合同内处于「使用中」的材料
- **THEN** 系统 SHALL 拒绝并提示通过该行「添加数量」续量

#### Scenario: 已归档产品明细只读冻结
- **WHEN** 运营编辑合同
- **THEN** 所有 `IsArchived = true` 的历史产品明细 SHALL 只读展示，不可修改或删除

### Requirement: 称重数据自动定位合同与默认首产品及两阶段收货预填

提交称重数据时，系统 SHALL 按 `车牌号 → 启用车辆(运输方) → 绑定购买方 → 唯一合同 → SortOrder 最小的启用中产品` 自动填充运单的合同与产品信息；任一环节未配置时 SHALL 平滑降级留空入库，不得阻塞过磅。

#### Scenario: 完整链路自动命中唯一合同与第 1 个启用中产品
- **WHEN** 车辆 V 归属运输方 T，T 绑定购买方 A，A 拥有合同 C，C 存在 `#1 机制砂（第 2 批，使用中）` 与 `#2 再生骨料（使用中）`，且车辆 V 上报过磅数据
- **THEN** 新建运单 SHALL 自动回填合同 C 的 `ContractId`、`ContractNo`、`UnloadPoint` 及 `#1 机制砂（第 2 批）` 的 `ContractMaterialId`、`MaterialId`、`MaterialName`
- **AND** 运单状态进入「待收货」（此时尚未锁定单价金额）

#### Scenario: 未绑定运输方或无合同时不阻塞过磅
- **WHEN** 过磅车辆所属运输方未绑定购买方，或对应购买方暂无有效合同
- **THEN** 系统 SHALL 正常保存称重运单，合同与产品字段留空待人工在收货时补录

#### Scenario: 在途待收货运单跨归档窗口仍按原绑定批次锁价
- **WHEN** 运单在过磅时自动绑定了第 1 批明细，随后运营点「添加数量」将第 1 批归档并启用第 2 批，之后现场确认该运单收货
- **THEN** PC 收货页与手机端卸货页 SHALL 自动预填合同与该运单原绑定的第 1 批明细，并允许按第 1 批原单价完成锁价结算
- **AND** 若合同存在多个使用中产品，现场仍可在下拉框中切换为其他使用中产品
