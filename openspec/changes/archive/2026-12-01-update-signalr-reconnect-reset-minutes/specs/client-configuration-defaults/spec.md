## MODIFIED Requirements

### Requirement: Host-Specific Built-in Defaults and SignalR URL Derivation

Each of the 4 MaterialClient desktop hosts (`MaterialClient`, `MaterialClient.SolidWaste`, `MaterialClient.Urban`, `MaterialClient.Recycle`) SHALL embed its own default behavioral flags in code so removing redundant sections from `appsettings.json` preserves existing runtime behavior.

#### Scenario: Urban SignalR ServerUrl derived from UrbanManagement BaseUrl

- **WHEN** `SignalR:ServerUrl` is not explicitly configured in `IConfiguration` for `MaterialClient.Urban`
- **THEN** `SignalRClientOptions.ServerUrl` SHALL be derived as `{UrbanManagement:BaseUrl}/hubs/devicestatus` (normalizing trailing slashes)
- **AND** Urban SignalR reconnect defaults (`ReconnectDelays`, `MaxReconnectAttempts`, `PersistentReconnect = true`, `ReconnectResetMinutes = 30`, `MessageQueueSize = 100`) SHALL apply without requiring a `SignalR` block in `appsettings.json`

#### Scenario: Explicit SignalR ServerUrl overrides derivation

- **WHEN** `SignalR:ServerUrl` is explicitly configured in `IConfiguration` (e.g., via `appsettings.secret.json` or environment variable)
- **THEN** `SignalRClientOptions.ServerUrl` SHALL use the explicitly configured URL

#### Scenario: Host-specific MinimalWebHost and Polling defaults preserved

- **WHEN** `MinimalWebHost` and `BackgroundServices:Polling` are omitted from `appsettings.json`
- **THEN** `MaterialClient.Urban` SHALL default `MinimalWebHost:EnableOnStartup` to `false` and `Urban:UploadPollingPeriodMs` to `80000`
- **AND** `MaterialClient` and `MaterialClient.SolidWaste` SHALL default `BackgroundServices:Polling` to `false` and `MinimalWebHost:EnableOnStartup` to `true`
- **AND** `MaterialClient.Recycle` SHALL default `BackgroundServices:Polling` to `true` and `MinimalWebHost:EnableOnStartup` to `true`

## ADDED Requirements

### Requirement: SignalR Persistent Reconnect Reset Interval in Minutes

MaterialClient SHALL express the persistent SignalR reconnect reset wait as minutes via `SignalRClientOptions.ReconnectResetMinutes` (configuration key `SignalR:ReconnectResetMinutes`), SHALL default Urban built-in value to 30, and SHALL clamp the effective wait used by `DeviceStatusSignalRClient` to a minimum of 15 minutes. `ReconnectResetHours` SHALL NOT remain as a supported option property or configuration key.

#### Scenario: Default reset wait is 30 minutes

- **WHEN** `MaterialClient.Urban` configures `SignalRClientOptions` without an explicit `SignalR:ReconnectResetMinutes` value
- **THEN** `ReconnectResetMinutes` SHALL be 30
- **AND** after a reconnect attempt window is exhausted with `PersistentReconnect = true`, the client SHALL wait 30 minutes before starting a new attempt cycle

#### Scenario: Values below 15 minutes are clamped

- **WHEN** `SignalR:ReconnectResetMinutes` is configured to a value less than 15
- **THEN** `DeviceStatusSignalRClient` SHALL use an effective reset wait of 15 minutes

#### Scenario: Hours-based option is removed

- **WHEN** inspecting `SignalRClientOptions` and Urban SignalR configuration binding
- **THEN** the type SHALL expose `ReconnectResetMinutes` and SHALL NOT expose `ReconnectResetHours`
- **AND** binding SHALL NOT map a `SignalR:ReconnectResetHours` key into the reset wait
