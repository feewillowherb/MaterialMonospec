# admin-vue-workspace Specification

## Purpose
TBD - created by archiving change refactor-admin-vue-shell-and-projects. Update Purpose after archive.
## Requirements
### Requirement: Admin Vue 3 workspace shell and 3-group root navigation
The Admin web application SHALL provide a Vue 3 + Element Plus workspace shell with a collapsible dark sidebar organized into three top-level root navigation groups: `城管` (5001), `资源化` (5020), and `工控机运维` (shared). It SHALL display `工控运维管理平台` as the platform title, provide a top bar with breadcrumb, refresh, current account, and logout controls, update `document.title` on route change, and SHALL NOT include `/recycle/device-status` or a legacy multi-tab bar.

#### Scenario: Root navigation separates Urban, Recycle, and shared IPC operations
- **WHEN** an authenticated operator opens the Vue Admin workspace
- **THEN** the sidebar SHALL render three distinct root groups: `城管` (城管项目, 称重记录, 卡口进出, 成品进出, 异常审批), `资源化` (资源化项目), and `工控机运维` (客户端日志, 客户端更新)
- **AND** `document.title` SHALL reflect the active page title

#### Scenario: Unauthenticated API request redirects to login
- **WHEN** the Vue Admin frontend receives HTTP `401` from any `/api/**` endpoint
- **THEN** it SHALL redirect the browser to `/login` with the current path preserved as `returnUrl`

### Requirement: Scrollable resizable data table component
All data tables in the Vue Admin workspace SHALL render inside a bounded scrollable container with sticky headers and user-resizable column headers, persisting column widths per table in `localStorage` with a reset action.

#### Scenario: Operator drags a column header to resize
- **WHEN** the operator drags the border of any table header column
- **THEN** the column width SHALL update immediately without breaking table alignment
- **AND** the updated width SHALL be persisted in `localStorage` and restored on reload until reset

### Requirement: Wide multi-line project search selector
The shared project search selector (`ProjectRemoteSelect`) SHALL render its dropdown popper wider than the narrow trigger input and wrap long project names across multiple lines without single-line truncation, supporting fuzzy search by project name or access code.

#### Scenario: Operator searches among long similar project names
- **WHEN** the operator opens the project selector and types a keyword
- **THEN** the dropdown popper SHALL display full project names wrapped across lines alongside their access codes so visually similar prefixes remain distinguishable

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

#### Scenario: Expandable IPC LPR status shows site and station from config snapshot
- **WHEN** the operator expands a project's IPC sub-table and the server has a ClientConfigSnapshot for that IPC with `lprDevices`
- **THEN** each 抓拍机明细's 场地 (`urbanSiteType`) and 站点 (`siteType`) SHALL come from the same `lprDevices` entries used by Admin「查看配置」
- **AND** the aggregated `抓拍机` column tooltip SHALL include those labels when present
- **WHEN** no config snapshot is available for the IPC
- **THEN** the UI MAY omit 场地/站点 and SHALL still render online/offline from health data without error
- **AND** 场地/站点 SHALL NOT be required to come from DeviceHealth `AdditionalData`

### Requirement: Authenticated Admin BFF endpoints for session, project status summary, logs, and OTA

`UrbanManagement.Admin` SHALL expose authenticated BFF endpoints under `/api/session`, `/api/admin/projects/status-summary`, `/api/admin/client-logs/**`, and `/api/admin/client-ota/**` protected by `UrbanAdmin.Session`. The project status endpoint SHALL return product-scoped project rows with IPC and LPR summaries, the filtered total, and product-wide counts.

#### Scenario: Load either project management page

- **WHEN** an operator opens the Urban or Recycle project management page
- **THEN** the page SHALL issue one list request for that product and the current page capacity
- **AND** the response SHALL include project metadata, IPC and LPR counts and per-IPC details, and full-catalog toolbar counts
- **AND** projects without a device summary and completed projects remain available under their respective filters.

#### Scenario: A project is present under more than one product

- **WHEN** the same source project has Urban and Recycle records
- **THEN** each list SHALL report the status for its own product and maintain the Admin catalog replacement rule for Urban V2
- **AND** device summaries SHALL match the source project ID first and the stored project ID second
- **AND** the device aggregation SHALL exclude non-LPR devices from the LPR summary.

#### Scenario: Search or page through a large project catalog

- **WHEN** the operator selects a status or searches by project name, access code, or contractor
- **THEN** the response SHALL apply the filters before paging and expose the filtered total
- **AND** matching projects beyond the first 1000 SHALL remain selectable and viewable
- **AND** toolbar counts SHALL continue to use the full product scope.

### Requirement: Inline two-photo preview column and authenticated attachment image endpoint
The weighing record, weighing approval, checkpoint passage, and finished-product passage pages SHALL remove the legacy `查看照片` action button and standalone photo dialogs, and instead render up to 2 lazy-loaded photo thumbnails side by side in a single `现场照片` column (`InlinePhotoPair`) with click-to-zoom lightbox preview and missing-image placeholders. `UrbanManagement.Admin` SHALL serve attachment images via an authenticated `GET /api/admin/attachments/{id:guid}` endpoint with private caching.

#### Scenario: Operator verifies weighing and passage records inline without opening dialogs
- **WHEN** the operator loads the weighing record, weighing approval, checkpoint passage, or finished-product passage list
- **THEN** each row SHALL render up to 2 lazy-loaded thumbnails from `previewPhotos` URLs in the `现场照片` column
- **AND** clicking a thumbnail SHALL open the lightbox preview allowing switching between the row's images
- **AND** the row actions column SHALL NOT render a `查看照片` button

#### Scenario: Missing or unreadable photo renders graceful placeholder
- **WHEN** a record has fewer than 2 photos or an image returns HTTP `404`
- **THEN** the missing slot SHALL render a muted dashed `无图` placeholder without broken image icons

### Requirement: Weighing record, weighing approval, and passage list views in Vue 3

The Vue 3 Admin workspace SHALL provide `/urban/weighing`, `/urban/weighing-approval`, `/urban/checkpoint-passage`, and `/urban/finished-product-passage` using `OpsDataTable`, `ProjectRemoteSelect`, `DateRangeShortcuts`, `sessionStorage` filter/pagination persistence, and reactive search, while preserving weighing approval editing, photo replacement upload, edit history timeline, and sync reset actions.

#### Scenario: Operator filters by long project name and date shortcuts

- **WHEN** the operator selects a long project name via `ProjectRemoteSelect` or clicks a quick date shortcut (`今日`, `近3天`, `近7天`)
- **THEN** the list SHALL reload immediately with the chosen filters and persist the filter state in `sessionStorage` without appending query parameters to the URL

#### Scenario: Operator approves an anomalous weighing record

- **WHEN** the operator opens the approval dialog on `/urban/weighing-approval`, edits plate/weight or selects a replacement LPR image, and submits
- **THEN** the backend approval endpoint SHALL be invoked and the table SHALL refresh to reflect the updated status

### Requirement: Client logs and client OTA update pages in Vue 3

The Vue 3 Admin workspace SHALL provide `/urban/client-logs`, `/recycle/client-logs`, `/urban/client-updates`, and `/recycle/client-updates` using `OpsDataTable` and authenticated `/api/admin/client-logs/**` and `/api/admin/client-ota/**` BFF endpoints. Navigating from the project list to client logs or client updates SHALL pass the target `clientId` via one-shot router `history.state` handoff (persisted to `sessionStorage` without exposing query parameters in the URL). Client logs SHALL preserve pull result alerts across refreshes and support remote log querying, pulling by date or selection, cached directory browsing, single/batch ZIP download, and deletion. Client updates SHALL display the server OTA catalog and online 2.0 IPCs with confirmation before triggering updates.

#### Scenario: Operator jumps from project list to client logs with preselected IPC

- **WHEN** the operator clicks the log navigation action for an IPC in the project list
- **THEN** the client logs view SHALL preselect the matching online IPC from the router `history.state` handoff and save it to `sessionStorage` without adding `?clientId=` to the URL
- **AND** pull status/error alerts SHALL remain visible until dismissed by the operator

#### Scenario: Operator triggers a selective OTA update

- **WHEN** the operator clicks `推送更新` for an online IPC on client updates and confirms in the dialog
- **THEN** `POST /api/admin/client-ota/trigger-update` SHALL be called and the result status SHALL be displayed

### Requirement: Root SPA cutover and Blazor Server removal
`UrbanManagement.Admin` SHALL serve the Vue 3 SPA directly at `/` via `MapFallbackToFile("index.html").RequireAuthorization()` while keeping `Login.cshtml` SSO authentication, and SHALL remove Blazor Server hosting, legacy `.razor` UI files, legacy Layui CSS/JS assets, and the Gateway `/_blazor` route.

#### Scenario: Authenticated root path serves Vue 3 SPA without Blazor
- **WHEN** `UrbanManagement.Admin` and `UrbanManagement.Gateway` build and start
- **THEN** `/` and all Admin routes SHALL fall back to `wwwroot/index.html` after cookie authentication
- **AND** no `/_blazor` route or Blazor Server hub SHALL remain registered

### Requirement: Project management separates completed projects

Project management SHALL provide a dedicated 「已竣工」 filter with an independent count and a read-only project list. The list SHALL support existing project search and pagination.

#### Scenario: Completed project reports device data

- **WHEN** a project's synchronized completion flag is true
- **THEN** the project SHALL appear only in 「已竣工」 and SHALL be omitted from 「全部」, online, offline, uninstalled and abnormal counts and lists
- **AND** the completed view SHALL display project information without device detail, weighing, log or sync controls

#### Scenario: BasePlatform corrects project status

- **WHEN** a subsequent catalog pull updates the completion flag to false
- **THEN** the project SHALL leave 「已竣工」 and return to the applicable device-status grouping

### Requirement: Project and IPC Network Quality Signal Display Without Alerting

`GET /api/admin/projects/status-summary` SHALL include per-IPC `networkStatus` and optional `networkDiagnostics` on `ProjectIpcSummaryDto`, as well as a project-level aggregated `networkStatus` on `ProjectStatusSummaryDto`. The Vue project management page (`ProjectListView.vue`) SHALL render standalone network status columns displaying a 3-level signal bar indicator in both the main project table (between `工控机` and `抓拍机`) and the expandable `项目下工控机明细` sub-table, with hover tooltips showing diagnostic details, and SHALL NOT trigger row warning highlights or abnormal-only filtering based on network quality.

#### Scenario: Project-level network status aggregates worst online V2 IPC and stays honest for legacy clients
- **WHEN** `ProjectIpcStatusAggregator.Aggregate` summarizes a project's IPCs
- **THEN** `V1` and `Legacy` IPCs SHALL output `networkStatus = "Unsupported"` and `networkDiagnostics = null`
- **AND** offline `V2` IPCs SHALL output `networkStatus = "Offline"`
- **AND** for a project with multiple online `V2` IPCs reporting network quality, `ProjectStatusSummaryDto.NetworkStatus` SHALL select the worst online tier (`Poor` > `Degraded` > `Good`)
- **AND** for a project whose IPCs are all `V1`, `Legacy`, or unregistered, `ProjectStatusSummaryDto.NetworkStatus` SHALL output `"Unsupported"`

#### Scenario: Main project table and IPC detail sub-table render 3-level signal bars with hover details
- **WHEN** the operator views the project management list in `ProjectListView.vue`
- **THEN** the main table SHALL display a compact resizable `网络` column between `工控机` and `抓拍机` showing a 3-bar signal icon (`Good` 3/3, `Degraded` 2/3, `Poor` 1/3, or muted neutral state for `Unknown`/`Offline`/`Unsupported`)
- **AND** hovering the main-table cell SHALL display per-IPC signal tiers, latency, 15-minute reconnect count, and Chinese summary
- **AND** expanding `项目下工控机明细` SHALL display a `网络状态` column with the 3-bar signal icon, tier label (`良好`, `一般`, `较差`, `检测中`, `离线`, or `-`), and hover tooltip showing latency, reconnect count, summary, and local sample time

#### Scenario: Poor or degraded network quality never triggers alerting or abnormal filter
- **WHEN** an online project has `ipcStatus = "Online"`, `lprStatus = "Online"` (or `"Unreported"`), and `networkStatus = "Poor"` or `"Degraded"`
- **THEN** the project row SHALL NOT receive `row-warn` or `row-err` row highlight classes due to network status
- **AND** enabling the `仅看异常` filter SHALL NOT include that project solely because of its network status

### Requirement: Admin list initialization avoids duplicate adaptive pagination requests

Urban projects, Recycle projects, weighing records, weighing approval, checkpoint passages, and finished-product passages SHALL use the first measurable table capacity for the initial adaptive list request. Loading rows into a table with unchanged viewport capacity SHALL NOT trigger an additional list request.

#### Scenario: Open an adaptive list with an existing valid page and cached filters

- **WHEN** an operator opens an adaptive server-paginated list at a valid cached page with filters restored from `sessionStorage` or `history.state`
- **THEN** the view SHALL send one initial list request with the measured capacity, restored filters, and corresponding offset
- **AND** loading the initial result SHALL preserve the requested page.

#### Scenario: Resize a visible adaptive list

- **WHEN** a viewport resize changes the adaptive capacity after initial layout
- **THEN** the view SHALL issue one request for the new capacity, keep the applied filters, and update the cached page in `sessionStorage`
- **AND** the new page SHALL contain the prior page's first record if it remains in the result set.

#### Scenario: Open a list with a fixed page size

- **WHEN** an operator opens a server-paginated list with a fixed size of 20, 50, or 100
- **THEN** the view SHALL load the requested page directly and viewport measurement SHALL NOT trigger a further list request.

### Requirement: Admin record lists load project filter options on demand

The weighing records, weighing approval, checkpoint passage, and finished-product passage lists SHALL load the record list independently of project options. The project filter SHALL request a bounded set of options from the authenticated Urban project catalog only when used.

#### Scenario: Open a record list with a restored or handed-off project filter

- **WHEN** the operator opens a record list with a project name restored from `sessionStorage` or passed via `history.state`
- **THEN** the list SHALL apply that project filter and display its value without fetching project options before the dropdown opens.

#### Scenario: Search the project filter

- **WHEN** the operator opens the dropdown or enters search text
- **THEN** the control SHALL display a bounded result ordered consistently and support matching by project name, access code, and contractor
- **AND** only the current search response may update the visible options
- **AND** repeated recent searches within the same Admin session SHALL reuse the available result or pending request.

#### Scenario: Keep project options distinct from project management

- **WHEN** the Admin project-options endpoint serves a request
- **THEN** it SHALL return only fields used by the project dropdown, honor the Urban catalog scope and current project replacement rule, and avoid loading live device status.

### Requirement: Admin business lists adapt page size to available height

The Admin project lists for Urban and Recycle, weighing records, weighing approval, checkpoint passages, and finished-product passages SHALL default to adaptive pagination. The pagination control SHALL display the current adaptive page size and offer fixed options of 20, 50, and 100 rows per page.

#### Scenario: Available height changes in adaptive mode

- **WHEN** the available table viewport height changes while adaptive pagination is active
- **THEN** the page size SHALL be recalculated based on the available height and ordinary data row height
- **AND** when the page size changes after initial layout, the new page SHALL contain the former page's first record if it remains in the result set
- **AND** the list SHALL retain the applied filters and keep the pager available

#### Scenario: Operator uses a fixed page size

- **WHEN** the operator selects 20, 50, or 100 rows per page
- **THEN** the list SHALL return to page one and retain that size across height changes and reloads
- **AND** selecting adaptive pagination again SHALL return to page one and resume height-based sizing

#### Scenario: Empty result or expanded project details

- **WHEN** the result is empty or the operator expands project details
- **THEN** the adaptive page size SHALL stay positive and SHALL exclude expanded details from ordinary row-height measurement
- **AND** the table SHALL continue to support internal scrolling for content that exceeds the viewport

#### Scenario: Project row shows a last online timestamp

- **WHEN** an Urban or Recycle project row has a last online timestamp
- **THEN** the project list SHALL show the full date and time through seconds on one line, including when a narrower column width was saved previously
- **AND** long project names SHALL remain available on hover

### Requirement: Session-scoped page filter caching and reactive search across Admin list views

All Admin list views (`ProjectListView`, `WeighingRecordView`, `WeighingApprovalView`, `PassageListView`, `RecycleWeighingView`, `ClientLogsView`, `ClientUpdatesView`) SHALL persist their active filter and pagination state in `sessionStorage` under namespaced per-view keys (`um-admin:filter:v1:<pageKey>`) instead of writing filter parameters to the URL query string. Discrete filter controls (dropdowns, date pickers/shortcuts, status segments, toggles, and clear actions) SHALL trigger search/filtering immediately; text search inputs SHALL trigger debounced reactive search (250–300ms, immediate on Enter or clear) with stale-response protection on server-paginated views.

#### Scenario: Filter and pagination survive reload and sidebar switches with a clean URL

- **WHEN** an operator filters records or changes page on an Admin list view and reloads the page or switches to another sidebar menu and returns
- **THEN** the URL SHALL remain clean without filter query parameters
- **AND** the view SHALL restore the operator's filters, page number, and page-size mode from `sessionStorage`
- **AND** clicking `重置` SHALL clear that view's `sessionStorage` entry and restore default filters

#### Scenario: Text search reacts automatically without requiring manual submit

- **WHEN** an operator types a plate number or keyword into an Admin list view search input
- **THEN** the view SHALL automatically filter or request updated results after the debounce interval (or immediately upon pressing Enter or clearing the input)
- **AND** only the latest server response SHALL update the table

