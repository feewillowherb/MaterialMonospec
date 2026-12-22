# recycle-reference-catalogs Specification

## Purpose
TBD - created by archiving change add-recycle-business-persistence. Update Purpose after archive.
## Requirements
### Requirement: 材料独立维护
材料 SHALL 有 Guid Id、ProId、必填名称、可空编码和默认用途、必填默认单位 kg 及启用状态；当前 SHALL 用于查找自动填入，不承载数量单价。

#### Scenario: 选择材料
- **WHEN** 用户在合同明细选择启用材料
- **THEN** 带出名称、单位和默认用途并允许编辑，数量单价保存在合同明细

### Requirement: 公司独立维护
公司 SHALL 有 Guid Id、ProId、必填名称、可空地址、可空联系人及字符串联系电话、启用状态；SHALL NOT 固定为单一交易角色。合同（生产方、购买方、运输方）与车辆（所属运输方）支持选择已有公司或自由输入名称，保存时 SHALL 按项目内名称匹配已有公司或自动沉淀为公司记录。

#### Scenario: 地址可为空
- **WHEN** 用户创建或自动沉淀未填写地址的公司
- **THEN** 保存成功且 `Address` 为空
- **AND** 若在合同中选择该购买方且其地址为空，合同的收货地址仍为必填

### Requirement: 单据快照独立
业务单据 SHALL 保存可空材料/公司逻辑引用和实际字段快照，允许手工填写；公司地址与收货地址 SHALL 独立。

#### Scenario: 目录修改不追溯
- **WHEN** 已保存合同引用的公司或材料被修改、停用或软删除
- **THEN** 合同名称、用途和地址快照保持不变，手工填入的单据仍可使用

