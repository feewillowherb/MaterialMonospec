# Delta Specification: Device Online Status Persistence

## MODIFIED Requirements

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

## ADDED Requirements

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
