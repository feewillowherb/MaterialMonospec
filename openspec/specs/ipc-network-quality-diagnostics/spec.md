# ipc-network-quality-diagnostics Specification

## Purpose
TBD - created by archiving change add-ipc-network-quality-status. Update Purpose after archive.
## Requirements
### Requirement: Dedicated-Line Network Quality Sampling Against Configured Server Endpoint

`MaterialClient.Common` SHALL provide a bounded in-memory network quality tracker and passive HTTP observer that diagnose communication quality exclusively against the configured UrbanManagement server endpoint (derived from `SignalRClientOptions.ServerUrl` and the UrbanManagement HTTP clients), without probing external public internet hosts, without hardcoding IP addresses, without using ICMP as a routine primary signal, and without writing to SQLite or altering `ConfigHash`.

#### Scenario: Routine SignalR Ping samples round-trip latency and timeout rate
- **WHEN** `ClientHeartbeatBackgroundWorker` executes a periodic heartbeat cycle while SignalR is connected
- **THEN** the client SHALL invoke `IDeviceStatusSignalRClient.PingAsync` with a bounded timeout (default 5 seconds) using a monotonic clock to measure round-trip latency
- **AND** the client SHALL record the latency or timeout outcome in a bounded in-memory ring buffer without touching SQLite

#### Scenario: Graceful degradation when server does not yet expose Ping
- **WHEN** the client invokes `PingAsync` against an older server that throws a SignalR method-missing `HubException`
- **THEN** `PingAsync` SHALL return an unsupported result record without throwing an unhandled exception or logging repeated per-cycle error spam
- **AND** the tracker SHALL pause further `Ping` invocations for the remainder of the current SignalR connection until a subsequent reconnect

#### Scenario: Passive HTTP observation captures upload failures and throughput without counting 4xx errors
- **WHEN** `NetworkQualityHttpObserverHandler` observes UrbanManagement HTTP calls (`IUrbanManagementApi`, `UrbanTusAttachmentClient`, `IUrbanAuthApi`)
- **THEN** transport failures (`HttpRequestException`, timeout `TaskCanceledException` not initiated by the caller token, and HTTP `502`/`503`/`504`) SHALL be recorded as network failures
- **AND** HTTP `4xx` business validation responses SHALL NOT be counted as network failures
- **AND** successful requests with request payload size at least 50 KB SHALL record an estimated uplink throughput in kbps without generating extra probe traffic

#### Scenario: Sliding-window reconnect counting tracks flapping connections
- **WHEN** `DeviceStatusSignalRClient` experiences connection drops and reconnects
- **THEN** the tracker SHALL record disconnect/reconnect timestamps in a bounded in-memory buffer and compute the sliding 15-minute reconnect count (`ReconnectCount15m`) for heartbeat reporting

### Requirement: Three-Tier Dedicated-Line Quality Evaluation with Hysteresis

`MaterialClient.Common` SHALL evaluate collected in-memory samples via pure static or type-owned evaluation logic (not a stateless DI service and without C# tuples) using configurable dedicated-line thresholds and hysteresis to prevent status flapping, producing `Good`, `Degraded`, `Poor`, or `Unknown` along with a structured English `ReasonCode` (`Healthy`, `Sampling`, `HighLatency`, `HighJitter`, `FrequentReconnect`, `ProbeTimeout`, `UploadTimeout`, `UploadFailure`) formatted into Chinese by the Admin UI so C# source files remain free of non-comment Chinese literals.

#### Scenario: Insufficient initial samples report Unknown
- **WHEN** a client has just connected and has fewer than 2 completed probe samples and no consecutive network failure trigger
- **THEN** evaluation SHALL output `Status = "Unknown"` and `ReasonCode = "Sampling"`

#### Scenario: Consecutive threshold breaches downgrade status with hysteresis
- **WHEN** dedicated-line RTT, probe failure rate, 15-minute reconnect count, or passive HTTP upload network failure rate breaches the configured `Poor` threshold (default P50 >= 200 ms, P95 >= 500 ms, probe failure >= 15%, reconnects >= 3, or HTTP upload network failure >= 30% / >= 2 consecutive failures) for 2 consecutive evaluation cycles
- **THEN** evaluation SHALL transition `Status` to `"Poor"` and populate the primary English `ReasonCode`
- **AND** a single transient spike followed by normal samples SHALL NOT flip `Status` to `"Poor"`

#### Scenario: Recovery requires stricter thresholds across consecutive cycles
- **WHEN** `Status` is currently `"Poor"` and metrics improve only slightly below the downgrade trigger without meeting the stricter recovery threshold for 3 consecutive cycles
- **THEN** `Status` SHALL remain `"Poor"` until the stricter recovery criteria hold across 3 consecutive cycles

