# Technical Design: 合同购买方选择过滤与编辑锁定

## Backend (`UrbanManagement.Core/Services/RecycleContractAppService.cs`)

1. 新增私有方法 `RequireExistingBuyerAsync(Guid proId, Guid? buyerCompanyId, string? buyerName, CancellationToken)`：
   - 优先按 `buyerCompanyId` 查询当前项目启用中的 `Role = Buyer` 企业；若仅传名称则按精确名称（忽略大小写）匹配已有启用中 `Role = Buyer` 企业；
   - 未命中时抛出 `BusinessException("RECYCLE:BUYER_NOT_FOUND", "购买方不存在，请先在「购买方管理」中创建")`（不再隐式创建企业）。
2. `CreateAsync`：调用 `RequireExistingBuyerAsync(...)` + `EnsureBuyerContractUniqueAsync(proId, buyer.Id, null, cancellationToken)`。
3. `UpdateAsync`：若合同已有 `BuyerCompanyId`，调用 `RequireExistingBuyerAsync(...)` 后校验 `buyer.Id == contract.BuyerCompanyId.Value`，不一致时抛出 `BusinessException("RECYCLE:CONTRACT_BUYER_IMMUTABLE", "合同创建后不允许修改购买方")`。

## Frontend (`UrbanManagement.Recycle/client/src/views/Contracts.vue`)

1. 计算属性 `availableBuyerCompanies`：
   - 编辑模式（`Boolean(editingId.value)`）：返回全部 `buyerCompanies`（用于正常回显当前合同购买方，且下拉框整体 `:disabled="Boolean(editingId)"` 锁定不可改）。
   - 新建模式：从 `rows.value` 收集已绑定合同的 `buyerCompanyId` / 标准化 `buyer` 名称集合，过滤 `buyerCompanies` 仅保留尚未绑定合同的购买方。
2. 购买方 `<el-select>`：
   - 移除 `allow-create`、`default-first-option`；
   - 绑定 `:disabled="Boolean(editingId)"`、`:clearable="!editingId"`、`no-data-text="暂无未签合同的购买方"`、`placeholder="请选择未签合同的购买方"`。
3. `save()` 前端兜底校验：新建合同时必须命中 `availableBuyerCompanies` 中的已有购买方 ID。

## Verification

- 在 `RecycleBuyerBindingAndBatchingTests.cs` 新增单元测试验证：
  - 新建合同时传入不存在的购买方抛出 `RECYCLE:BUYER_NOT_FOUND`；
  - 编辑合同时修改购买方抛出 `RECYCLE:CONTRACT_BUYER_IMMUTABLE`。
- 运行 `dotnet test --filter Recycle`、`dotnet build UrbanManagement.Recycle` 与前端 `vite build`。
