# Technical Design: 购买方与车辆管理交互重设计及移除前端上报 UI

## Architecture Overview

本变更采用 Mode A（单仓独立变更，无数据库变更），补齐运输方分页 CRUD 与批量绑定接口，重构前端 `Buyers.vue` 与 `Vehicles.vue` 使其分工连贯，并移除前端全部手动上报 UI。

## Backend Design (`UrbanManagement.Core` + `UrbanManagement.Recycle`)

遵循 `type-owned-methods`、`minimal-di`、命名 `record`（禁用 tuple）与 `[AutoConstructor]`。

### 1. Entity Method (`RecycleVehicle.cs`)
- 新增类型归属变更方法 `UpdateTransporterCompanyName(string? transporterCompanyName)`，用于运输方重命名时同步刷新旗下车辆冗余展示名，避免 Service 直接字段赋值。

### 2. Core DTOs (`UrbanManagement.Core/Models/Recycle/RecycleDtos.cs`)
- `RecycleTransporterListInputDto(string? Keyword = null, string? BindingStatus = null, int Page = 1, int PageSize = 10)`
- `RecycleTransporterWriteDto(string Name, Guid? BuyerCompanyId = null)`
- `RecycleTransporterSummaryDto(Guid Id, string Name, Guid? BuyerCompanyId, string? BuyerCompanyName, Guid? ContractId, string? ContractNo, int VehicleCount)`
  - 提供静态 `FromEntity(RecycleCompany transporter, RecycleCompany? buyer, Guid? contractId, string? contractNo, int vehicleCount)`
- `RecycleTransporterPagedOutputDto(int TotalCount, IReadOnlyList<RecycleTransporterSummaryDto> Items)`
- `RecycleBatchBindTransportersInputDto(IReadOnlyList<Guid> TransporterIds)`

### 3. Service Methods (`IRecycleBuyerAppService` / `RecycleBuyerAppService`)
- `GetAllTransportersAsync(RecycleTransporterListInputDto input, CancellationToken)`
  - 支持 `bindingStatus`（`bound` / `unbound` / `all`）与 `keyword`（匹配运输方名称或旗下车牌号）过滤并分页，附带归属购买方名称、关联合同及车辆数。
- `CreateTransporterAsync(RecycleTransporterWriteDto input, CancellationToken)` (`[UnitOfWork]`)
  - 校验当前项目内运输方名称唯一（不区分大小写）；若指定 `BuyerCompanyId` 则校验购买方归属当前项目并调用 `BindToBuyer`；返回 `RecycleTransporterSummaryDto`。
- `UpdateTransporterAsync(Guid id, RecycleTransporterWriteDto input, CancellationToken)` (`[UnitOfWork]`)
  - 校验运输方归属当前项目与改名后唯一性；更新名称与 `BuyerCompanyId`（为空则 `UnbindBuyer()`，非空则校验购买方后 `BindToBuyer()`）；若名称发生变化，批量调用旗下车辆的 `UpdateTransporterCompanyName(normalizedName)` 同步更新。
- `BatchBindTransportersAsync(Guid buyerId, RecycleBatchBindTransportersInputDto input, CancellationToken)` (`[UnitOfWork]`)
  - 校验目标购买方归属当前项目；对每个 `TransporterId` 校验归属当前项目且未被其他购买方占用（已占则抛 `RECYCLE:TRANSPORTER_ALREADY_BOUND`），全部调用 `BindToBuyer(buyerId)` 并持久化。

### 4. Web Endpoints (`UrbanManagement.Recycle/RecycleWebEndpoints.cs`)
- `GET /api/transporters` → `TransporterPagedPage.FromDto(...)`
- `POST /api/transporters` → `TransporterSummaryPage.FromDto(...)`
- `PUT /api/transporters/{id:guid}` → `TransporterSummaryPage.FromDto(...)`
- `POST /api/buyers/{id:guid}/transporters/batch-bind` → 返回 `{ ok: true, count }`

## Frontend Design (`UrbanManagement.Recycle/client`)

遵循 Recycle Web 规范：仅业务名词与操作按钮，不出现说明性段落；保留「运输方」「运输人」称呼。

### 1. `Buyers.vue`
- 顶部「未绑定运输方（N 家）」按钮：点击跳转 `/vehicles?bindingStatus=unbound` 直接进入车辆管理的未绑定运输方视图。
- 宽抽屉顶部操作栏：
  - 左侧：普通 `<el-input>` + `<el-button type="primary">`「新建运输方并绑定」（支持回车提交，创建并绑定后自动选中并聚焦右侧车牌输入框）。
  - 右侧：`<el-button type="primary" plain>`「绑定已有运输方（N 家待选）」→ 打开可搜索、支持多选勾选的未绑定运输方弹窗，提交调用 `POST /api/buyers/{id}/transporters/batch-bind`。

### 2. `Vehicles.vue`
- 左右两栏主从结构：
  - **左栏**：顶部「新增运输方」按钮、运输方/车牌搜索框、`全部 / 已绑购买方 / 未绑定` 切换、顶部固定「全部车辆（N 辆）」入口、分页运输方列表（展示名称、车辆数、绑定购买方名或「未绑定」标签）。
  - **右栏（选中具体运输方）**：运输方头部信息（名称、车辆数、归属购买方与合同、`编辑运输方`、`绑定/改绑购买方`、`解绑`）、锁定当前运输方的行内快速录车条（车牌号、皮重 kg、运输人、电话、回车连录）、车辆搜索与批量删除、分页车辆表（无上报按钮/列）。
  - **右栏（选中「全部车辆」）**：全局车牌/运输方/运输人搜索、`仅看未绑定购买方` 勾选、`录入车辆`、`批量删除`、分页全局车辆表（点击所属运输方名称直接切换左侧选中该运输方）。
- 「录入 / 编辑车辆」弹窗：选择所属运输方后下方只读显示该运输方归属购买方与合同，移除原易误导的单车绑定购买方下拉框。

### 3. 移除全站前端手动上报 UI
- `Vehicles.vue`：移除 `批量上报` 按钮及调用。
- `Contracts.vue`：移除 `上报状态` 筛选项、`批量上报` 按钮、表格勾选列与 `上报状态` 列、详情弹窗 `上报状态` 标签。
- `Productions.vue`：移除 `上报状态` 筛选项、`批量上报` 按钮、表格勾选列、`发送状态` / `发送时间` / `刷新上报` 列及调用。

## Verification

- 在 `RecycleBuyerBindingAndBatchingTests.cs` 补充 `GetAllTransportersAsync`、`CreateTransporterAsync`、`UpdateTransporterAsync`（含改名同步车辆名）、`BatchBindTransportersAsync` 单元测试。
- 运行 `dotnet test --filter Recycle`、`dotnet build UrbanManagement.Recycle` 与前端 `vite build`。
