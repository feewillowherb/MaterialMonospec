# Tasks: 合同已保存产品明细默认只读与「调整数量」统一

## 1. Backend Immutable Saved Lines & Copy Alignment (`repos/UrbanManagement`)

- [x] 1.1 更新 `UrbanManagement.Core/Services/RecycleContractAppService.cs`：`UpdateAsync` 禁止原地修改已保存产品明细及删除含归档批次的产品；`AddMaterialQuantityAsync` 历史文案统一为「调整数量」。

## 2. Frontend Read-Only Saved Lines & Copy Alignment (`repos/UrbanManagement/src/UrbanManagement.Recycle/client`)

- [x] 2.1 更新 `client/src/views/Contracts.vue`：已保存产品行在编辑合同表格中默认只读文本展示，仅未保存新行可编辑；全页「添加数量」文案统一改为「调整数量」。

## 3. Verification

- [x] 3.1 在 `UrbanManagement.Core.Tests/Services/RecycleBuyerBindingAndBatchingTests.cs` 补充已保存明细防篡改与含归档防删除单元测试。
- [x] 3.2 运行 `dotnet test --filter Recycle`、`dotnet build UrbanManagement.Recycle` 与前端 `vite build` 验证全部通过。
