# client-session-heartbeat Specification

## Purpose
TBD - created by archiving change unify-client-session-and-heartbeat. Update Purpose after archive.
## Requirements
### Requirement: Unified Client Identity Resolution

`MaterialClient.Common` SHALL provide a static `ClientIdentityResolver` used consistently across device status reporting, log pull, OTA control, and heartbeat workers so empty `Client:Id` values never suppress registration and cloned machine names can be disambiguated.

#### Scenario: Empty or whitespace Client:Id falls back cleanly

- **WHEN** `Client:Id` is null, empty, or whitespace and a `machineCode` is provided
- **THEN** `ClientIdentityResolver.Resolve` SHALL return a non-empty deterministic identifier incorporating the machine name and short machine code suffix

#### Scenario: Explicit Client:Id takes precedence

- **WHEN** `Client:Id` is explicitly configured as `"scale-west-01"`
- **THEN** `ClientIdentityResolver.Resolve` SHALL return `"scale-west-01"`

### Requirement: Periodic 30-Second Client Heartbeat and Unified Session Registration

`MaterialClient.Urban` SHALL send `RegisterSession` upon SignalR connection/reconnection and send a lightweight `ClientHeartbeat` every 30 seconds containing `ClientId`, `ProductCode`, `ProId`, `ProName`, `AppVersion`, `OtaState`, and current device status snapshots, while `DeviceStatusHub` SHALL preserve 1.0 `UploadStatus` and `RegisterLogCapability` compatibility and isolate client online connection state by `(ProId, ProductCode, ClientId)` with missing or non-positive `ProductCode` defaulting to `5001`. Redis connection entries SHALL be retained for `OfflineRetentionDays` rather than evicted on liveness expiry, and liveness SHALL be evaluated dynamically against the client's protocol-specific live window (`HeartbeatLiveTtlSeconds` for 2.0 heartbeat clients, `ClientTimeoutIntervalSeconds * 2` for 1.0 SignalR clients, and `LegacyLiveTtlMinutes` for `legacy:` HTTP presence) so expired clients transition to `Offline` rather than `Unregistered`.

#### Scenario: Heartbeat renews Redis online state and device cache without EF writes

- **WHEN** `DeviceStatusHub.ClientHeartbeat` receives a valid `ClientHeartbeatDto`
- **THEN** `DeviceStatusService.HandleHeartbeatAsync` SHALL renew the client's Redis online status under `(normalizedProId, productCode, clientId)` and update cached device snapshots under the normalized lowercase `ProId` key without writing to EF Core

#### Scenario: Expired 2.0 heartbeat transitions to Offline instead of Unregistered

- **GIVEN** a 2.0 heartbeat client connected and stopped sending heartbeats without triggering `OnDisconnectedAsync`
- **WHEN** more than `HeartbeatLiveTtlSeconds` (default 120s) has elapsed since `LastSeenAt`
- **THEN** the Redis connection entry SHALL remain retained for `OfflineRetentionDays`
- **AND** `DeviceStatusService` SHALL project the client as `IsConnected = false` (`Offline`) rather than omitting it as `Unregistered`

#### Scenario: Legacy 1.0 UploadStatus continues to work with normalized ProId key and default ProductCode 5001

- **WHEN** a 1.0 client invokes `DeviceStatusHub.UploadStatus` with an uppercase or non-canonical GUID `ProId` and without `ProductCode`
- **THEN** `DeviceStatusService` SHALL normalize `ProId` to canonical lowercase GUID format and default `ProductCode` to `5001` before writing connection and device Redis caches so Admin device modals and `5001` project lists find the client without leaking into `5020`

#### Scenario: Multi-product project isolates online status by ProductCode

- **GIVEN** a project `ProId` has both `5001` (Urban) and `5020` (Recycle) entries and only a `5001` client is connected
- **WHEN** Admin queries `/api/admin/projects/status-summary?productCode=5001` and `/api/admin/projects/status-summary?productCode=5020`
- **THEN** the `5001` summary SHALL report the client online for that `ProId`
- **AND** the `5020` summary SHALL NOT include the `5001` client

### Requirement: Reconnect Race Protection and Accurate Client-Side Throttling

`DeviceStatusHub.OnDisconnectedAsync` SHALL NOT mark a client offline when a newer SignalR connection has already replaced it for the same `(ProId, ProductCode, ClientId)`, and `DeviceStatusSignalRClient` / `DeviceStatusEventHandler` SHALL send status updates reliably after reconnect while skipping duplicate unchanged statuses within the throttle window.

#### Scenario: Stale disconnect does not mark reconnected client offline

- **GIVEN** client `("pro-1", 5001, "scale-01")` reconnected on `"conn-new"` while `"conn-old"` is still closing
- **WHEN** `OnDisconnectedAsync` fires for `"conn-old"`
- **THEN** the hub SHALL NOT call `UpsertClientDisconnectedAsync` and the client SHALL remain online

#### Scenario: Duplicate unchanged device status within throttle window is skipped

- **WHEN** `DeviceStatusEventHandler` receives two identical `(DeviceType = "Scale", Status = "Online")` events within 1 second
- **THEN** only the first event SHALL be forwarded to `IDeviceStatusSignalRClient.UploadStatusAsync`

### Requirement: Stateless Hub Ping Endpoint and Heartbeat Network Diagnostics Transport

`DeviceStatusHub` SHALL expose a stateless `Ping(long clientTimestampMs)` method that immediately returns the current server UTC epoch milliseconds without performing Redis or database I/O, and the 2.0 heartbeat contract (`ClientHeartbeatPayload` / `ClientHeartbeatDto`) SHALL support an optional `NetworkDiagnostics` object cached in Redis `ClientConnectionCacheItem` without writing to EF Core or breaking 1.0 / `legacy:` clients.

#### Scenario: Hub Ping responds without I/O
- **WHEN** a 2.0 client invokes `DeviceStatusHub.Ping(clientTimestampMs)`
- **THEN** the hub SHALL immediately return the server's current UTC Unix timestamp in milliseconds without reading or writing Redis or SQL Server

#### Scenario: Heartbeat persists optional network diagnostics in Redis cache only
- **WHEN** `DeviceStatusHub.ClientHeartbeat` receives a `ClientHeartbeatDto` containing `NetworkDiagnostics`
- **THEN** `DeviceStatusService.HandleHeartbeatAsync` SHALL update the client's Redis `ClientConnectionCacheItem` with the latest diagnostics via type-owned mutation methods without writing to EF Core
- **AND** when `NetworkDiagnostics` is omitted (such as from older 2.0 or 1.0 clients), deserialization and online renewal SHALL succeed without error

#### Scenario: Disconnected or expired client does not retain an active online network status
- **WHEN** a client disconnects or exceeds its protocol-specific live window (`IsLiveConnectionActive == false`)
- **THEN** `DeviceStatusService` SHALL project `IsConnected = false`
- **AND** downstream IPC aggregation SHALL report `networkStatus = "Offline"` rather than `"Good"` or `"Degraded"`

