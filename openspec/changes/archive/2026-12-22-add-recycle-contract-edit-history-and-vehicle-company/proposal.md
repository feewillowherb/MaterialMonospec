# Proposal: Recycle 合同编辑、变更历史、事实价格统计与车辆归属运输方

## Why

当前 Recycle Web 仅支持新建和列表查看合同，无法编辑合同、查看字段级变更历史，也无法在合同中查看累计货物重量与按收货时事实单价锁定的累计金额；同时合同中的生产方、购买方、运输方仍是纯文本输入，尚未接入 `RecycleCompanies` 通用基础表，且车辆管理尚未归属运输公司，不利于按单位维度沉淀与追溯台账。

## What Changes

1. **合同查看、编辑与变更历史流水**：
   - 合同编号在项目内唯一，且创建后不允许修改。
   - 支持编辑合同基本信息（签订日期、生产方、购买方、运输方、收货地址）及产品明细（单价、总量、用途与新增/删除未引用行）；已被运输单引用的产品明细保留原 ID，禁止删除或更换材料。
   - 单价单位统一为 **元/吨**；单价与总量均不得为负数，合同总量可任意修改（允许修改为小于当前累计货物重量）。
   - 新增独立变更历史表 `RecycleContractHistories`，新建与每次实质编辑在同一事务内追加版本号、操作人、时间、字段级前后对比（`ChangesJson`）及完整快照（`SnapshotJson`）。
2. **合同累计货物重量与事实价格统计**：
   - 运输单收货完成时按所选合同明细当前单价（元/吨）与净重计算并锁定 `UnitPricePerTonne` 与 `Amount`；后续修改合同单价不重算已计价运输单。
   - 合同列表、详情及编辑页按明细与整份合同展示累计货物重量（吨）与累计货物金额（元，按事实金额汇总），并在超合同时给出清晰提示。
3. **统一公司表与车辆归属运输方**：
   - 复用 `RecycleCompanies` 表，`Address` 改为非必填（可空），合同 `ShipAddress` 保持必填。
   - 暂无独立公司管理页，合同（生产方/购买方/运输方）与车辆（所属运输方）统一支持搜索选择或自由输入，保存时按项目内名称自动匹配或沉淀到 `RecycleCompanies` 并绑定逻辑 `CompanyId`。
   - `RecycleVehicle` 新增必填所属运输方（`TransporterCompanyId` / `TransporterCompanyName`），保留原有运输人姓名（`TransporterName`）；保持车牌在项目内跨公司全局唯一，并在重复提示中附带当前所属运输方。

## Capabilities

- `recycle-reference-catalogs`（MODIFIED：公司地址改为可空，支持按名自动沉淀）
- `recycle-business-ledgers`（MODIFIED：合同编号唯一与不可修改、元/吨单价、事实价格锁定、合同变更历史表、车辆所属运输方）
- `recycle-web-persistence-api`（MODIFIED：合同详情/编辑/变更历史 API 与页面、公司下拉 API、车辆所属运输方筛选与表单）

## Impact

- 涉及子仓库：`repos/UrbanManagement`（`UrbanManagement.Core`、`UrbanManagement.Recycle`、`UrbanManagement.Core.Tests`）。
- 涉及数据库：`RecycleDbContext` 新增迁移（`RecycleCompanies.Address` 改为可空、`RecycleVehicles` 新增所属运输方列、`RecycleTransportRecords` 新增事实单价与金额列并一次性回填存量已收货记录、新建 `RecycleContractHistories` 表）。
- Mode A（Trunk-direct）：改动分支 `add-recycle-contract-edit-history-and-vehicle-company`。
