# Tasks: 合同产品明细归档子集嵌套与添加数量支持修改用途

## 1. Backend Add Quantity Usage Support (`repos/UrbanManagement`)

- [x] 1.1 在 `UrbanManagement.Core/Models/Recycle/RecycleDtos.cs` 与 `UrbanManagement.Recycle/RecycleWebEndpoints.cs` 为添加数量 DTO 新增可选 `Usage` 字段并透传。
- [x] 1.2 更新 `UrbanManagement.Core/Services/RecycleContractAppService.cs` 的 `AddMaterialQuantityAsync`，支持新批次修改用途并记录历史变更。

## 2. Frontend Nested Archive Subsets & Add Quantity Modal (`repos/UrbanManagement/src/UrbanManagement.Recycle/client`)

- [x] 2.1 更新 `client/src/views/Contracts.vue` 的编辑合同与合同详情产品明细表：主行仅展示使用中最新批次，同一产品的已归档明细作为可展开只读子集嵌套展示。
- [x] 2.2 更新 `client/src/views/Contracts.vue` 的「添加数量」弹窗：允许编辑「用途」，删除「添加时间」展示项，提交时传出新用途。

## 3. Verification

- [x] 3.1 在 `UrbanManagement.Core.Tests/Services/RecycleBuyerBindingAndBatchingTests.cs` 补充添加数量修改用途与向后兼容用例。
- [x] 3.2 运行 `dotnet test --filter Recycle`、`dotnet build UrbanManagement.Recycle` 与前端 `vite build` 验证全部通过。
