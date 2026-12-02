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

### Requirement: 只读配置视图关联展示外设运行态最后错误

`UrbanManagement` SHALL 在返回客户端只读配置快照时，从现有 Redis 设备状态缓存中拼接该客户端的外设运行态状态与最后错误，供管理端只读配置弹窗关联展示，且不得修改配置快照内容或 `ConfigHash`。

#### Scenario: 管理端只读配置接口返回运行态外设错误明细
- **WHEN** 管理员请求 `GET /api/admin/clients/{productCode}/{clientId}/config`
- **THEN** 响应 SHALL 在保留原有配置快照不变的前提下，附带该客户端从 Redis 设备状态缓存解析出的 `deviceStatuses`（包含 `deviceType`、`name`、`endpoint`、`isOnline`、`lastError`、`lastErrorCode`、`lastErrorAt`）
- **AND** 当无运行态错误记录时 SHALL 返回空列表或空字段，不影响配置快照展示

#### Scenario: 管理端只读配置弹窗展示摄像头与车牌识别最后错误
- **WHEN** 管理员打开客户端只读配置弹窗查看摄像头或车牌识别列表
- **THEN** 表格 SHALL 展示各设备对应的「最后错误」（含可选错误码、错误消息与发生时间），无错误时显示 `-`
- **AND** 弹窗仍保持只读，不提供配置编辑或下发操作

