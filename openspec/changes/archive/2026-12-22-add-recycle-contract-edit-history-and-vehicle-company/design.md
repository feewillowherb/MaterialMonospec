# Design: Recycle 合同编辑、变更历史、事实价格与车辆归属运输方

## Decisions

### 1. 统一公司表与 Find-or-Create（`RecycleCompanyManager`）
- `RecycleCompanies.Address` 改为可空（`string?`），`RecycleContract.ShipAddress` 保持必填。
- 新增内部领域服务 `RecycleCompanyManager : DomainService`：根据 `(ProId, companyId, companyName, addressIfNew)` 解析目标公司。若传入有效 `companyId` 且名称一致则复用；否则按 `ProId + Trim(name)`（不区分大小写）查找未删除公司，命中则复用其 `Id`，未命中则创建 `RecycleCompany`（`Address` 可空）并返回 `RecycleCompanyResolution(Guid Id, string Name)`。
- 合同的生产方、购买方、多运输方以及车辆的所属运输方均通过 `RecycleCompanyManager` 统一解析与绑定，遵循无数据库外键约束。

### 2. 合同编号唯一性与编辑保护
- 新建合同时在服务层校验同项目未删除合同中 `ContractNo`（Trim、不区分大小写）唯一，冲突抛出 `RECYCLE:CONTRACT_DUPLICATE`。数据库层保留 `(ProId, ContractNo)` 普通索引，避免历史测试库存在重复数据时迁移失败。
- 编辑合同时 `ContractNo` 不可修改；若请求中携带与原值不同的 `ContractNo`，抛出 `RECYCLE:CONTRACT_NO_IMMUTABLE`。
- 编辑产品明细时按 `RecycleContractMaterial.Id` 增量更新：已有 `RecycleTransportRecord` 引用的明细行禁止删除或修改 `MaterialId`（抛出 `RECYCLE:CONTRACT_MATERIAL_IN_USE`），但允许修改 `UnitPrice`（>= 0）、`QuantityKg`（>= 0，可小于累计货物重量）和 `Usage`。
- 若已上报市平台（`SyncStatus == Succeeded`）的合同发生实质变更，重置 `SyncStatus` 为 `RecycleSyncStatus.None` 以便重新上报。

### 3. 单价单位（元/吨）与事实价格锁定
- `RecycleContractMaterial.UnitPrice` 统一定义为 **元/吨**，`Amount = RecycleDecimal.RequireAmount(RecycleDecimal.KilogramsToTonnes(QuantityKg) * UnitPrice, "Amount")`。
- `RecycleTransportRecord` 新增 `UnitPricePerTonne (decimal?)`（precision 28,9）与 `Amount (decimal?)`（precision 28,2）。
- `RecycleTransportAppService.CompleteAsync` 在补全并收货（`ReceivingTime != null`）时：若记录尚未锁定 `Amount`，以所选合同明细当前 `UnitPrice` 锁定 `UnitPricePerTonne` 与 `Amount = KilogramsToTonnes(NetWeightKg) * UnitPrice`；已锁定过的运输单不再重算。
- EF 迁移 SQL 对升级前已收货且 `Amount IS NULL` 且关联了 `ContractMaterialId` 的存量运输单，一次性按对应合同明细当前 `UnitPrice` 回填锁定。

### 4. 合同变更历史流水（`RecycleContractHistories`）
- 新建表 `RecycleContractHistories`（无 FK，索引 `(ProId, ContractId, Version)`），由 `RecycleContractAppService` 在创建与编辑的同一个 `[UnitOfWork]` 事务内追加写入。
- `Version` 自 1 递增；`Action` 为 `Created` / `Updated`；`ChangesJson` 存结构化字段差异（`RecycleContractChangeItem` 列表）；`SnapshotJson` 存保存后的合同完整快照。无实质变化时不写入新历史。

### 5. 车辆归属运输方与全局车牌唯一
- `RecycleVehicle` 新增 `TransporterCompanyId (Guid?)` 与 `TransporterCompanyName (string?)`（数据库可空兼容存量车辆，业务层创建/更新校验必填），保留 `TransporterName`（运输人姓名）。
- 沿用项目内跨公司全局车牌唯一校验；冲突时在错误消息中附带已有车辆的 `TransporterCompanyName`。
- 过磅与收货流程暂不校验车辆所属运输方与合同运输方的匹配关系。
