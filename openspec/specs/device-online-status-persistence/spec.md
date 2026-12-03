# Device Online Status Persistence Specification

## Purpose

UrbanManagement 将桌面客户端实例在线态与设备详情当前态持久化到数据库，查询以库为准，支持同一 `ProId` 多 `ClientId`。
## Requirements
### Requirement: Client online status entity persistence

UrbanManagement MUST retain the `ClientOnlineStatus` entity and table (unique by `(ProId, ClientId)`, `ProId` as **non-nullable `Guid`**). **Live** connection state for SignalR connect/disconnect SHALL be written to Redis only on the hot path. EF rows SHALL be updated by the periodic Redis→EF snapshot job (see `urban-client-status-ef-snapshot`), not by Hub connect/disconnect. Multiple `ClientId` values per `ProId` MUST remain representable in Redis and in EF.

#### Scenario: Entity remains in DbContext

- **WHEN** the application data model is configured
- **THEN** `UrbanManagementDbContext` SHALL expose `DbSet<ClientOnlineStatus>`
- **AND** the SignalR connect/disconnect hot path SHALL NOT insert or update `ClientOnlineStatus` rows

#### Scenario: Live upsert on client instance online (Redis)

- **WHEN** a MaterialClient SignalR connection maps a valid parsed `ProId` (Guid) and non-empty `ClientId`
- **THEN** the system SHALL record that `(ProId, ClientId)` as connected in **Redis** with the short live TTL
- **AND** SHALL NOT require an EF upsert on that event

#### Scenario: Live upsert on client instance offline (Redis)

- **WHEN** the SignalR connection for a mapped `(ProId, ClientId)` disconnects
- **THEN** the system SHALL mark only that `(ProId, ClientId)` offline in **Redis** (`IsConnected = false`)
- **AND** SHALL apply the configured offline retention TTL (default seven days)
- **AND** SHALL NOT delete the connection entry solely because the client disconnected
- **AND** SHALL NOT require an EF upsert on that event

#### Scenario: Offline retention vs unregistered

- **WHEN** a disconnected Redis connection entry is still within offline retention
- **THEN** management aggregation SHALL treat that instance as registered offline (徽章「离线」)
- **WHEN** neither Redis nor EF has an entry for the project’s instances
- **THEN** the project-level badge SHALL be 未注册

### Requirement: Device online detail current-state persistence

Live device online detail for the project management device modal and `GetClientDevicesAsync` SHALL be stored in **Redis** as current-state (not an append-only audit log). The `ClientDeviceOnlineStatus` table MAY remain in the schema but the `UploadStatus` and disconnect hot paths SHALL NOT upsert that table for live state.

#### Scenario: Device detail entity MAY remain in DbContext

- **WHEN** the application data model is configured
- **THEN** `UrbanManagementDbContext` MAY continue to expose a `DbSet` for the device online detail entity
- **AND** the SignalR `UploadStatus` / disconnect hot path SHALL NOT insert or update those rows for live state

#### Scenario: Upsert on UploadStatus (Redis)

- **WHEN** a valid `UploadStatus` message includes a parseable `ProId` (Guid), `ClientId`, `DeviceType`, and `Status`
- **THEN** the system SHALL upsert the matching device detail entry in **Redis**
- **AND** SHALL NOT remove other device types or other `ClientId` entries under the same `ProId` in Redis
- **AND** SHALL NOT require an EF device-detail upsert for that event

#### Scenario: Mark devices offline on instance disconnect (Redis)

- **WHEN** a mapped `(ProId, ClientId)` SignalR connection disconnects
- **THEN** the system SHALL set those device detail entries in Redis to Offline (or equivalent) for that `(ProId, ClientId)`
- **AND** SHALL NOT change device detail entries belonging to other `ClientId` values under the same `ProId`

#### Scenario: Device details do not survive Redis loss

- **WHEN** Redis live device keys are missing after restart/flush/eviction
- **THEN** `GetClientDevicesAsync` SHALL return empty or offline-equivalent live data from Redis
- **AND** SHALL NOT be required to return historical SQLite device-detail rows as live state

### Requirement: Project-level aggregation for management UI

When the project management UI needs a single status per project, the system MUST aggregate all distinct effective connection instances for that `ProId` from the Redis-preferred merged set (Redis hits plus EF offline fallbacks) without double-counting duplicate cache keys for the same `(ProId, ProductCode, ClientId)` and while suppressing superseded legacy split identities within the same project.

#### Scenario: Aggregate online

- **WHEN** at least one effective Redis connection entry for the `ProId` is connected
- **THEN** the project-level client badge SHALL be 在线 (or 部分离线 when another effective instance in the same project is offline)

#### Scenario: Duplicate Redis keys for the same ClientId are collapsed

- **WHEN** Redis registry contains both a legacy key `{ProId}:{ClientId}` and a canonical key `{ProId}:{ProductCode}:{ClientId}` for the same `(ProId, ProductCode, ClientId)`
- **THEN** `GetRedisClientConnectionsAsync` and `ProjectIpcStatusAggregator.Aggregate` SHALL emit at most one instance for that `(ProId, ProductCode, ClientId)`
- **AND** SHALL prefer the canonical key over the legacy format key
- **AND** the project IPC total and online counts SHALL NOT double-count that instance

#### Scenario: Legacy 64-hex machine-code hash is suppressed when a real ClientId exists

- **WHEN** a project has at least one non-hash `ClientId` (such as a SignalR hostname, V2 `{HostName}-{8hex}`, or `legacy:*`) alongside a legacy 64-character hexadecimal `ClientId`
- **THEN** project status aggregation SHALL suppress the legacy 64-hex `ClientId` entry so the same physical machine is not counted twice
- **AND** when a project has ONLY a 64-hex entry and no other `ClientId`, that entry SHALL remain visible

#### Scenario: Superseded offline bare hostname is suppressed after V2 upgrade

- **WHEN** a project has an instance with V2 `ClientId` matching `{HostName}-{8hex}` and an offline (`IsConnected = false`) instance with `ClientId` equal to `{HostName}` (case-insensitive)
- **THEN** project status aggregation SHALL suppress the offline bare-hostname entry
- **AND** if the bare-hostname entry is still online (`IsConnected = true`), it SHALL remain visible

#### Scenario: Superseded offline legacy presence is suppressed when modern client exists

- **WHEN** a project has at least one non-legacy, non-hash client entry and an offline (`IsConnected = false`) `legacy:*` entry
- **THEN** project status aggregation SHALL suppress the offline `legacy:*` entry
- **AND** if the `legacy:*` entry is still online (`IsConnected = true`), it SHALL remain visible

#### Scenario: Distinct multi-IPC instances remain preserved

- **WHEN** a project has multiple genuinely distinct client instances (e.g., `ipc-north` and `ipc-south`, or `PC1-a1b2c3d4` and `PC2-e5f60708`)
- **THEN** project status aggregation SHALL preserve all of them in `Ipcs`, `IpcTotalCount`, and `IpcOnlineCount`

#### Scenario: Aggregate offline

- **WHEN** the effective merged instance set for the `ProId` is non-empty and every instance is disconnected (including EF fallbacks)
- **THEN** the project-level client badge SHALL be 离线

#### Scenario: Aggregate unregistered

- **WHEN** the merged instance set for the `ProId` is empty
- **THEN** the project-level client badge SHALL be 未注册

### Requirement: LastSeenAt refresh without dedicated heartbeat

The system SHALL refresh last-seen (and Redis key TTL) on qualifying `UploadStatus` messages that carry `ProId` and `ClientId` when a live Redis connection entry exists, without introducing a separate heartbeat Hub method. The refresh MUST support an optional minimum interval throttle. This refresh SHALL NOT require updating SQLite `ClientOnlineStatus.LastSeenAt` on the hot path.

#### Scenario: Status upload refreshes last-seen in Redis

- **WHEN** an `UploadStatus` message includes known `ProId` and `ClientId` and a live Redis connection entry exists
- **THEN** the system SHALL update that entry's last-seen subject to an optional throttle
- **AND** SHALL refresh the Redis TTL for that live entry
- **AND** SHALL NOT require a new MaterialClient heartbeat protocol

#### Scenario: Missing ClientId does not fall back to ProId-only upsert

- **WHEN** an `UploadStatus` that would register online or device detail lacks a usable `ClientId`
- **THEN** the system SHALL NOT upsert a ProId-only live connection or device entry that would violate multi-instance uniqueness
- **AND** SHALL log a warning or error for diagnostics

### Requirement: Weighing receive touches live online presence

After a successful `ReceiveAsync` (including Legacy ingest that delegates to `ReceiveAsync`), UrbanManagement MUST Touch live online presence ONLY when `SubmitMachineCode` is a Legacy HTTP presence identifier (`legacy:` prefix, case-insensitive), using the Legacy live TTL (default 30 minutes). Non-legacy modern clients MUST NOT create a second HTTP presence entry keyed by raw `SubmitMachineCode` hash; their online presence is tracked via SignalR `UploadStatus` / `ClientHeartbeat` using their unified `ClientId`.

#### Scenario: Legacy Post marks project instance online

- **WHEN** a Legacy `/Api/Post` request is accepted and `ReceiveAsync` succeeds for a registered AccessCode
- **THEN** the system SHALL Touch live online for `ProId` = the resolved project id
- **AND** `ClientId` SHALL be exactly `legacy:{AccessCode}` where `{AccessCode}` is the normalized project access code used for lookup
- **AND** the live Redis entry SHALL use the Legacy live TTL (default 30 minutes)
- **AND** subsequent client-list / project badge aggregation SHALL treat that instance as connected while that Legacy live TTL remains valid

#### Scenario: Modern receive with raw SubmitMachineCode hash skips HTTP presence touch

- **WHEN** `ReceiveAsync` succeeds and `SubmitMachineCode` does not start with `legacy:` (e.g., a 64-character machine code hash)
- **THEN** `ReceiveAsync` SHALL NOT call `TouchOnlineAsync` to create or renew a separate hash-keyed presence entry
- **AND** SignalR-based presence for that project SHALL remain unaffected

#### Scenario: Modern receive without SubmitMachineCode skips presence touch

- **WHEN** `ReceiveAsync` succeeds and `SubmitMachineCode` is null or whitespace
- **THEN** the system SHALL NOT invent a ProId-only live connection row
- **AND** SHALL leave SignalR-based presence unchanged by this receive

### Requirement: Redis is authoritative for live connection and device-detail queries

Client connection queries used for management badges MUST prefer live state from Redis, deduplicate by `(ProId, ProductCode, ClientId)`, and prune expired or superseded legacy-format keys from `__connection_registry__`. When Redis has no entry for an instance that exists in `ClientOnlineStatus`, the query SHALL fall back to EF and present that instance as **offline** for badge aggregation (MUST NOT promote a Redis-miss EF row to 在线). Device online detail queries MAY fall back to EF device-detail rows when Redis misses if those rows were populated by the snapshot job; otherwise empty Redis remains empty.

#### Scenario: Connection query deduplicates and prunes dead or superseded registry keys

- **WHEN** `GetRedisClientConnectionsAsync` reads `__connection_registry__` and encounters expired keys (Redis miss) or legacy-format keys superseded by a canonical `{ProId}:{ProductCode}:{ClientId}` key
- **THEN** it SHALL return only the winning deduplicated `ClientConnectionDto` per `(ProId, ProductCode, ClientId)`
- **AND** SHALL prune the expired and superseded legacy-format keys from `__connection_registry__`

#### Scenario: Connection query Redis miss with EF history

- **WHEN** Redis has no connection entry for a `(ProId, ClientId)` that exists in `ClientOnlineStatus`
- **THEN** the query SHALL include that instance as disconnected/offline for aggregation
- **AND** SHALL preserve last-seen / disconnect timestamps from EF when available
- **AND** SHALL NOT treat Redis-miss EF `IsConnected = true` as 在线

#### Scenario: Connection query when Redis and EF both miss

- **WHEN** neither Redis nor EF has connection rows for a `ProId`
- **THEN** the project-level client badge SHALL be 未注册

#### Scenario: Device detail query when Redis misses

- **WHEN** Redis device-detail entries for a `ProId` are missing
- **THEN** `GetClientDevicesAsync` MAY return snapshot-backed EF device-detail rows when available
- **AND** SHALL NOT invent device rows that were never snapshotted or uploaded

### Requirement: Legacy-prefixed live connection TTL is 30 minutes

When UrbanManagement writes or renews a **live** Redis client-connection entry whose `ClientId` starts with `legacy:` (ordinal case-insensitive), the AbsoluteExpiration (live TTL) MUST be **30 minutes** (configurable via `LegacyLiveTtlMinutes`, default 30). This TTL MUST apply on Touch / connected upsert for those ids. ClientIds that do **not** use the `legacy:` prefix MUST continue to use the existing SignalR-derived live TTL (`max(60, ClientTimeoutIntervalSeconds) × 2`). Offline retention TTL is unchanged.

#### Scenario: Legacy Touch uses 30-minute live TTL

- **WHEN** the system Touches or upserts a live connection for `ClientId` = `legacy:{AccessCode}`
- **THEN** the Redis live entry AbsoluteExpiration SHALL be 30 minutes (or the configured `LegacyLiveTtlMinutes` when explicitly set)
- **AND** `IsConnected` SHALL be true for that entry until expiry or an explicit offline upsert

#### Scenario: Non-legacy ClientId keeps SignalR live TTL

- **WHEN** the system Touches or upserts a live connection for a `ClientId` that does not start with `legacy:`
- **THEN** AbsoluteExpiration SHALL follow the existing SignalR live TTL formula
- **AND** SHALL NOT use the Legacy 30-minute TTL

### Requirement: Remove obsolete offline client records

UrbanManagement SHALL provide an administrative operation to remove an obsolete **offline** `(ProId, ClientId)` record from both Redis and EF persistence so operators can clear decommissioned or historical test IPC entries without affecting active clients.

#### Scenario: Removing an offline client clears Redis and EF records

- **WHEN** an administrator invokes `DELETE /api/admin/projects/{proId}/clients/{clientId}` (or `IDeviceStatusService.RemoveOfflineClientAsync`) for a client that is currently offline
- **THEN** the service SHALL remove matching canonical and legacy Redis connection keys, registry references, cached device-status entries for that `ClientId`, and config snapshot cache
- **AND** SHALL delete matching `ClientOnlineStatus` and `ClientDeviceOnlineStatus` rows in EF
- **AND** SHALL return `200 OK` with `Removed = true`

#### Scenario: Removing an online client is rejected

- **WHEN** an administrator invokes `DELETE /api/admin/projects/{proId}/clients/{clientId}` for a client whose Redis live connection is currently active (`IsConnected = true`)
- **THEN** the service SHALL NOT delete Redis or EF records for that client
- **AND** the Admin BFF endpoint SHALL return `409 Conflict` with `RejectedBecauseOnline = true`

### Requirement: Device detail exposes client generation classification

Project device/IPC detail payloads (`ProjectIpcSummaryDto`) and the Admin project IPC detail table MUST classify each client instance into one of three categories: `Legacy`（老客户端）, `V1`（V1客户端）, or `V2`（V2客户端）.

#### Scenario: Legacy HTTP client classified as Legacy

- **WHEN** a client instance has `ClientId` starting with `legacy:` (case-insensitive)
- **THEN** `ProjectIpcSummaryDto.ClientType` SHALL be `"Legacy"`
- **AND** the Admin device detail table SHALL display `老客户端`

#### Scenario: V2 heartbeat or V2-identity client classified as V2

- **WHEN** a non-legacy client instance has `HasHeartbeat = true`, OR `ProductCode = 5002`, OR `ClientId` matching the V2 `{HostName}-{8hex}` format
- **THEN** `ProjectIpcSummaryDto.ClientType` SHALL be `"V2"`
- **AND** the Admin device detail table SHALL display `V2客户端`

#### Scenario: V1 SignalR client classified as V1

- **WHEN** a client instance is neither `legacy:` nor `V2` (e.g., 1.0 SignalR `UploadStatus` client with `HasHeartbeat = false` and bare machine name `ClientId`)
- **THEN** `ProjectIpcSummaryDto.ClientType` SHALL be `"V1"`
- **AND** the Admin device detail table SHALL display `V1客户端`

