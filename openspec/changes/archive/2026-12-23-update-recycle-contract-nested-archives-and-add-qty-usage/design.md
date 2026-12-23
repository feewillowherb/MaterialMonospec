# Technical Design: 合同产品明细归档子集嵌套与添加数量支持修改用途

## Backend Changes (`UrbanManagement.Core` + `UrbanManagement.Recycle`)

1. **`RecycleDtos.cs`**：
   - `RecycleAddMaterialQuantityDto(decimal QuantityKg, decimal UnitPrice, string? Usage = null)`
2. **`RecycleWebEndpoints.cs`**：
   - `ContractAddQuantityWrite(decimal? Quantity, decimal? UnitPrice, string? Usage = null)` → `ToWrite()` 透传 `Usage`。
3. **`RecycleContractAppService.AddMaterialQuantityAsync`**：
   - `var nextUsage = input.Usage is null ? oldLine.Usage : (string.IsNullOrWhiteSpace(input.Usage) ? null : input.Usage.Trim());`
   - `RecycleContractMaterial.Create(..., nextUsage, quantity, unitPrice, oldLine.SortOrder, now)` 自动以 `now` 作为 `AddedAt`。
   - 历史变更项附带用途信息（若有变化或非空），便于审计。

## Frontend Changes (`UrbanManagement.Recycle/client/src/views/Contracts.vue`)

1. **父子嵌套结构**：
   - 辅助方法 `archivedLinesOf(lines, materialId)` 按 `isArchived && materialId === target` 筛选并按归档时间倒序返回该产品的历史归档子集。
   - 编辑合同弹窗与合同详情弹窗的 `<el-table>` 主数据源仅绑定使用中行（`activeFormLines` / `activeLinesOf(detailRow)`），使用 `<el-table-column type="expand">` 渲染缩进只读归档子表（批次状态、用途、单价、总量、总金额、累计重量、添加时间、归档时间）。
   - 对无归档批次的主行通过 `:row-class-name` 隐藏展开箭头，并在有归档批次的主行展示历史归档条数徽标；删除行操作按行对象定位并禁止删除已有运输记录或已有归档子集的产品行。
2. **「添加数量」弹窗**：
   - `产品名称` 只读禁用；
   - `用途` 始终展示并可编辑（预填当前批次用途）；
   - 删除 `添加时间` 表单项；提交时携带 `{ quantity, unitPrice, usage }`，由后端自动写入当前时间。

## Verification

- 在 `RecycleBuyerBindingAndBatchingTests.cs` 补充断言：添加数量修改用途（含清空用途）后新批次生效、旧批次保留原用途并归档、不传 `Usage` 时保持向后兼容沿用旧用途。
- 运行 `dotnet test --filter Recycle`、`dotnet build UrbanManagement.Recycle` 与前端 `vite build`。
