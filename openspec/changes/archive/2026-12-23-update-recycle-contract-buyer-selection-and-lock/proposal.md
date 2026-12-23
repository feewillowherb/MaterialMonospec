# Change Proposal: 合同仅限选择已有未签合同购买方且编辑时锁定购买方

## Why

1. 当前新建/编辑合同弹窗中，购买方下拉框仍开启 `allow-create`，且后端 `CreateAsync`/`UpdateAsync` 会隐式新建购买方企业，违背「购买方统一在购买方管理中建档」的职责边界。
2. 新建合同时下拉框未过滤已绑定合同的购买方，容易误选后提交报错；编辑合同时允许更改购买方也会破坏 1:1 合同与历史履约/运输方联动的稳定性。

## What Changes

1. **后端校验收口（`UrbanManagement.Core/Services/RecycleContractAppService.cs`）**
   - 新建合同（`CreateAsync`）：仅允许选择当前项目已存在的启用中 `Role = Buyer` 购买方，禁止隐式新建（不存在则抛出 `RECYCLE:BUYER_NOT_FOUND`）；并继续校验 1:1 唯一合同。
   - 编辑合同（`UpdateAsync`）：锁定合同原购买方不可修改（若尝试变更为其他购买方，抛出 `RECYCLE:CONTRACT_BUYER_IMMUTABLE`）。
2. **前端合同弹窗改造（`UrbanManagement.Recycle/client/src/views/Contracts.vue`）**
   - 购买方下拉框移除 `allow-create` / `default-first-option`，仅支持从已有购买方中搜索选择。
   - 新建合同时自动过滤掉已绑定合同的购买方，仅展示尚未签合同的购买方（全部已签时提示暂无可选未签合同购买方）。
   - 编辑合同时禁用购买方选择框（只读锁定，与合同编号一致）。

## Capabilities

### Modified Capabilities
- `recycle-buyer-binding-and-contract-batching`: 补充合同不再支持新增购买方、新建合同自动过滤已绑合同购买方及编辑合同锁定购买方不可修改的约束。

## Impact

- **子仓库范围**：仅涉及 `repos/UrbanManagement`（`UrbanManagement.Core`、`UrbanManagement.Recycle`、`UrbanManagement.Core.Tests`），无数据库迁移。
