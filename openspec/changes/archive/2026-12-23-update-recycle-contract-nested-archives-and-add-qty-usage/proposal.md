# Change Proposal: 合同产品明细归档子集嵌套与添加数量支持修改用途

## Why

1. **编辑合同与合同详情中的归档行与最新行平铺混排**：每次「添加数量」都会归档旧批次，平铺展示会让编辑表出现大量只读禁用行，难以分辨哪些归档批次属于哪一个最新产品。
2. **添加数量时无法修改用途**：同一产品续量新批次时，实际工程用途可能调整，但当前弹窗锁定用途不可修改。
3. **添加数量弹窗存在冗余的「添加时间」禁用输入框**：添加时间由系统保存时自动记录，无需在弹窗中展示占位输入框。

## What Changes

1. **后端支持添加数量时更新用途（`UrbanManagement.Core` + `UrbanManagement.Recycle`）**
   - `RecycleAddMaterialQuantityDto` 与 `ContractAddQuantityWrite` 新增可选 `Usage` 字段（未传时兼容沿用旧批次用途，传入时使用新用途，传空串则清空用途）。
   - `RecycleContractAppService.AddMaterialQuantityAsync` 按新 `Usage` 创建新批次并自动记录当前时间 `AddedAt`，变更历史摘要同步记录用途信息。
2. **前端合同产品明细归档子集嵌套与添加数量弹窗精简（`Contracts.vue`）**
   - 编辑合同弹窗与合同详情弹窗的产品明细主表仅展示当前使用中的最新批次；同一产品对应的历史归档批次作为该主行的可展开子集（缩进只读子表）按归档时间倒序展示，无归档批次的行不显示展开按钮。
   - 「添加数量」弹窗中 `用途` 改为默认带出当前批次用途并可编辑；删除「添加时间」输入框（保存时后端自动记录当前时间）。

## Capabilities

### Modified Capabilities
- `recycle-buyer-binding-and-contract-batching`: 升级合同产品明细编辑与详情的归档批次父子嵌套展示，以及添加数量支持修改用途并移除弹窗添加时间展示项。

## Impact

- **子仓库范围**：仅涉及 `repos/UrbanManagement`（`UrbanManagement.Core`、`UrbanManagement.Recycle`、`UrbanManagement.Core.Tests`），无数据库迁移。
- **兼容性**：后端 `Usage` 为可选参数，不影响既有接口调用与自动匹配称重逻辑。
