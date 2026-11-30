# admin-client-config-readonly Specification

## Purpose
TBD - created by archiving change update-client-autostart-watchdog-and-admin-config-view. Update Purpose after archive.
## Requirements
### Requirement: Client Sanitized Configuration Snapshot Reporting

Clients connected to `UrbanManagement` via SignalR heartbeat SHALL build a sanitized full configuration snapshot from `SettingsEntity` and current Windows Scheduled Task auto-start status via a type-owned projection (`ClientConfigSnapshotPayload.FromSettings(...)`), and report it over the existing `ClientHeartbeat` channel without creating a dedicated polling background worker.

#### Scenario: Sanitized snapshot excludes passwords and secrets
- **WHEN** `ClientConfigSnapshotPayload.FromSettings(...)` projects a `SettingsEntity` containing camera or LPR passwords
- **THEN** the resulting payload SHALL include device endpoints, ports, channels, modes, scale/serial settings, weighing settings, sound/scanner settings, and auto-start status
- **AND** SHALL NOT include raw password or secret strings (exposing only `HasPassword` boolean indicators)

#### Scenario: Snapshot reported on first heartbeat and configuration changes
- **WHEN** the client sends its first `ClientHeartbeat` after startup or after saving settings in `SettingsService`
- **THEN** the heartbeat payload SHALL carry the updated `ConfigSnapshot` and `ConfigHash` from the in-memory cache without querying SQLite on every 30-second tick

### Requirement: Admin Read-Only Client Configuration Inspection

`UrbanManagement` SHALL cache each client's latest sanitized configuration snapshot in Redis keyed by `(ProductCode, ClientId)` and expose a read-only Admin API and Vue UI drawer to inspect the full configuration without providing remote modification.

#### Scenario: Admin queries client configuration snapshot
- **WHEN** an authenticated administrator requests `GET /api/admin/clients/{productCode}/{clientId}/config`
- **THEN** the backend SHALL return the cached sanitized configuration snapshot, `ConfigHash`, auto-start/watchdog active state, and capture timestamp (or an explicit empty/not-reported state for legacy clients that do not report snapshots)

#### Scenario: Admin UI displays read-only client configuration drawer
- **WHEN** an administrator clicks "查看配置" for a client row in the Admin Vue console
- **THEN** the UI SHALL open a read-only drawer showing grouped sections (开机自启与保活、系统与称重、地磅串口、摄像头、车牌识别、语音与扫描外设、只读 JSON)
- **AND** SHALL NOT render any edit, save, or push-config actions

