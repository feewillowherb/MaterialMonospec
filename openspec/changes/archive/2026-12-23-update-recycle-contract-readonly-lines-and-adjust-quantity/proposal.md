# Change Proposal: 合同已保存产品明细默认只读并统一「调整数量」口径

## Why

当前编辑合同弹窗仍允许在产品明细表中直接原地编辑已保存产品行的用途、单价与总量，且后端 `UpdateAsync` 会原地覆盖已有明细，导致用户可以绕过「归档换批」机制篡改当前批次数据；同时按钮与弹窗文案仍为「添加数量」，未能准确表达「按新批次调整数量/单价/用途并归档旧批次」的业务语义。

## What Changes

1. **前端合同产品明细只读锁定与文案统一（`Contracts.vue`）**
   - 编辑合同时，所有已保存的产品明细行（`row.id` 存在）在表格中默认以纯文本只读展示（产品名称、用途、单价、总量均不可直接修改），仅新建合同或点击「添加产品」新加的未保存行（`!row.id`）支持行内录入。
   - 全站前端「添加数量」按钮、弹窗标题、提示语与变更历史操作文案统一改为 **「调整数量」**。
2. **后端 `UpdateAsync` 禁止原地篡改已保存产品明细（`RecycleContractAppService.cs`）**
   - 编辑合同保存时，若对已保存产品行的材料、用途、总量或单价存在变更，拒绝请求并提示通过「调整数量」修改；同时禁止删除已有历史归档批次的产品行。
   - `AddMaterialQuantityAsync` 生成的历史记录摘要与变更项文案同步统一为「调整数量」。

## Capabilities

### Modified Capabilities
- `recycle-buyer-binding-and-contract-batching`: 明确合同已保存产品明细编辑时默认只读锁定，仅通过「调整数量」归档换批修改数量/单价/用途，并统一「调整数量」文案。

## Impact

- **子仓库范围**：仅涉及 `repos/UrbanManagement`（`UrbanManagement.Core`、`UrbanManagement.Recycle`、`UrbanManagement.Core.Tests`），无数据库迁移。
- **兼容性**：后端 API 路径 `/api/contracts/{id}/materials/{materialLineId}/add-quantity` 与历史 Action 值 `AddQuantity` 保持不变，仅增强保存校验与统一展示文案。
