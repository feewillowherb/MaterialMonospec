## ADDED Requirements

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

## MODIFIED Requirements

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
