# Change Proposal: 购买方管理分页与运力宽抽屉布局升级（方案 1）

## Why

当前资源化管理端「购买方管理」（`/buyers`）采用左侧购买方全量列表 + 右侧全量运输方与车辆卡片展开的布局，后端仅提供全量接口 `GET /api/buyers/workbench`。当购买方数量、单户绑定运输方数量及单家运输方车辆数量增长后，存在以下问题：

1. **首屏查询与渲染过重**：每次进入或变更均一次性拉取全项目全部购买方、运输方及车辆明细。
2. **大户纵向滚屏过长**：单一购买方绑定十余家运输方、上百辆车时，所有运输方与车辆表格纵向堆叠，查找与录入效率下降。
3. **跨层筛选不便**：缺少按合同状态、运力绑定状态筛选与服务端分页能力。

## What Changes

1. **后端按需分页接口（`UrbanManagement.Core` + `UrbanManagement.Recycle`）**
   - 在 `IRecycleBuyerAppService` / `RecycleBuyerAppService` 新增按需分页查询方法（保留原有 `GetWorkbenchAsync` 兼容性）：
     - `GetPagedListAsync`：支持按关键词（购买方名称、收货地址、合同编号、绑定运输方名称或车牌号）、合同状态（已签/未签）、运力状态（已绑定/未绑定）分页查询购买方摘要，同时返回每户运输方数、车辆数、前 2 家运输方名称预览及项目内未绑定运输方总数。
     - `GetTransportersAsync`：支持按购买方 ID 或未绑定池模式分页并按名称/车牌号检索运输方及各自车辆数。
     - `GetTransporterVehiclesAsync`：支持按运输方 ID 分页并按车牌号/运输人/电话检索车辆明细。
   - 在 `RecycleWebEndpoints` 暴露对应端点：
     - `GET /api/buyers`
     - `GET /api/buyers/{id:guid}/transporters`
     - `GET /api/buyers/unbound-transporters`
     - `GET /api/buyers/transporters/{transporterId:guid}/vehicles`
2. **前端方案 1 布局改造（`UrbanManagement.Recycle/client`）**
   - 注册 Element Plus `ElDrawer` 组件。
   - 将 `Buyers.vue` 重构为「全宽分页购买方主表 + 顶部未绑定运输方入口 + 右侧运力宽抽屉（内嵌两栏：左分页运输方列表 / 右当前运输方车辆分页与行内快录）」。
   - 保留购买方新建/编辑、运输方新建并绑定/改绑/解绑、车辆行内快录/编辑/启停/删除以及跳转新建或查看合同的全部既有能力。

## Capabilities

### Modified Capabilities
- `recycle-buyer-binding-and-contract-batching`: 将购买方管理页升级为服务端分页主表与运力宽抽屉三级下钻交互，并补齐按需分页查询接口。

## Impact

- **子仓库范围**：仅涉及 `repos/UrbanManagement`（`UrbanManagement.Core`、`UrbanManagement.Recycle`、`UrbanManagement.Core.Tests`），无数据库表结构迁移。
- **兼容性**：保留 `GET /api/buyers/workbench` 及既有写入接口，不影响 `Vehicles.vue`、`Contracts.vue`、`Transports.vue` 与移动端 H5。
