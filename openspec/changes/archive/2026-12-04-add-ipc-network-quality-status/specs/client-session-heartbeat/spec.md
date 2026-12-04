## ADDED Requirements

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
