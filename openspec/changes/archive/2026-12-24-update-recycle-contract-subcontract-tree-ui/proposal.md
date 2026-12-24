# Change: 合同产品明细树形同列对齐、子合同文案统一与车辆/运力细节微调

## Why

1. 编辑合同与合同详情中的产品历史子明细原先使用展开行内嵌第二张 `<el-table>`，导致子行与主行的「用途、单价、总量、总金额、出货重量、添加时间」列无法垂直对齐且重复渲染表头；同时「调整数量」「合同记录」文案需要统一收敛为现场习惯的「新增总量(子合同)」「子合同」。
2. 车辆管理页中的车牌号目前带有蓝色外框与背景底色，视觉上显得笨重，需移除外框背景以纯文本突出展示；购买方管理运力抽屉中的「录入车牌」按钮文案需统一改为「新增车牌」。

## What Changes

- **合同产品明细树形单表布局与「子合同」文案统一（`repos/UrbanManagement`）**：
  - `Contracts.vue` 编辑合同与合同详情的产品明细均改用 Element Plus 原生树形表（`row-key` + `children`，默认收起），主行与子合同共享同一套列宽，`用途`、`单价(元/吨)`、`总量(吨)`、`总金额(元)`、`出货重量(吨)`、`添加时间` 逐列严格对齐；子合同行在「产品名称」列不重复显示产品名称，仅渲染树形引导线（样式 A）。
  - 合同详情的产品表将「产品 / 用途」拆分为「产品名称」「用途」两列，与编辑合同保持一致的列对齐结构。
  - 将前端 `Contracts.vue` 及后端 `RecycleContractAppService.cs` 中的「调整数量」统一改为「新增总量(子合同)」，「合同记录 / 历史记录」统一改为「子合同」。
- **车辆管理车牌号纯文本展示（`repos/UrbanManagement`）**：
  - `Vehicles.vue` 移除车牌号外框与背景样式，以简洁粗体纯文本展示。
- **购买方管理运力抽屉文案微调（`repos/UrbanManagement`）**：
  - `Buyers.vue` 将快录按钮文案「录入车牌」改为「新增车牌」。

## Capabilities

### Modified Capabilities
- `recycle-buyer-binding-and-contract-batching`：更新合同产品明细子项的树形单表对齐布局、默认收起与「新增总量(子合同) / 子合同」文案规范，以及车辆管理车牌展示与购买方运力「新增车牌」文案。

## Impact

- 受影响仓库：`repos/UrbanManagement`（`Contracts.vue`、`Vehicles.vue`、`Buyers.vue`、`RecycleContractAppService.cs`）。
- 无数据库结构变更，无 API 路由或请求体变更。
