# Tasks

## 1. 前端树形单表与界面微调（`repos/UrbanManagement`）

- [x] 1.1 更新 `Contracts.vue`：编辑合同与合同详情产品明细改为 Element Plus 树形单表（样式 A 树形引导线、默认收起、子行不含产品名称且各列与主行逐列对齐）；详情表拆分「产品名称」「用途」两列；将「调整数量」统一改为「新增总量(子合同)」，将「合同记录」统一改为「子合同」
- [x] 1.2 更新 `RecycleContractAppService.cs`：将错误提示与变更历史摘要中的「调整数量 / 合同记录」同步为「新增总量(子合同) / 子合同」
- [x] 1.3 更新 `Vehicles.vue`：移除车牌号外框与背景样式，保留纯文本加粗展示
- [x] 1.4 更新 `Buyers.vue`：将运力抽屉中的「录入车牌」按钮文案改为「新增车牌」

## 2. 测试、构建、自动归档合入与部署

- [x] 2.1 运行 `dotnet test --filter Recycle` 与前端 `npm run build` 验证通过
- [x] 2.2 按全局 OpenSpec 规则自动归档 change、squash 合入 `main` 并推送
- [ ] 2.3 发布 `UrbanManagement.Recycle` 至 138
