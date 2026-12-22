# recycle-business-ledgers Specification

## Purpose
TBD - created by archiving change add-recycle-business-persistence. Update Purpose after archive.
## Requirements
### Requirement: 独立业务台账
系统 SHALL 持久化车辆、合同及独立产品明细、合同变更历史流水、日产量、运输清单；合同明细 SHALL 保存数量（kg）、单价（元/吨）和金额（吨 × 单价），日产量 SHALL 不随出厂净重自动增减。ownerName SHALL 表示车主并与运输人分开；车辆 SHALL 归属所属运输方（`TransporterCompanyId` / `TransporterCompanyName`）且保留运输人姓名（`TransporterName`）。

#### Scenario: 同材料不同合同
- **WHEN** 不同合同使用同一材料并填写不同单价和数量
- **THEN** 分别保存各自合同明细，材料目录不被改写

### Requirement: 一次称重一单与幂等
运输清单 SHALL 以一次称重为粒度，按 ProId、来源客户端、来源记录 Id 防重；不同内容复用相同来源键 SHALL 明确拒绝。

#### Scenario: 重传称重
- **WHEN** 同一来源记录重复提交相同称重内容
- **THEN** 返回已有记录且数据库仍只有一单

### Requirement: 皮重快照和不完整数据
平台 SHALL 保存接收时车辆皮重快照并以毛重减皮重算净重；未找到启用车辆或皮重不可用时 SHALL 保留毛重并标记待补全，净重留空。

#### Scenario: 车辆皮重后改
- **WHEN** 车辆皮重在单据生成后被修改
- **THEN** 既有运输清单皮重和净重不被静默重算

### Requirement: 重量无损保存和外发
Recycle 重量和数量 SHALL 使用 kg 与 decimal；外发 SHALL 按目标单位精确换算并保留小数，SHALL NOT 取整或截断；存储无法无损表示的输入 SHALL 明确拒绝。

#### Scenario: 小数公斤转吨
- **WHEN** 重量为 1234.56789 kg 且目标字段单位为吨
- **THEN** 输出数值 1.23456789，不输出整数或按 UI 位数截断的值

### Requirement: 精度越界不得静默舍入
系统 SHALL 在持久化前验证范围与精度。

#### Scenario: 小数位超限
- **WHEN** 提交超出重量列可表示小数位的值
- **THEN** 明确返回验证错误，不落入已舍入数据

### Requirement: 附件项目归属
附件 SHALL 使用 Recycle 独立元数据和项目存储命名空间，区分现场、合同和收货凭据。

#### Scenario: 附件跨项目读取
- **WHEN** 项目 A 用户请求项目 B 附件
- **THEN** 拒绝访问且不暴露文件内容或存储路径

### Requirement: 同步真实状态和尝试历史
业务行 SHALL 保存最新上报状态及时间，每次真实发送 SHALL 留独立尝试记录；SHALL NOT 将 mock 操作或仅排队标为上报成功。

#### Scenario: 发送失败
- **WHEN** 后续发送器调用目标 API 失败
- **THEN** 记录失败尝试和摘要，业务状态不标记成功

### Requirement: 合同编号项目内唯一且不可修改
合同编号在同一项目的未删除合同中 SHALL 唯一（忽略前后空格与大小写）；合同创建后 SHALL NOT 允许修改合同编号。

#### Scenario: 重复合同编号被拒绝
- **WHEN** 用户在同一项目下创建已存在合同编号的新合同
- **THEN** 服务拒绝保存并返回 `RECYCLE:CONTRACT_DUPLICATE`

#### Scenario: 编辑合同禁止修改合同编号
- **WHEN** 用户在编辑合同请求中提交与原合同不同的合同编号
- **THEN** 服务拒绝保存并返回 `RECYCLE:CONTRACT_NO_IMMUTABLE`

### Requirement: 合同变更历史流水与事实价格锁定
合同新建与每次实质编辑 SHALL 在同一事务内向 `RecycleContractHistories` 追加一条含版本号、操作人、时间、字段级前后对比及完整快照的记录。运输单收货完成时 SHALL 按所选合同明细当前单价（元/吨）计算并锁定事实单价与事实金额；已计价运输单 SHALL NOT 因后续修改合同单价而重算。

#### Scenario: 改价不影响已收货运输单的累计事实金额
- **WHEN** 某合同明细在单价 80 元/吨时完成一车 10 吨收货（锁定金额 800 元），随后合同单价改为 100 元/吨
- **THEN** 该合同累计货物重量为 10 吨、累计货物金额仍为 800 元
- **AND** 合同变更历史流水记录单价由 80 变更为 100

#### Scenario: 合同总量可修改为小于累计货物重量且非负
- **WHEN** 某合同明细累计货物重量为 320 吨，用户将合同总量修改为 300 吨且单价非负
- **THEN** 保存成功并记录变更历史
- **WHEN** 用户将单价或合同总量修改为负数
- **THEN** 服务拒绝保存

