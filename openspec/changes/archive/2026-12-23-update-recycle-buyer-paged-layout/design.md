# Technical Design: 购买方管理分页与运力宽抽屉布局升级

## Architecture Overview

采用 Mode A（单仓独立变更，无数据库变更），在既有 `RecycleBuyerAppService` 上补充按需分页只读查询，前端 `Buyers.vue` 按「主表分页 → 宽抽屉左栏运输方分页 → 宽抽屉右栏车辆分页」三层解耦拉取数据。

## Backend API & DTO Design (`UrbanManagement.Core` + `UrbanManagement.Recycle`)

所有 DTO 均为命名 `record`（禁用 tuple），遵循 `type-owned-methods`（使用静态 `From*` 投影）与 `minimal-di`（不新增辅助 Service）。

### 1. Core DTOs (`UrbanManagement.Core/Models/Recycle/RecycleDtos.cs`)

- `RecycleBuyerListInputDto(string? Keyword = null, string? ContractStatus = null, string? BindingStatus = null, int Page = 1, int PageSize = 10)`
- `RecycleBuyerSummaryDto(Guid Id, string Name, string? Address, string? ContactPhone, string? ContactName, Guid? ContractId, string? ContractNo, int TransporterCount, int VehicleCount, IReadOnlyList<string> PreviewTransporterNames, Guid? MatchedTransporterId = null)`
  - 提供静态 `FromEntity(RecycleCompany buyer, RecycleContract? contract, IReadOnlyList<string> previewTransporterNames, int transporterCount, int vehicleCount, Guid? matchedTransporterId = null)`
- `RecycleBuyerPagedOutputDto(int TotalCount, int UnboundTransporterCount, IReadOnlyList<RecycleBuyerSummaryDto> Items)`
- `RecycleBuyerTransporterListInputDto(string? Keyword = null, int Page = 1, int PageSize = 10)`
- `RecycleBuyerTransporterSummaryDto(Guid Id, string Name, Guid? BuyerCompanyId, int VehicleCount)`
  - 提供静态 `FromEntity(RecycleCompany transporter, int vehicleCount)`
- `RecycleBuyerTransporterPagedOutputDto(int TotalCount, IReadOnlyList<RecycleBuyerTransporterSummaryDto> Items)`
- `RecycleBuyerVehicleListInputDto(string? Keyword = null, int Page = 1, int PageSize = 10)`
- `RecycleBuyerVehiclePagedOutputDto(int TotalCount, IReadOnlyList<RecycleVehicleDto> Items)`

### 2. Service Methods (`IRecycleBuyerAppService` / `RecycleBuyerAppService`)

- `GetPagedListAsync(RecycleBuyerListInputDto input, CancellationToken)`
  1. 解析当前项目 `proId`；规范化 `page >= 1`、`pageSize` 限幅 `[1, 100]`。
  2. 查询项目内启用的 Buyer 与 Transporter、有效合同、车辆所属运输方与车牌用于计数及反查过滤。
  3. 关键词匹配：购买方名称、收货地址、合同编号、绑定运输方名称、绑定运输方下任意车牌号（命中运输方或车牌时记录首个 `MatchedTransporterId` 供前端打开抽屉直达）。
  4. 合同状态过滤：`signed`（有合同）/ `unsigned`（无合同）；运力状态过滤：`bound`（运输方数 > 0）/ `unbound`（运输方数 == 0）。
  5. 仅对当前页切片构造 `RecycleBuyerSummaryDto`，同时返回 `TotalCount` 与项目级 `UnboundTransporterCount`。
- `GetTransportersAsync(Guid? buyerId, RecycleBuyerTransporterListInputDto input, CancellationToken)`
  - 当 `buyerId` 非空时校验购买方归属当前项目并筛选 `BuyerCompanyId == buyerId` 的启用运输方；
  - 当 `buyerId` 为空时筛选 `BuyerCompanyId == null` 或指向不存在/已停用购买方的启用运输方（未绑定运输方池）。
  - 关键词支持按运输方名称或旗下车牌号匹配；分页返回运输方摘要及车辆数。
- `GetTransporterVehiclesAsync(Guid transporterId, RecycleBuyerVehicleListInputDto input, CancellationToken)`
  - 校验运输方归属当前项目；按关键词（车牌号、运输人、电话）筛选并按车牌排序分页返回 `RecycleVehicleDto`（附带绑定购买方及合同信息）。

### 3. Web Endpoints (`UrbanManagement.Recycle/RecycleWebEndpoints.cs`)

- `GET /api/buyers?keyword=&contractStatus=&bindingStatus=&page=1&pageSize=10` → `BuyerPagedPage.FromDto(...)`
- `GET /api/buyers/{id:guid}/transporters?keyword=&page=1&pageSize=10` → `BuyerTransporterPagedPage.FromDto(...)`
- `GET /api/buyers/unbound-transporters?keyword=&page=1&pageSize=10` → `BuyerTransporterPagedPage.FromDto(...)`
- `GET /api/buyers/transporters/{transporterId:guid}/vehicles?keyword=&page=1&pageSize=10` → `BuyerVehiclePagedPage.FromDto(...)`

## Frontend Layout Design (`UrbanManagement.Recycle/client`)

1. **`main.ts`**：显式注册 `ElDrawer`。
2. **`Buyers.vue`**：
   - **主区（全宽表格页）**：
     - 页头：标题 `购买方管理`、总数统计、右上操作区（`未绑定运输方（N 家）` 入口按钮 + `新建购买方` 按钮）。
     - 筛选栏：关键词输入（购买方 / 运输方 / 车牌号）、合同状态下拉、运力状态下拉、`搜索` / `重置`。
     - 主表：序号、购买方名称（附联系人/电话）、关联合同（已签跳 `/contracts`，未签提供 `新建合同`）、绑定运输方（最多展示 2 个标签 + `+N 家`）、运输方 / 车辆数、默认收货地址、操作（`管理运力`、`编辑`）。
     - 分页条：`10 / 20 / 50` 条/页 + 跳页。
   - **运力宽抽屉（`ElDrawer`，`size="min(1040px, 94vw)"`）**：
     - 支持 `buyer`（某购买方运力管理）与 `unbound`（未绑定运输方池）两种模式。
     - `buyer` 模式顶部保留「选择未绑定运输方或输入新名称创建并绑定」工具条（使用远程搜索拉取未绑定运输方候选，避免大列表全量加载）。
     - 主体为左右两栏分栏：
       - **左栏（运输方分页列表）**：运输方/车牌筛选框 + 运输方列表（名称 + 车辆数）+ 紧凑分页器。
       - **右栏（当前选中运输方的车辆分页区）**：运输方标题、操作按钮（`改绑` / `解绑` 或 `分配给购买方`）、行内快录车牌条（自动记住上次皮重、回车连录并重新聚焦车牌输入）、车辆搜索框、车辆分页表格（车牌号、皮重、运输人、电话、启用开关、编辑/删除）及底部车辆分页器。
   - **改绑/分配弹窗**：目标购买方下拉通过 `GET /api/companies?role=Buyer` 筛选，不依赖主表当前页数据。
   - **文案合规**：遵循 Recycle Web 规范，仅保留简洁业务名词与操作按钮，不出现说明性段落或设计术语。

## Testing Strategy

- 在 `RecycleBuyerBindingAndBatchingTests.cs` 新增单元测试覆盖：
  1. 购买方分页查询、关键词跨层反查（车牌号/运输方名称命中购买方并返回 `MatchedTransporterId`）、合同状态/运力状态筛选、未绑定运输方总数统计；
  2. 购买方下运输方分页与未绑定运输方池分页（含按车牌筛选）；
  3. 运输方下车辆分页与关键词筛选。
- 运行 `dotnet test --filter Recycle` 与前端 `npm run build` 验证无编译与类型错误。
