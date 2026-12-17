## MODIFIED Requirements

### Requirement: Admin updates page separates Urban and Recycle by product tab

Admin SHALL separate Urban (`5001`) and Recycle (`5020`) operations into independent per-product navigation groups and routes without a shared "工控机运维" group or an in-page product switcher tab. `ClientUpdatesView.vue` SHALL receive `productCode` from its route (`/urban/client-updates` for `5001`, `/recycle/client-updates` for `5020`), load only that product's OTA catalog and online clients, and pass `expectedProductCode` when triggering an update.

#### Scenario: Navigating to Recycle updates route isolates catalog and clients

- **WHEN** an operator opens `/recycle/client-updates` under the Recycle (`5020`) navigation group
- **THEN** the page SHALL request `/api/admin/client-ota/catalog?productCode=5020` and `/api/admin/client-ota/online-clients?productCode=5020`
- **AND** the page SHALL NOT render an in-page product switcher tab
- **AND** the client table SHALL show only online clients whose `productCode` is `5020`

## ADDED Requirements

### Requirement: Admin client logs isolate online clients by product code

`GET /api/admin/client-logs/online-clients` SHALL accept an optional `productCode` query parameter. `ClientLogsView.vue` SHALL receive `productCode` from its route (`/urban/client-logs` for `5001`, `/recycle/client-logs` for `5020`) and list only online clients belonging to that product.

#### Scenario: Recycle logs page lists only 5020 online clients

- **WHEN** an operator opens `/recycle/client-logs`
- **THEN** the page SHALL request `/api/admin/client-logs/online-clients?productCode=5020`
- **AND** only online clients registered under product code `5020` SHALL appear in the selector

### Requirement: Project page cross-links target the matching product domain

Cross-page navigation from `ProjectListView.vue` to client logs or client updates SHALL route to `/recycle/client-logs` or `/recycle/client-updates` when `productCode === 5020`, and to `/urban/client-logs` or `/urban/client-updates` when `productCode === 5001`.

#### Scenario: Jumping from a Recycle project IPC to client updates

- **WHEN** an operator clicks the update action for an IPC row on `/recycle/projects`
- **THEN** the router SHALL navigate to `/recycle/client-updates?q=<clientId>`
- **AND** the target page SHALL remain scoped to product code `5020`

### Requirement: Admin provides cross-project Recycle weighing records with retry reporting

Admin SHALL provide a "称重记录" page under the Recycle (`5020`) navigation group at `/recycle/weighing` for operations staff to inspect customer usage across all `5020` projects. The page SHALL query `RecycleTransportRecords` with filters for project name, plate number, date range, transport status, and sync status, display fields aligned with Recycle Web (`车牌`, `运输人`, `状态`, `合同`, `产品`, `毛/皮/净`, `出货时间`, `收货时间`, `卸点`, `出货照片`, `收货照片`, plus `所属项目` and `同步状态`), and provide a retry-reporting action that invokes `IRecycleCityReportAppService` for that record's project without faking success. The Recycle project list (`/recycle/projects`) SHALL provide a "称重记录" quick link navigating to `/recycle/weighing?proName=<proName>`.

#### Scenario: Operator retries city platform reporting from Admin Recycle weighing page

- **WHEN** an operator opens `/recycle/weighing` and clicks "重试上报" on an unsynced or failed transport record
- **THEN** Admin SHALL call the backend retry endpoint using that record's `ProId` and `Id`
- **AND** the UI SHALL display the actual platform result or skip reason and refresh the row's sync status
