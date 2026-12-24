# Design: 合同产品明细树形单表对齐与界面细节微调

## 1. Element Plus 原生树形表同列对齐（`Contracts.vue`）

将编辑合同与合同详情中「展开行嵌套子 `<el-table>`」替换为单一树形 `<el-table>`：

- 数据结构：在前端通过计算属性 `editTreeLines` / `detailTreeLines` 将每个 `isArchived = false` 的主行构建为树节点，并挂载 `children`（同 `materialId` 下按时间倒序排列的 `isArchived = true` 子合同节点，附带 `isChild: true`、`isLastChild: boolean`、`treeKey: string`）。
- 默认状态：不设置 `default-expand-all`，**默认全部收起**；用户点击主行左侧展开箭头时展开对应产品的子合同。
- 列对齐：
  - 编辑合同列：`产品名称` | `用途` | `单价(元/吨)` | `总量(吨)` | `总金额(元)` | `出货重量(吨)` | `添加时间` | `操作`
  - 合同详情列：`产品名称` | `用途` | `单价(元/吨)` | `合同总量(吨)` | `合同金额(元)` | `出货重量(吨)` | `添加时间` | `操作`
  - 弹窗宽度微调为 `min(1260px, 95vw)`，确保包含 `新增总量(子合同)` 按钮的 8 列完整呈现不出现横向挤压。
- 子合同首列（样式 A）：
  - 在 `产品名称` 列中，对 `row.isChild` **不渲染产品名称**，仅渲染 `└` / `├` 树形引导线（CSS `.tree-branch`），并弱化子行底色（`.subcontract-row`）；隐藏 Element Plus 默认注入的 `.el-table__indent` / `.el-table__placeholder` 占位，保证引导线与主行展开箭头垂直对齐。
  - 子合同的 `操作` 列只读展示 `—`。

## 2. 「新增总量(子合同)」与「子合同」文案统一

- `Contracts.vue`：行内按钮、弹窗标题、数量标签（`新增总量(吨)`）、当前状态提示、列表摘要（`含 N 份子合同`）、详情顶卡（`子合同 N 份`）、主行标签（`子合同 N`）、变更历史动作标签（`AddQuantity` → `新增总量(子合同)`）全部统一。
- `RecycleContractAppService.cs`：相关错误提示（`RECYCLE:CONTRACT_MATERIAL_IMMUTABLE`、`RECYCLE:CONTRACT_MATERIAL_HAS_ARCHIVES`、`RECYCLE:DUPLICATE_ACTIVE_MATERIAL`）与新增数量变更历史摘要统一使用「新增总量(子合同)」「子合同」。

## 3. 车辆管理与购买方管理细节

- `Vehicles.vue`：移除 `.plate-badge` 的 `border`、`background` 与内边距，保留清晰加粗等宽字体的纯文本车牌展示。
- `Buyers.vue`：运力抽屉行内快录按钮文案由「录入车牌」改为「新增车牌」。
