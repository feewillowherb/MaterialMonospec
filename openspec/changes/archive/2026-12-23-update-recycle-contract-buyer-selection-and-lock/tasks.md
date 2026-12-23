# Tasks: 合同仅限选择已有未签合同购买方且编辑时锁定购买方

## 1. Backend Buyer Lookup & Edit Lock (`repos/UrbanManagement`)

- [x] 1.1 在 `UrbanManagement.Core/Services/RecycleContractAppService.cs` 禁止 `CreateAsync`/`UpdateAsync` 隐式创建购买方（必须命中当前项目已有启用购买方），并在 `UpdateAsync` 禁止修改已有合同的购买方。

## 2. Frontend Buyer Filtering & Lock (`repos/UrbanManagement/src/UrbanManagement.Recycle/client`)

- [x] 2.1 更新 `client/src/views/Contracts.vue`：移除购买方下拉 `allow-create`；新建合同时过滤已签合同购买方；编辑合同时禁用购买方选择框。

## 3. Verification

- [x] 3.1 在 `UrbanManagement.Core.Tests/Services/RecycleBuyerBindingAndBatchingTests.cs` 补充禁止合同新建买方与编辑锁定买方单测。
- [x] 3.2 运行 `dotnet test --filter Recycle`、`dotnet build UrbanManagement.Recycle` 与前端 `vite build` 验证全部通过。
