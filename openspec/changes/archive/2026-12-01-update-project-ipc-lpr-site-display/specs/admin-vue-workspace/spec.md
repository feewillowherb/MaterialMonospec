## MODIFIED Requirements

### Requirement: Project management list with multi-IPC redundancy and inline LPR status
The Urban (`5001`) and Recycle (`5020`) project management pages SHALL label the client status column as `工控机`, narrow the default width of `项目地址`, format `授权过期时间` as `yyyy-MM-dd`, remove the `设备` action button and device detail modal, display `抓拍机` (LPR) status directly in the table while discarding scale and camera UI indicators, and support multiple IPCs under a single project/access code via aggregated status badges and an expandable IPC sub-table.

#### Scenario: Single-IPC and multi-IPC projects render accurately
- **WHEN** the operator views the project management list
- **THEN** single-IPC projects SHALL display `在线`, `离线`, or `未注册` in the `工控机` column and `在线`, `离线`, `在线 X/Y`, `异常 X/Y`, or `未上报` in the `抓拍机` column
- **AND** multi-IPC projects SHALL display aggregated counts (such as `在线 2/2` or `异常 1/2`) and allow expanding a sub-table listing each IPC's identifier, status, LPR status, app version, last online time, and per-IPC log/update navigation

#### Scenario: Project address, authorization date, and actions match streamlined spec
- **WHEN** the project management table renders
- **THEN** `授权过期时间` SHALL be formatted as `yyyy-MM-dd` (or `-` when absent)
- **AND** the actions column SHALL NOT render a `设备` button
- **AND** `项目地址` SHALL use a compact default width with full-text tooltip on hover

#### Scenario: Expandable IPC LPR status shows site and station
- **WHEN** the operator expands a project's IPC sub-table and an IPC has structured LPR items with `urbanSiteType` and/or `siteType`
- **THEN** the `抓拍机状态` detail text SHALL display Chinese labels for 场地 (`urbanSiteType`) and 站点 (`siteType`) alongside each LPR name and online/offline status
- **AND** the aggregated `抓拍机` column tooltip SHALL include the same 场地/站点 labels when present
- **WHEN** an LPR item omits those fields (legacy client)
- **THEN** the UI SHALL still render name and status without error
