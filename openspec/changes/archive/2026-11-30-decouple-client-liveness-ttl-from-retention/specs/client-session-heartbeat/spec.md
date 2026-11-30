## MODIFIED Requirements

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
