# Tasks

## 1. 后端强归属运输方与合同收货地址联动（`repos/UrbanManagement`）

- [x] 1.1 在 `RecycleContract` 新增 `SyncShipAddressFromBuyer(string shipAddress)` 实例方法，供购买方地址更新时同步合同地址
- [x] 1.2 更新 `RecycleBuyerAppService`：强制创建运输方必须指定购买方；`UpdateTransporterAsync` 仅允许改名并拒绝转移/解绑；新增 `DeleteTransporterAsync`（仅名下无车辆时允许删除）；禁用解绑与批量绑定并阻止跨购买方绑定；`UpdateBuyerAsync` 修改收货地址时同步更新关联合同的 `ShipAddress`
- [x] 1.3 更新 `RecycleVehicleAppService`：要求所属运输方已归属购买方，不再隐式创建游离运输方
- [x] 1.4 更新 `RecycleContractAppService` 与 `RecycleWebEndpoints`：创建/更新合同强制采用购买方最新 `Address`（未填地址时拒绝创建）；查询合同时实时返回购买方最新 `Address`；新增 `DELETE /api/transporters/{id}` 端点；调整变更历史去除运输方项

## 2. 前端界面收口与重构（`repos/UrbanManagement`）

- [x] 2.1 更新 `Buyers.vue`：移除顶部「未绑定运输方」按钮、抽屉内「绑定已有运输方」「改绑」「解绑」；保留「新增运输方」，新增「编辑名称」弹窗与无车可删的「删除」按钮；将「默认收货地址」文案改为「收货地址」
- [x] 2.2 重构 `Vehicles.vue`：移除左分栏及所有增删改启停操作，改为全宽平坦化纯只读车牌号查询表，支持车牌号、购买方、运输方、运输人、启用状态筛选与分页
- [x] 2.3 更新 `Contracts.vue`：移除列表/表单/详情/快照中的「运输方」；新建与编辑合同弹窗收货地址改为只读 label 样式实时展示购买方地址；产品展开子表改名为「合同记录」并移除「批次」「归档时间」列；「累计」文案同步改为「出货重量(吨)」「已出货」「已出货重量」「已出货金额」；暂时隐藏合同详情顶卡「合同约定」进度与「合同约定总额」
- [x] 2.4 同步更新 `MobileVehicleForm.vue` 与 `seed.ts`，移除游离运输方/绑定购买方交互

## 3. 测试、构建与 138 数据重灌部署

- [x] 3.1 更新 `RecycleBuyerBindingAndBatchingTests.cs`，覆盖强归属运输方（必填归属、改名、无车删除、有车拒删、禁解绑/改绑）与合同收货地址实时同步购买方，并运行 `dotnet test --filter Recycle` 全绿
- [x] 3.2 运行前端生产构建 `npm run build` 验证无 TypeScript/Vite 错误
- [x] 3.3 更新 `pipelines/graphs/urban/recycle-web-lab-reset-seed/scripts/plan-reset-seed.ts` 消除未绑定运输方
- [x] 3.4 归档 OpenSpec change、squash 合入 `main` 并推送
- [ ] 3.5 部署至 138 并执行 138 清理重灌测试数据
