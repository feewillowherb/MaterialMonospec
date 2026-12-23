# Design: 资源化购买方聚合管理、合同产品续量归档与称重自动定位

## 1. 数据模型与迁移（`RecycleDbContext`，遵循 `no-database-fk` 与 `type-owned-methods`）

### 1.1 `RecycleCompany` 扩展（运输方反向唯一绑定购买方）

- 新增逻辑列：`public Guid? BuyerCompanyId { get; private set; }`（仅 `Role == RecycleCompanyRole.Transporter` 使用，无数据库 FK）。
- 实例方法：
  - `BindToBuyer(Guid buyerCompanyId)`：仅允许 `Role == RecycleCompanyRole.Transporter`，设置 `BuyerCompanyId`。
  - `UnbindBuyer()`：将 `BuyerCompanyId` 置为 `null`。
- 索引：`IX_RecycleCompanies_ProId_BuyerCompanyId`。
- 唯一性语义：由于 `BuyerCompanyId` 直接位于运输方实体上，每个运输方天然最多归属 1 家购买方（`1 购买方 : N 运输方`）。

### 1.2 `RecycleContract` 1:1 购买方唯一约束

- 在 `RecycleContractAppService.CreateAsync` 与 `UpdateAsync` 校验同一 `ProId` 下同一 `BuyerCompanyId` 仅允许存在 1 份未删除合同（冲突抛出 `RECYCLE:BUYER_CONTRACT_EXISTS`）。
- 在 `RecycleDbContext` 增加过滤唯一索引：`HasIndex(e => new { e.ProId, e.BuyerCompanyId }).IsUnique().HasFilter("[BuyerCompanyId] IS NOT NULL AND [IsDeleted] = 0")`。

### 1.3 `RecycleContractMaterial` 批次归档与排序继承

- 新增字段：
  - `public int SortOrder { get; private set; }`（产品在合同内的稳定排序位，从 1 开始）
  - `public DateTime AddedAt { get; private set; }`（添加时间，服务端自动取当前时间）
  - `public bool IsArchived { get; private set; }`（是否已归档，默认 `false`）
  - `public DateTime? ArchivedAt { get; private set; }`（归档时间）
- 实例方法：
  - `Create(...)` 接收 `sortOrder`、`addedAt`，默认 `IsArchived = false`。
  - `Archive(DateTime archivedAt)`：将 `IsArchived = true`、`ArchivedAt = archivedAt`。
  - `SetSortOrder(int sortOrder)`：维护排序位。
- 数据库过滤唯一索引（防并发重复激活同产品）：
  - `HasIndex(e => new { e.ProId, e.ContractId, e.MaterialId }).IsUnique().HasFilter("[IsArchived] = 0 AND [IsDeleted] = 0")`。
- 历史迁移兼容：为存量行设置默认值 `SortOrder = 1`、`IsArchived = false`、`AddedAt = GETUTCDATE()`。

### 1.4 `RecycleTransportRecord` 过磅自动定位

- 在 `RecycleTransportRecord` 新增实例方法 `ApplyAutoMatchedContract(Guid contractId, Guid contractMaterialId, Guid materialId, string contractNo, string materialName, string unloadPoint)` 与 `ClearContractMatch()`，仅在 `ReceivingTime is null`（未收货）时允许更新或清空。
- 命名 `record`（禁止 tuple）：
  - `RecycleAutoContractMatch(Guid ContractId, Guid ContractMaterialId, Guid MaterialId, string ContractNo, string MaterialName, string UnloadPoint)`。

## 2. 领域与后端服务（`UrbanManagement.Core`）

### 2.1 `RecycleBuyerAppService`（新增，`UrbanManagement.Core/Services/RecycleBuyerAppService.cs`）

遵循接口与实现同文件、`[AutoConstructor]`、`ApplicationService`、`[UnitOfWork]`：

- `GetWorkbenchAsync()` → 返回 `RecycleBuyerWorkbenchDto`：
  - `Buyers`（每个购买方含：基本信息、关联合同摘要、名下所有运输方及各自名下车辆列表）
  - `UnboundTransporters`（`Role == Transporter && BuyerCompanyId == null` 的运输方及各自车辆列表）
- `CreateBuyerAsync(RecycleBuyerWriteDto input)` / `UpdateBuyerAsync(Guid id, RecycleBuyerWriteDto input)`：维护购买方名称、收货地址、联系人/电话（同项目重名校验）。
- `BindTransporterAsync(Guid buyerId, RecycleBindTransporterInputDto input)`：
  - 支持传已有 `TransporterCompanyId` 或 `TransporterName`（不存在时自动创建 `Role = Transporter` 公司）；
  - 若目标运输方已绑定至**其他购买方**且 `AllowRebind == false`，拒绝并提示当前所属购买方；若 `AllowRebind == true`（改绑操作），直接更新 `BuyerCompanyId = buyerId`（历史运单不受影响）。
- `UnbindTransporterAsync(Guid transporterId)`：解除绑定（`BuyerCompanyId = null`），保留旗下车辆。

### 2.2 `RecycleVehicleAppService` 升级

- `RecycleVehicleDto` 扩展：`BuyerCompanyId`、`BuyerCompanyName`、`ContractId`、`ContractNo`（由 Service 二次查询 `RecycleCompanies` 与 `RecycleContracts` 组合，无外键）。
- `RecycleVehicleWriteDto` 增加可选 `Guid? BindBuyerCompanyId`：
  - 创建/更新车辆解析出所属运输方后，若传入了 `BindBuyerCompanyId` 且该运输方尚未绑定购买方（或已绑定目标一致），校验目标购买方属于当前项目并自动执行 `transporter.BindToBuyer(buyerId)`。
- 车牌号规范化：自动去除所有空白字符并转大写（`NormalizePlateNumber`）。

### 2.3 `RecycleContractAppService` 与 `RecycleCityReportAppService` 升级

- **合同运输方来源**：合同读取（`BuildPageDtosAsync`）与市平台合同上报（`RecycleCityReportAppService`）统一优先按 `contract.BuyerCompanyId` 读取 `RecycleCompanies (Role = Transporter && BuyerCompanyId == contract.BuyerCompanyId)` 的名称列表（如为空则平滑降级读取旧 `RecycleContractTransporters`）。新建/编辑合同不再依赖手填运输方列表。
- **新建合同（`CreateAsync`）**：
  - 校验 `BuyerCompanyId` 同项目 1:1 唯一；
  - 校验本次提交的明细中 `MaterialId` 不重复；按提交顺序赋 `SortOrder = 1, 2, ...`，`AddedAt = DateTime.Now`。
- **编辑合同（`UpdateAsync`）**：
  - 校验修改后的 `BuyerCompanyId` 不与其他合同冲突；
  - 已归档行（`IsArchived == true`）保持只读冻结，不可修改、不可删除；
  - 允许编辑当前「使用中」行及通过「添加产品」新增其他未处于「使用中」的材料（自动分配 `maxSortOrder + 1`、`AddedAt = DateTime.Now`），拒绝同一合同添加重复「使用中」材料。
- **行内「添加数量」（新增 `AddMaterialQuantityAsync(Guid contractId, Guid contractMaterialId, RecycleAddMaterialQuantityDto input)`）**：
  - 校验目标明细存在、属于当前合同且 `IsArchived == false`；
  - 仅接受 `QuantityKg`（> 0）与 `UnitPrice`（>= 0），强制锁定原 `MaterialId`、`MaterialName`、`Unit`、`Usage`；
  - 服务端取 `now = DateTime.Now`；将旧明细调用 `oldLine.Archive(now)`，创建新明细继承 `oldLine.SortOrder` 且 `AddedAt = now`、`IsArchived = false`；
  - 写入一条合同版本历史（`Action = "AddQuantity"`）并重置同步状态（若原为已同步）。
- **合同 DTO 扩展**：
  - `RecycleContractMaterialPageDto` 新增：`SortOrder`、`AddedAt`、`IsArchived`、`ArchivedAt`；
  - 合同总签约量/总已收货/总金额汇总涵盖所有（使用中 + 已归档）明细，每条明细各自独立统计挂在自身 `ContractMaterialId` 下的已收货运单重量与金额（不结转余量）。

### 2.4 `RecycleTransportAppService` 称重自动定位

- 封装内部定位逻辑 `TryResolveAutoContractMatchAsync(Guid proId, RecycleVehicle? vehicle)`：
  1. 若 `vehicle?.TransporterCompanyId is not Guid transporterId`，返回 `null`；
  2. 查 `RecycleCompany`（`Id == transporterId && ProId == proId && Role == Transporter`）得 `BuyerCompanyId`；为空则返回 `null`；
  3. 查 `RecycleContract`（`ProId == proId && BuyerCompanyId == buyerId`）；为空则返回 `null`；
  4. 查 `RecycleContractMaterial`（`ProId == proId && ContractId == contract.Id && !IsArchived`）按 `OrderBy(x => x.SortOrder).ThenBy(x => x.AddedAt).FirstOrDefaultAsync()`；为空则返回 `null`；
  5. 返回 `RecycleAutoContractMatch`。
- **过磅接入（`ReceiveAsync`）**：查到启用车辆后调用 `TryResolveAutoContractMatchAsync`，命中则调用 `created.ApplyAutoMatchedContract(...)`；未命中不报错、留空入库。
- **收货确认（`CompleteAsync`）**：
  - 允许绑定到**当前合同的启用中明细**，或**该运单过磅时已绑定的原明细（即使该明细现已归档）**；拒绝新绑定到其他无关的已归档明细。
  - 若收货前在 `CompleteAsync` 或专用换车牌时更换了车牌且未显式改选合同，按新车牌重新自动定位。
- **`RecycleTransportDto` 扩展**：暴露 `ContractId`、`ContractMaterialId`、`MaterialId`、`BuyerName`，使 PC `Transports.vue` 与 H5 `MobileUnload.vue` 打开即预填就绪。

## 3. Recycle BFF 与前端页面（`UrbanManagement.Recycle`）

### 3.1 新增/扩展 BFF 端点（`RecycleWebEndpoints.cs`）

- `GET /api/buyers/workbench`
- `POST /api/buyers`、`PUT /api/buyers/{id:guid}`
- `POST /api/buyers/{id:guid}/transporters`（支持绑定已有 / 自动新建并绑定 / `allowRebind` 改绑）
- `DELETE /api/buyers/transporters/{transporterId:guid}`（解绑）
- `POST /api/contracts/{id:guid}/materials/{materialLineId:guid}/add-quantity`
- 扩展 `/api/vehicles`（输出绑定购买方/合同字段，写入支持 `bindBuyerCompanyId`）与 `/api/transports`（输出 `contractId`、`contractMaterialId`、`materialId`、`buyerName`）。

### 3.2 前端页面（PC + H5）

- **新增 `views/Buyers.vue`（`/buyers`，导航「购买方管理」）**：
  - 方案 A 三层聚合工作台：左列表（搜索购买方/运输方/车牌号、固定「未绑定运输方」分组角标、「+ 新建购买方」）+ 右工作区（购买方概要、未签合同一键「+ 立即新建合同」、输入新建或选择绑定运输方、运输方卡片含「+ 录车」行内连续快录且记忆皮重/车牌自动去空格转大写、车辆行内编辑/启停/删除、运输方「改绑」与「解绑」）。
- **升级 `views/Vehicles.vue`**：
  - 新增「绑定购买方 / 合同」列、「仅看未绑定购买方」过滤、行内「立即绑定」；
  - 录车弹窗支持动态识别运输方绑定状态（已绑定只读展示，未绑定/新建可顺手选购买方绑定）+「保存并继续」。
- **升级 `views/Contracts.vue`**：
  - 选定购买方后自动只读列出其所有绑定运输方（移除合同内手动添加运输方表单），支持接收路由 `?createForBuyerId=...` 自动打开新建合同并预填购买方和收货地址；
  - 合同详情与编辑弹窗「产品明细」展示排序位、状态（使用中/已归档）、添加时间；每条使用中行操作列提供「添加数量」弹窗（锁定产品名与用途、仅填数量与单价、展示当前进度、添加时间只读自动生成）；表格底部保留「添加产品」并拦截重复添加同种使用中材料。
- **升级 `views/Transports.vue`、`views/mobile/MobileUnload.vue`、`views/mobile/MobileVehicleForm.vue`**：
  - PC 收货与手机卸货打开已自动定位的待收货运单时自动预填末端企业、合同、卸货地点、产品明细（含已归档原绑定批次兼容提示）；
  - 手机录车 `MobileVehicleForm.vue` 支持对未绑定/新运输方顺手选择绑定购买方。
