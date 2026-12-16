# company-send-bill-query-detail Specification

## Purpose
TBD - created by archiving change fix-solidwaste-offset-and-company-send-detail. Update Purpose after archive.
## Requirements
### Requirement: 企业端发料明细页对齐卡片单据结构并正确跳转详情
企业端发料明细页（`src/views/company/querycenter/sendindex.vue`）SHALL 按 `GET /Company/MaterialOrder/query`（`GetListBill`）返回的 `MaterialOrderQueryListView` 卡片结构渲染单据头信息（单号、单位、车牌号、出场时间）与 `childNode` 商品明细；点击「查看详情」时 SHALL 使用 `item.id` 跳转 `/company/querycenter/senddetail/{id}/0`；在固废模式下 SHALL 展示固废类型、固废街道、固废单号筛选条件。

#### Scenario: 企业端发料明细列表展示完整单据与商品信息
- **WHEN** 用户访问企业端发料明细页且 `/Company/MaterialOrder/query` 返回包含 `id`、`orderNo`、`providerName`、`truckNo`、`outTime`、`offsetResult`、`childNode` 的分页数据
- **THEN** 页面以卡片形式正确渲染单据头与每条 `childNode` 的商品名称、规格型号、实际/运单数量、实际/运单重量、偏差结果与单据来源，不再出现空白表格列

#### Scenario: 点击查看详情传递正确的订单主键 ID
- **WHEN** 用户在企业端发料明细页点击某条 `id = 68030` 的单据的「查看详情」按钮
- **THEN** 路由跳转到 `/company/querycenter/senddetail/68030/0` 而非 `/company/querycenter/senddetail/0/0`

#### Scenario: 固废模式下企业端发料明细页展示固废筛选条件
- **WHEN** 拥有固废产品权限的企业端用户访问发料明细页
- **THEN** 查询区展示「固废类型」「固废街道」「固废单号」筛选项，查询时将其随请求参数提交给 `/Company/MaterialOrder/query`

### Requirement: 企业端发料详情页正确渲染偏差结果、图片与固废信息
企业端发料详情页（`src/views/company/querycenter/senddetail.vue`）SHALL 使用比较运算符渲染偏差结果（不得使用赋值运算符覆盖 `detail.basicInfo.offsetResult`），使用 `comImage`/`fullImage` 渲染运单与进出场照片，并在固废模式下展示固废类型、街道、固废单号。

#### Scenario: 偏差结果为正常时正确显示正常标签
- **WHEN** 企业端发料详情页加载 `detail.basicInfo.offsetResult` 为 `"正常"` 的订单
- **THEN** 页面显示绿色「正常」标签，不再错误显示「超正差」

#### Scenario: 详情页正常渲染运单与进出场照片
- **WHEN** `GET /Company/MaterialOrder/getDetail` 返回的 `billImageList`、`joinImageList`、`outImageList` 包含 `fullImage`（及可选 `comImage`）
- **THEN** 页面使用 `comImage || fullImage` 展示缩略图，点击预览展示 `fullImage`

#### Scenario: 固废模式用户查看含固废信息的发料详情
- **WHEN** 固废模式用户在企业端查看包含 `solidWasteType`、`street`、`solidWasteOrderNumber` 的发料详情
- **THEN** 页面在基本信息区展示固废类型、街道和固废单号

### Requirement: 服务端订单详情接口具备空值保护
`MaterialOrderService.GetDetail(int id)` SHALL 在查询不到对应有效订单时返回安全空对象，不得抛出 `NullReferenceException`。

#### Scenario: 传入不存在的订单 ID 调用 GetDetail
- **WHEN** 调用 `MaterialOrderService.GetDetail(0)` 或传入已删除/不存在的 `id`
- **THEN** 方法不抛出异常，返回带有默认空 `BasicInfo` 与空集合的 `MaterialOrderDetailView`

