# Technical Design: 合同已保存产品明细默认只读与「调整数量」统一

## Backend (`UrbanManagement.Core`)

1. **`RecycleContractAppService.UpdateAsync`**：
   - 对已存在的有效明细行（`item.Id is Guid lineId && existingActiveById.TryGetValue(lineId, out var existingLine)`）：
     - 比较 `item.MaterialId`、标准化 `item.Usage`、`item.QuantityKg`、`item.UnitPrice` 与 `existingLine` 现有值；
     - 若任一项发生变化，抛出 `BusinessException("RECYCLE:CONTRACT_MATERIAL_IMMUTABLE", $"产品「{existingLine.MaterialName}」已保存，请通过「调整数量」修改数量、单价或用途")`。
     - 未变化则原样保留，不调用原地 `Update`。
   - 对被移除的已存在有效明细行：除既有运输记录校验外，若同 `MaterialId` 存在已归档历史批次，抛出 `BusinessException("RECYCLE:CONTRACT_MATERIAL_HAS_ARCHIVES", $"产品「{removed.MaterialName}」已有历史归档批次，不能删除")`。
2. **`RecycleContractAppService.AddMaterialQuantityAsync`**：
   - 将历史摘要与变更项标签中的「添加数量」统一改为「调整数量」。

## Frontend (`UrbanManagement.Recycle/client/src/views/Contracts.vue`)

1. **编辑合同产品明细表**：
   - 新增 `isSavedLine(row: ContractLine)` 判定 `Boolean(editingId.value && row.id)`。
   - 已保存行：`产品名称`（附历史归档条数标签）、`用途`、`单价(元/吨)`、`总量(吨)`、`总金额(元)` 均渲染为只读文本；操作列提供「调整数量」（以及无运输记录且无归档时的「删除」）。
   - 未保存行（新建合同或点击「添加产品」新加行）：保持可编辑表单控件用于首次录入。
2. **全量文案统一**：
   - 「添加数量」按钮、弹窗标题、输入框标签「调整数量(吨)」、提交按钮「确认调整」、Toast 提示、重复材料校验提示以及历史操作标签 `AddQuantity` 统一改为「调整数量」。

## Verification

- 在 `RecycleBuyerBindingAndBatchingTests.cs` 补充单测：
  - 验证 `UpdateAsync` 原地修改已保存产品行的数量/单价/用途被 `RECYCLE:CONTRACT_MATERIAL_IMMUTABLE` 拒绝；
  - 验证 `UpdateAsync` 保留原行不变时仍允许修改合同头信息及新增未保存产品行；
  - 验证 `UpdateAsync` 拒绝删除已有归档批次的产品行（`RECYCLE:CONTRACT_MATERIAL_HAS_ARCHIVES`）。
- 运行 `dotnet test --filter Recycle`、`dotnet build UrbanManagement.Recycle` 与前端 `vite build`。
