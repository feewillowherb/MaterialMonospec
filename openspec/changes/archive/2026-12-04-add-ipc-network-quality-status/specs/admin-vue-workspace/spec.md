## ADDED Requirements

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
