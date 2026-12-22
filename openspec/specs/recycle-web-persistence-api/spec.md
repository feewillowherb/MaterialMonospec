# recycle-web-persistence-api Specification

## Purpose
TBD - created by archiving change add-recycle-web-abp-module. Update Purpose after archive.
## Requirements
### Requirement: Business pages use Recycle application services

The vehicle, contract, daily-production, and transport pages on `UrbanManagement.Recycle` SHALL read and write through the existing Recycle application services for the bound SourceProId. The in-memory mock store SHALL be removed. Identifiers exchanged with the page SHALL be the persistent Guid values. Restarting the site SHALL leave previously saved rows available.

#### Scenario: Vehicle survives restart

- **WHEN** an authenticated user creates a vehicle and the site process starts again
- **THEN** the vehicle list returns that same vehicle
- **AND** the list does not come from the removed memory store

#### Scenario: Contract details stay with the contract service

- **WHEN** an authenticated user saves a contract with product lines and more than one transporter
- **THEN** the contract, its details, and its transporter rows are stored by the Recycle contract service
- **AND** the page reads those rows back from that service

### Requirement: Page weights stay exact

The pages SHALL display and submit kilogram values and their exact tonne conversion from the Recycle DTOs. A weight input SHALL NOT round or fix the value to one decimal place. Changing a vehicle tare or a company name SHALL NOT rewrite the tare, owner, transporter, or company snapshot already stored on a transport or contract row.

#### Scenario: Decimal kilograms remain decimal

- **WHEN** a user enters a tare of 1234.5 kilograms
- **THEN** the saved vehicle tare is 1234.5 kilograms
- **AND** the page shows the exact tonne conversion 1.2345

#### Scenario: Later catalog edit keeps the old snapshot

- **WHEN** a transport row has already stored a vehicle tare and the vehicle tare is edited afterward
- **THEN** the transport row keeps the tare stored at receiving time

### Requirement: Transport completion uses the same project

The transport page SHALL submit contract, material, and receiving completion through the Recycle transport service. The service SHALL reject a contract or material that belongs to another project. A missing or disabled vehicle SHALL leave tare and net empty. The page SHALL NOT mark a city-platform send as succeeded.

#### Scenario: Completion cannot cross projects

- **WHEN** a transport completion names a contract or material outside the bound SourceProId
- **THEN** the transport service rejects the completion
- **AND** the transport row does not gain that contract or material snapshot

#### Scenario: No external response is not success

- **WHEN** a user triggers a batch or platform report from the page and no external platform response has been recorded
- **THEN** the row sync status is not Succeeded

### Requirement: Vehicle list shows stored facts only

The vehicle page SHALL show each vehicle's `CreationTime` as `Asia/Shanghai` clock time in `yyyy-MM-dd HH:mm`. A UTC instant at 16:00 or later SHALL display on the next calendar day. The page SHALL NOT show a vehicle run-status column, run-status filter, run-status editor, import action, or a city-report column. The existing vehicle report action SHALL remain available.

#### Scenario: Creation time crosses the UTC date boundary

- **WHEN** a vehicle `CreationTime` is 2026-11-19 16:30 UTC
- **THEN** the vehicle list shows 2026-11-20 00:30

#### Scenario: Placeholder vehicle controls are absent

- **WHEN** an authenticated user opens 车辆管理
- **THEN** the page has no 车辆状态 column, filter, or editor
- **AND** the page has no 批量导入 action and no 市上报 column

### Requirement: Contract report status uses the stored enum

The contract page SHALL display `None` and `Pending` as 「未上报」, `Succeeded` as 「已上报」, and `Failed` as 「上报失败」. Filters SHALL compare the stored enum. The 「未上报」 filter SHALL match both `None` and `Pending`. The page SHALL show 「已上报」 only for `Succeeded`, which remains limited to a recorded platform response code of 200. After a contract batch report returns, including failure or partial success, the page SHALL reload the contract list.

#### Scenario: Unreported filter matches both open states

- **WHEN** the user filters 合同管理 by 「未上报」
- **THEN** rows stored as `None` and rows stored as `Pending` are both included
- **AND** a row stored as `Succeeded` is excluded

#### Scenario: Failed batch report still refreshes the list

- **WHEN** a contract batch report returns a failure or a partial success
- **THEN** the page reloads the contract list before showing the result

### Requirement: Contract page does not offer a placeholder attachment

The contract page SHALL NOT offer a PDF picker, a list action that only shows a file name, or an attachment column. A new contract SHALL start with an empty producer. The page SHALL validate required contract fields before submit.

#### Scenario: New contract starts blank

- **WHEN** the user opens 新建合同 twice
- **THEN** the producer field is empty both times

### Requirement: Transport list shows stored trip facts

The transport page SHALL show `WeighedAt` as 「过磅时间」, the stored `TransporterName` snapshot, and `UnloadPoint` as 「卸点」. `WeighedAt` SHALL use the same `Asia/Shanghai` display rule as vehicle creation time when its kind is UTC, and SHALL keep an unspecified clock time unchanged. Status SHALL be 「待补皮重」 when tare is missing, 「待收货」 when the row is weighed and `ReceivingTime` is empty, and 「已收货」 when `ReceivingTime` is present. The page SHALL NOT show the old phase filter, the transport batch-report button, or the selection column used only by that button. For rows that are not 「已收货」, the page SHALL offer a 删除 action that asks for confirmation before calling the transport delete API.

#### Scenario: Weighed row waiting for receipt

- **WHEN** a transport row has a tare and no `ReceivingTime`
- **THEN** the list status is 「待收货」
- **AND** 过磅时间 shows `WeighedAt`
- **AND** 卸点 shows `UnloadPoint`

#### Scenario: Transport batch report control is absent

- **WHEN** an authenticated user opens 运输清单
- **THEN** the page has no phase filter, no 批量上报 button, and no selection column

#### Scenario: Delete is shown only before receipt

- **WHEN** a transport row has no `ReceivingTime`
- **THEN** the row shows 删除 alongside 收货
- **WHEN** a transport row has `ReceivingTime`
- **THEN** the row shows 查看 only and has no 删除 action

#### Scenario: Delete asks for confirmation

- **WHEN** the user clicks 删除 on an eligible row
- **THEN** a confirmation dialog appears before any delete request is sent

### Requirement: Transport completion feedback uses the HTTP result

The receive form SHALL still preview the selected contract buyer and address. Saving SHALL submit `ContractId`, `ContractDetailId`, and `MaterialId` and SHALL run the existing service validation. The service SHALL continue to store the contract `ShipAddress` as the unload point. `ReceivingTime` SHALL remain editable. Success and failure messages SHALL come from the HTTP status and response body. A manual weigh dialog SHALL start with an empty plate and an empty gross weight, and SHALL keep the existing weight precision.

#### Scenario: Receive error is the response body

- **WHEN** transport completion is rejected
- **THEN** the page shows the error from the response body
- **AND** the page does not substitute a fixed success sentence

#### Scenario: Manual weigh opens empty

- **WHEN** the user opens 过磅 for the first time and again after closing it
- **THEN** the plate and gross weight are empty both times

### Requirement: Production management stays hidden

The current Recycle Web shell SHALL NOT show 生产管理. Opening `/productions` SHALL land on 车辆管理. The daily-production API SHALL remain available.

#### Scenario: Hidden production route returns to vehicles

- **WHEN** an authenticated user opens `/productions`
- **THEN** the shell shows 车辆管理
- **AND** the sidebar does not contain 生产管理

### Requirement: Transport rows without a plate stay visible

The transport list SHALL show 「—」 for a row whose `PlateNo` is empty, and the row SHALL keep its receive and view actions. A plate filter SHALL NOT return rows without a plate. The receiving panel SHALL show 「—」 for an empty plate until a vehicle is selected.

#### Scenario: Row without a plate is listed

- **WHEN** a transport row was received with an empty `PlateNumber`
- **THEN** the list shows 「—」 in the plate column
- **AND** the row offers 收货

#### Scenario: Plate filter skips rows without a plate

- **WHEN** the user searches the transport list by a plate
- **THEN** rows without a plate are not returned

#### Scenario: Receiving panel shows an empty plate

- **WHEN** the user opens the receiving panel of a row without a plate
- **THEN** the plate shows 「—」

### Requirement: Receiving panel selects the vehicle plate

The receiving panel SHALL show the plate of the transport row. For a row that is not received, the panel SHALL let the user replace the plate only by searching and selecting a vehicle of the current project. The panel SHALL NOT accept a typed plate that does not match a listed vehicle. For a received row, the panel SHALL show the plate as read-only.

#### Scenario: Panel shows the current plate

- **WHEN** the user opens the receiving panel of a transport row
- **THEN** the panel shows the row's plate

#### Scenario: User searches vehicles

- **WHEN** the user starts a plate change and types part of a plate
- **THEN** the options are the enabled vehicles of the current project whose plate contains the text
- **AND** the panel shows no other options

#### Scenario: Received row keeps its plate

- **WHEN** the user opens the receiving panel of a received row
- **THEN** the plate is shown as read-only and there is no plate change action

### Requirement: Saving a new plate applies the selected vehicle

`PUT /api/transports/{id}` SHALL accept an optional plate. When the plate differs from the stored one, the service SHALL require an enabled vehicle with that plate in the same project, store the new plate, and refresh the tare, net, owner and transporter snapshots from that vehicle. The net weight SHALL be recomputed from the stored gross weight. When the plate is missing from the request or unchanged, the service SHALL leave the plate and its snapshots unchanged.

#### Scenario: Vehicle exists

- **WHEN** the user saves the receiving panel with a plate that belongs to an enabled vehicle of the project
- **THEN** the transport row shows the new plate
- **AND** tare, net and transporter come from that vehicle

#### Scenario: Vehicle is unknown

- **WHEN** the request carries a plate that no enabled vehicle of the project has
- **THEN** the service rejects the save with `RECYCLE:VEHICLE`
- **AND** the transport row keeps its previous plate and snapshots

#### Scenario: Plate unchanged

- **WHEN** the user saves the receiving panel without changing the plate
- **THEN** the plate and its snapshots are unchanged

#### Scenario: Row already received

- **WHEN** a request carries a different plate for a row that already has `ReceivingTime`
- **THEN** the service rejects the save with `RECYCLE:TRANSPORT_RECEIVED`

### Requirement: Vehicle search can exclude disabled vehicles

`GET /api/vehicles` SHALL accept an `enabledOnly` flag. When it is true, the result SHALL contain only enabled vehicles of the current project. Without the flag, the result SHALL be unchanged.

#### Scenario: Enabled vehicles only

- **WHEN** `GET /api/vehicles` is called with `enabledOnly=true`
- **THEN** every returned vehicle is enabled

#### Scenario: Vehicle page is unchanged

- **WHEN** `GET /api/vehicles` is called without `enabledOnly`
- **THEN** enabled and disabled vehicles are returned as before

### Requirement: Transport list exposes all receiving proof photo URLs

`GET /api/transports` SHALL include `receivePhotoUrls` containing the ordered list of attachment URLs for all `ReceivingProof` attachments linked to each transport row, while retaining `receivePhotoUrl` as the first receiving photo URL (or null when none exists) for backward compatibility.

#### Scenario: Transport row has multiple receiving photos

- **WHEN** a transport row has two `ReceivingProof` attachments uploaded via `POST /api/transports/{id}/photos`
- **THEN** `GET /api/transports` SHALL return both attachment URLs in `receivePhotoUrls`
- **AND** `receivePhotoUrl` SHALL equal the first URL in `receivePhotoUrls`

#### Scenario: Transport row has no receiving photo

- **WHEN** a transport row has no `ReceivingProof` attachments
- **THEN** `GET /api/transports` SHALL return an empty array for `receivePhotoUrls`
- **AND** `receivePhotoUrl` SHALL be null

### Requirement: Vehicle plate numbers are unique per project and toggleable on desktop

`RecycleVehicleAppService` SHALL reject creating or updating a vehicle when another non-deleted vehicle in the same project already uses the same plate number (case-insensitive after trimming), returning `RECYCLE:VEHICLE_DUPLICATE`. The desktop vehicle page (`Vehicles.vue`) SHALL provide an enable/disable switch in both the table row and the create/edit dialog, and SHALL display server validation error messages on save failure.

#### Scenario: Duplicate plate number is rejected on create

- **WHEN** a user attempts to create a vehicle with a plate number that already exists in the current project
- **THEN** the service SHALL reject the request with `RECYCLE:VEHICLE_DUPLICATE`
- **AND** no duplicate vehicle row SHALL be inserted

#### Scenario: Desktop vehicle switch updates enabled status

- **WHEN** a user toggles the enable/disable switch on a vehicle row in `Vehicles.vue`
- **THEN** the page SHALL send `PUT /api/vehicles/{id}` with the updated `isEnabled` value
- **AND** the vehicle's enabled state SHALL persist

### Requirement: Web 市平台上报结果回写

Web SHALL 对已确认市平台契约的业务上报动作发送真实请求，持久化各单据的发送尝试，并仅在确认外部平台成功后标记为已上报。

#### Scenario: 外部确认成功

- **WHEN** 项目用户对符合要求的业务单据触发上报且外部平台明确确认成功
- **THEN** 该单据状态和时间更新，尝试历史可查询

#### Scenario: 失败或结果未知

- **WHEN** 平台拒绝、超时或批量部分成功
- **THEN** 逐单保留实际结果，失败或未知单据不标记成功

### Requirement: Web 用持久标识补全运输单

Web SHALL 将合同、合同明细及材料的持久标识提交给服务。服务 SHALL 校验明细属于所选合同、材料与明细一致，并从项目内可信资料生成快照。合同页面 SHALL 支持同一合同的多运输人保存和回读。

#### Scenario: 补全后回读

- **WHEN** 用户选择项目内有效合同明细和材料并保存
- **THEN** 台账回读显示所选关联及其快照

#### Scenario: 关联不一致

- **WHEN** 提交其他项目的对象或其他合同的明细
- **THEN** 请求被拒绝且原运输单保持原有数据

#### Scenario: 合同多个运输人

- **WHEN** 用户保存一份含多运输人的合同并重新打开
- **THEN** 页面回读完整的运输人列表

### Requirement: 收货修改过磅毛重

收货页 SHALL 只允许修改过磅记录中的毛重。净重 SHALL 由毛重减皮重重算，页面 SHALL NOT 提供直接修改净重的输入。

#### Scenario: 修改毛重

- **WHEN** 用户在收货页修改毛重并保存
- **THEN** 运输单毛重更新，净重按皮重重新计算

#### Scenario: 净重只读

- **WHEN** 用户打开尚未收货的收货页
- **THEN** 净重只显示计算结果，没有可编辑输入

#### Scenario: 已收货只查看

- **WHEN** 运输单状态为已收货
- **THEN** 列表操作是查看，打开后合同、毛重、收货时间和收货图片都不能修改，也没有保存

### Requirement: 运输清单按时间和资料筛选

运输清单 SHALL 提供过磅时间范围，打开时默认选中今天。清单 SHALL 同时按合同、公司、材料筛选。公司匹配该合同的生产方、购买方或运输方。

#### Scenario: 默认今天

- **WHEN** 用户打开运输清单
- **THEN** 过磅时间范围是今天，列表只显示今天过磅的运输单

#### Scenario: 按合同公司和材料筛选

- **WHEN** 用户选择合同、公司或材料并搜索
- **THEN** 列表只保留符合所选条件的运输单

#### Scenario: 清空条件

- **WHEN** 用户清空合同、公司、材料或过磅时间并搜索
- **THEN** 被清空的条件不再参与筛选，列表仍然显示

### Requirement: 合同材料写入使用合同材料类型

合同保存 SHALL 通过 `RecycleContractMaterial` 写入每条合同材料。服务 SHALL NOT 引用已删除的合同明细类型。

#### Scenario: 保存合同材料

- **WHEN** 用户提交一份带材料标识的合同
- **THEN** 服务用合同材料类型创建并保存这些材料行

### Requirement: Transport delete soft-removes unreceived rows

The Recycle transport service SHALL expose delete for the bound SourceProId. Delete SHALL set the transport aggregate soft-deleted through the existing ABP audit delete path and SHALL remove the row from authenticated list results. Delete SHALL reject rows that already have `ReceivingTime`.

#### Scenario: Soft delete succeeds

- **WHEN** `DELETE /api/transports/{id}` targets a row without `ReceivingTime` in the bound project
- **THEN** the response is successful with no body
- **AND** a subsequent list request does not return that id

#### Scenario: Received row cannot be deleted

- **WHEN** `DELETE /api/transports/{id}` targets a row with `ReceivingTime`
- **THEN** the service rejects the delete
- **AND** the row remains in the list

### Requirement: 合同查看详情、编辑与变更历史页面
`UrbanManagement.Recycle` SHALL 提供合同详情查看、合同编辑及变更历史流水查询接口与页面。合同列表、详情及编辑页 SHALL 展示按事实金额汇总的累计货物重量（吨）与累计货物金额（元），以及每条产品明细的履约统计。编辑合同时合同编号只读；已被运输单引用的产品明细 SHALL 保留原 ID 且禁止删除或更换材料。

#### Scenario: 查看合同详情与变更历史
- **WHEN** 用户在合同列表点击查看或历史
- **THEN** 页面展示合同基本信息、产品明细、累计货物重量与累计事实金额，或展示按版本倒序排列的变更历史流水

### Requirement: 合同与车辆接入统一公司选择与沉淀
`UrbanManagement.Recycle` SHALL 暴露 `GET /api/companies` 供合同页（生产方、购买方、运输方）与车辆页（所属运输方）检索选择或自由输入。车辆录入与编辑 SHALL 要求填写所属运输方，保留运输人姓名；重复车牌报错 SHALL 附带当前所属运输方信息。

#### Scenario: 车辆归属运输方且车牌跨公司唯一
- **WHEN** 用户录入已存在于其他运输公司的车牌
- **THEN** 服务拒绝保存并返回包含当前所属运输方的重复提示

