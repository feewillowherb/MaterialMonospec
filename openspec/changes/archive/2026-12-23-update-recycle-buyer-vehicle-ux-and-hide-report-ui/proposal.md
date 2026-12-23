# Change Proposal: 重设计购买方与车辆管理联动交互并移除全站前端手动上报 UI

## Why

1. **购买方管理运力抽屉无法新增运输方**：顶部绑定栏使用 `el-select(remote + allow-create)`，直接输入新运输方名称后点提交会失焦清空，导致无法新增运输方；同时新建运输方与绑定已有未绑定运输方混在同一输入框，语义含糊。
2. **车辆管理与购买方管理职责不连贯**：车辆管理页原本为扁平车辆表，缺少「新增运输方 → 维护运输方旗下车辆」的主从视角，却在单车弹窗里放了“绑定购买方”下拉框，容易误导用户认为绑定作用于单辆车而非运输方。
3. **前端存在残留的手动上报按钮与上报状态**：资源化系统所有市平台数据上报均由后台全自动管理，用户无需感知是否上报或上报状态，应移除全部前端手动上报按钮与状态展示。

## What Changes

1. **后端运输方管理与批量绑定 API（`UrbanManagement.Core` + `UrbanManagement.Recycle`）**
   - 在 `IRecycleBuyerAppService` / `RecycleBuyerAppService` 新增：
     - `GetAllTransportersAsync`：支持按关键词（运输方名称或车牌号）与绑定状态（全部/已绑定/未绑定）分页查询全项目运输方摘要（含归属购买方、关联合同及车辆数）。
     - `CreateTransporterAsync` / `UpdateTransporterAsync`：新增运输方（可选同时绑定购买方）、编辑运输方名称与购买方归属（改名时同步刷新归属车辆上的 `TransporterCompanyName` 冗余展示字段）。
     - `BatchBindTransportersAsync`：在同一 `[UnitOfWork]` 事务内将多条未绑定运输方批量绑定至目标购买方。
   - 在 `RecycleWebEndpoints` 暴露：
     - `GET /api/transporters`
     - `POST /api/transporters`
     - `PUT /api/transporters/{id:guid}`
     - `POST /api/buyers/{id:guid}/transporters/batch-bind`
2. **购买方管理页（`Buyers.vue`）交互升级**
   - 保持「运输方」「运输人」既有称呼。
   - 运力宽抽屉顶部拆分为两个明确操作：
     - 直接文本输入 +「新建运输方并绑定」（回车或点击立即创建并绑定，自动选中并聚焦车牌输入框）；
     - 「绑定已有运输方（N 家待选）」按钮打开可搜索的多选勾选弹窗，支持一键批量绑定至当前购买方。
   - 顶部「未绑定运输方（N 家）」入口跳转至车辆管理页并自动定位到「未绑定」运输方视图。
3. **车辆管理页（`Vehicles.vue`）重构为「运输方 → 车辆」主从交互**
   - 保持「运输方」「运输人」既有称呼。
   - 左栏为运输方分页列表（支持「+ 新增运输方」、按名称/车牌筛选、按 `全部 / 已绑购买方 / 未绑定` 过滤），顶部固定「全部车辆」全局反查入口。
   - 右栏在选中某运输方时展示该运输方的归属购买方/合同、运输方级编辑与绑定/改绑/解绑操作、锁定当前运输方的行内快速录车条与分页车辆表（支持编辑、启停、删除、批量删除）；选中「全部车辆」时支持跨运输方全局搜索、单车录入（选运输方后只读展示其购买方/合同）及点击运输方名直达该运输方视图。
4. **全站移除前端手动上报 UI**
   - 移除 `Vehicles.vue`、`Contracts.vue`、`Productions.vue` 中所有「批量上报」「刷新上报」按钮以及「上报状态 / 发送状态 / 发送时间」筛选与展示列（后台自动同步机制保持不动）。

## Capabilities

### Modified Capabilities
- `recycle-buyer-binding-and-contract-batching`: 升级购买方管理运力抽屉（独立新建运输方与批量勾选绑定已有运输方）及车辆管理运输方主从交互，并明确前端不展示手动上报按钮与上报状态。

## Impact

- **子仓库范围**：仅涉及 `repos/UrbanManagement`（`UrbanManagement.Core`、`UrbanManagement.Recycle`、`UrbanManagement.Core.Tests`），无数据库表结构迁移。
- **兼容性**：后端既有上报 API 与自动同步能力保持不变；`Buyers` / `Vehicles` 既有写入与查询接口保持兼容；不影响手机端 H5。
