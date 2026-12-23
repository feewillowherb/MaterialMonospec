# Design: 资源化强归属运力、平坦化只读车辆查询与合同收货地址联动

## 1. 强归属运力模型（后端约束）

不新增表结构或数据库外键，沿用 `RecycleCompany.BuyerCompanyId`（仅 `Role = Transporter`）逻辑外键，在应用服务层强制以下不变量：

1. **创建运输方（`IRecycleBuyerAppService.CreateTransporterAsync`）**：
   - `input.BuyerCompanyId` 必须非空且为当前项目内启用的 `Buyer`，否则抛出 `RECYCLE:BUYER_REQUIRED` / `RECYCLE:NOT_FOUND`。
   - `BindTransporterAsync` 仅允许为指定购买方创建全新运输方，拒绝传入已有 `TransporterCompanyId` 或跨购买方转移（`RECYCLE:TRANSPORTER_BUYER_IMMUTABLE`）。
2. **修改运输方（`IRecycleBuyerAppService.UpdateTransporterAsync`）**：
   - 仅允许修改 `Name`（同项目内运输方名称唯一），并同步更新名下所有 `RecycleVehicle.TransporterCompanyName`。
   - 若调用方试图更改为其他 `BuyerCompanyId`，抛出 `RECYCLE:TRANSPORTER_BUYER_IMMUTABLE`；不再调用 `UnbindBuyer()`。
3. **删除运输方（`IRecycleBuyerAppService.DeleteTransporterAsync`）**：
   - 端点：`DELETE /api/transporters/{id:guid}`。
   - 校验名下不存在任何 `RecycleVehicle`（`TransporterCompanyId == id`），若有车辆则抛出 `RECYCLE:TRANSPORTER_HAS_VEHICLES`；无车辆时物理/软删除该运输方记录。
4. **禁止解绑与批量绑定**：
   - `UnbindTransporterAsync` 抛出 `RECYCLE:TRANSPORTER_UNBIND_DISABLED`。
   - `BatchBindTransportersAsync` 抛出 `RECYCLE:TRANSPORTER_BIND_DISABLED`。
5. **车辆归属校验（`RecycleVehicleAppService`）**：
   - `CreateAsync` / `UpdateAsync` 通过已有运输方解析，要求该运输方已归属有效购买方（`BuyerCompanyId != null`），否则抛出 `RECYCLE:TRANSPORTER_BUYER_REQUIRED`；不再允许隐式新建无归属运输方。

## 2. 合同收货地址单一事实来源（实时同步购买方）

1. **实体领域方法（`type-owned-methods`）**：
   - 在 `RecycleContract` 新增实例方法 `SyncShipAddressFromBuyer(string shipAddress)`，由实体自身维护 `ShipAddress` 合法性与同步状态（若地址变更且非空则更新）。
2. **读取实时取自购买方（`RecycleContractAppService.BuildPageDtosAsync`）**：
   - 查询当前项目 `Buyer` 公司字典；若合同存在 `BuyerCompanyId` 且对应购买方 `Address` 非空，直接以购买方最新 `Address` 作为返回 DTO 的 `ShipAddress`。
3. **创建与编辑合同强制来源**：
   - `CreateAsync` 忽略前端提交的 `input.ShipAddress`，直接读取 `buyer.Address`；若 `buyer.Address` 为空，抛出 `RECYCLE:BUYER_ADDRESS_REQUIRED`（提示先在「购买方管理」中维护收货地址）。
   - `UpdateAsync` 同样使用购买方当前 `Address`（若购买方地址非空），不接受前端在合同中篡改收货地址。
   - `RecycleWebEndpoints` 的 `POST /api/contracts` 与 `PUT /api/contracts/{id}` 不再要求前端显式传入非空 `input.Address`，交由服务层按购买方解析校验。
4. **购买方修改收货地址同步联动**：
   - `RecycleBuyerAppService.UpdateBuyerAsync` 保存购买方后，若该购买方存在有效合同且新地址非空，调用 `contract.SyncShipAddressFromBuyer(buyer.Address)` 同步持久化，确保称重自动匹配（`UnloadPoint`）与后台上报与前端展示完全一致。

## 3. 前端界面收口

1. **`Buyers.vue`**：
   - 列表与弹窗中「默认收货地址」→「收货地址」；「绑定运输方」→「运输方」；运力筛选选项改为「有运输方 / 无运输方」。
   - 移除顶部「未绑定运输方」按钮与路由跳转逻辑。
   - 宽抽屉移除「绑定已有运输方」按钮及弹窗、「改绑」按钮及弹窗、「解绑」按钮；顶部操作条仅保留「新增运输方」表单；右侧选中运输方头部提供「编辑名称」弹窗与「删除」（`vehicleTotal > 0` 时禁用）按钮。
2. **`Vehicles.vue`**：
   - 彻底移除左栏运输方列表与全部写操作（录入、编辑、删除、批量删除、启用开关）。
   - 重构为全宽分页主表，首列突出展示「车牌号」，次级列为「皮重(吨)」「所属购买方」「所属运输方」「运输人」「联系电话」「状态（只读标签）」；支持按车牌号、购买方、运输方、运输人、启用状态筛选，点击表内购买方/运输方可一键过滤。
3. **`Contracts.vue`**：
   - 列表、新建/编辑表单、详情基本信息、变更历史快照移除「运输方」。
   - 新建/编辑表单中「收货地址」改为只读 label 样式文本（不渲染 `<el-input>`），实时显示所选购买方的最新收货地址；打开弹窗时刷新购买方列表确保地址最新。
   - 产品明细编辑与详情主表/子表：「累计重量(吨)」→「出货重量(吨)」；展开子表标题改为「`「产品名」合同记录（N 条）`」并移除「批次」列与「归档时间」列；主行与列表标签统一为「合同记录」。
   - 列表列「累计履约」→「已出货」；详情顶卡「累计货物重量」→「已出货重量」、「累计货物金额」→「已出货金额」，并暂时隐藏顶卡「合同约定 X 吨 · Y%」进度区、「超总量」总标签与「合同约定总额」。
   - 调整数量弹窗：「当前批次」→「当前记录」，「已累计」→「已出货」。
4. **`MobileVehicleForm.vue`**：
   - 移除「绑定购买方」下拉，改为从已有运输方下拉中选择并只读展示归属购买方，与后端强归属约束一致。

## 4. 风险与权衡

- **历史无地址购买方新建合同**：若某购买方未填写收货地址，创建合同时会给出明确错误提示引导去「购买方管理」补录，避免产生空地址合同。
- **138 测试库现存未绑定运输方**：通过更新 `pipelines/graphs/urban/recycle-web-lab-reset-seed/scripts/plan-reset-seed.ts` 消除游离运输方并执行全量清库重灌。
