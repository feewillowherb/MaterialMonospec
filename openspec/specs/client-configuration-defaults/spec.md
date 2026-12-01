# client-configuration-defaults Specification

## Purpose
TBD - created by archiving change refactor-clean-materialclient-appsettings. Update Purpose after archive.
## Requirements
### Requirement: Centralized Built-in Configuration Defaults

MaterialClient SHALL define shared static configuration constants and built-in defaults in a single static source of truth (`MaterialClientConfigurationDefaults` in `MaterialClient.Common`) without registering new DI services, and SHALL keep all moved settings overridable via `IConfiguration` (external `appsettings*.json`, environment variables, command-line arguments, or User Secrets).

#### Scenario: StaticLicenseChecker falls back to built-in JWT public key

- **WHEN** `Jwt:PublicKey` is absent or empty in `IConfiguration`
- **THEN** `StaticLicenseChecker` SHALL load `MaterialClientConfigurationDefaults.DefaultJwtPublicKeyPem`
- **AND** JWT signature verification SHALL succeed for tokens signed by the matching issuer private key

#### Scenario: Explicit Jwt:PublicKey overrides built-in default

- **WHEN** `Jwt:PublicKey` is explicitly provided in `IConfiguration`
- **THEN** `StaticLicenseChecker` SHALL use the configured value instead of the built-in default

#### Scenario: Streets and SolidWasteTypes fall back to built-in defaults

- **WHEN** `Streets` or `SolidWasteTypes` sections are absent from `IConfiguration`
- **THEN** `MaterialClient.SolidWaste` SHALL populate `StreetsConfig` and `SolidWasteTypeConfig` from `MaterialClientConfigurationDefaults.DefaultStreets` and `MaterialClientConfigurationDefaults.DefaultSolidWasteTypes`

#### Scenario: LowPriorityPlateColors falls back only when section is absent

- **WHEN** `LowPriorityPlateColors` is absent from `IConfiguration`
- **THEN** `AttendedWeighingService` SHALL initialize `PlateNumberService` with `MaterialClientConfigurationDefaults.DefaultLowPriorityPlateColors` (`Blue`, `Green`)
- **WHEN** `LowPriorityPlateColors` is explicitly configured in `IConfiguration`
- **THEN** `AttendedWeighingService` SHALL use the explicitly configured values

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

### Requirement: Clean Host appsettings Files With Explicit Exclusions

All 4 MaterialClient desktop hosts SHALL keep `appsettings.json` empty (`{}`) and exclude `appsettings.json` from publish output (`CopyToPublishDirectory="Never"`), while explicitly leaving `AliyunOss` and `Encryption:AesKey` untouched in `appsettings.secret.json` for separate follow-up handling.

#### Scenario: appsettings.json is empty and excluded from publish output

- **WHEN** inspecting `appsettings.json` and `.csproj` across `MaterialClient`, `MaterialClient.SolidWaste`, `MaterialClient.Urban`, and `MaterialClient.Recycle`
- **THEN** every `appsettings.json` SHALL be an empty JSON object `{}`
- **AND** every host `.csproj` SHALL set `<CopyToPublishDirectory>Never</CopyToPublishDirectory>` for `appsettings.json`

#### Scenario: SQLite database connection string resolves against active data root

- **WHEN** any of the 4 MaterialClient hosts initializes its EF Core SQLite DbContexts
- **THEN** the SQLite connection string SHALL resolve to `MaterialClient.db` inside `PathManager.DataRoot` (`<InstallDrive>\ProgramData\<AppFolderName>` under Velopack, e.g. `D:\ProgramData\MaterialClient.Urban`, or `AppContext.BaseDirectory` otherwise) without requiring `ConnectionStrings:Default` in `appsettings.json`

#### Scenario: AliyunOss and Encryption:AesKey remain excluded and unchanged

- **WHEN** inspecting `appsettings.secret.json` across `MaterialClient`, `MaterialClient.SolidWaste`, and `MaterialClient.Urban`
- **THEN** existing `AliyunOss` and `Encryption:AesKey` sections SHALL remain intact and unmodified
- **AND** none of the 4 hosts' `appsettings.secret.json` SHALL contain `BasePlatform:BaseUrl`, `MaterialPlatform:BaseUrl`, or `SignalR`

### Requirement: Environment-Aware Default Service Endpoints

`MaterialClientConfigurationDefaults` SHALL define built-in default service endpoint URLs using `#if DEBUG` (test/local endpoints) and `#else` / Release (production endpoints), and all Refit / HttpClient registrations (`RefitClientRegistrationExtensions`, `MaterialClientUrbanModule`, `MaterialClientRecycleModule`) SHALL fall back to these defaults when `IConfiguration` does not specify a non-empty URL.

#### Scenario: Release build defaults to production endpoints without appsettings.json

- **WHEN** running a `Release` build with no `BasePlatform:BaseUrl`, `MaterialPlatform:BaseUrl`, or `UrbanManagement:BaseUrl` configured
- **THEN** `BasePlatform:BaseUrl` SHALL default to `http://base.publicapi.findong.com`
- **AND** `MaterialPlatform:BaseUrl` SHALL default to `http://mt.publicapi.findong.com`
- **AND** `UrbanManagement:BaseUrl` SHALL default to `http://191.12.234.212:5233`
- **AND** Urban `SignalRClientOptions.ServerUrl` SHALL derive `http://191.12.234.212:5233/hubs/devicestatus`

#### Scenario: Debug build defaults to test/local endpoints to prevent accidental production writes

- **WHEN** running a `Debug` build with no service URLs configured
- **THEN** `BasePlatform:BaseUrl` SHALL default to `http://192.168.3.135:8551`
- **AND** `MaterialPlatform:BaseUrl` SHALL default to `http://localhost:5000`
- **AND** `UrbanManagement:BaseUrl` SHALL default to `http://192.168.3.138:5333`

#### Scenario: Explicit appsettings.json URL overrides built-in default without secret.json shadowing

- **WHEN** an operator or tester places an `appsettings.json` specifying `BasePlatform:BaseUrl`, `MaterialPlatform:BaseUrl`, `UrbanManagement:BaseUrl`, or `RecycleSync:ApiUrl`
- **THEN** the configured URL SHALL override the built-in default
- **AND** `appsettings.secret.json` SHALL NOT contain `BasePlatform:BaseUrl` or `MaterialPlatform:BaseUrl` that would shadow `appsettings.json`

### Requirement: Velopack-Aware Runtime Data Root Isolation

`PathManager` SHALL automatically resolve the default runtime data root (`PathManager.DataRoot`) to `<InstallDrive>\ProgramData\<AppFolderName>` (derived from the install root's drive via `Path.GetPathRoot`, e.g. `D:\ProgramData\MaterialClient.Urban` when installed on `D:\` or `C:\ProgramData\MaterialClient.Urban` when installed on `C:\`) when running inside a Velopack layout (executable directory named `current` with `Update.exe` in its parent directory), and to `AppContext.BaseDirectory` otherwise; all runtime data, logs, local image cleanup, camera test captures, ticket exports, and optional `appsettings*.json` overrides SHALL resolve against `PathManager.DataRoot` so that both OTA updates and full Velopack uninstalls preserve runtime data on the installation drive without automatic legacy migration.

#### Scenario: Velopack installation layout resolves data root to install-drive ProgramData directory

- **WHEN** the executable directory is `<InstallRoot>\current` and `<InstallRoot>\Update.exe` exists
- **THEN** `PathManager.ResolveDefaultDataRoot` SHALL derive `<InstallDrive>\ProgramData\<AppFolderName>` from `<InstallRoot>`'s drive root, ensure it exists, and return `<InstallDrive>\ProgramData\<AppFolderName>` (outside `<InstallRoot>`)
- **AND** SQLite database, logs, local image cleanup, and optional `appsettings*.json` overrides SHALL resolve under `<InstallDrive>\ProgramData\<AppFolderName>` rather than `<InstallRoot>\current` or `<InstallRoot>\data`

#### Scenario: Non-Velopack layout keeps executable directory as data root

- **WHEN** the executable directory is not a Velopack `current` directory with a parent `Update.exe`
- **THEN** `PathManager.ResolveDefaultDataRoot` SHALL return the executable directory (`AppContext.BaseDirectory`)
- **AND** existing local development and portable deployments SHALL retain identical file paths

### Requirement: LPR listen URL and MinimalWebHost URL stay on separate defaults

MaterialClient SHALL keep Hikvision LPR listen address (`SystemSettings.Urls`, settings UI plate-receive URL) on a different default port from the diagnostic MinimalWebHost. `SystemSettings.Urls` MUST default to `http://localhost:9960`. `MinimalWebHost:Urls` MUST default to `http://localhost:9933`. Diagnostic host URL resolution MUST NOT fall back to `SystemSettings.Urls`.

#### Scenario: Fresh SystemSettings uses LPR listen default 9960

- **WHEN** a new `SystemSettings` instance is created without an explicit `Urls` value
- **THEN** `Urls` SHALL be `http://localhost:9960`

#### Scenario: MinimalWebHost defaults to 9933 without SystemSettings fallback

- **WHEN** `MinimalWebHost:Urls` is omitted from `IConfiguration` for Standard or SolidWaste
- **THEN** `MinimalWebHostService` SHALL bind to `http://localhost:9933`
- **AND** SHALL NOT use `SystemSettings.Urls` as the listen address

#### Scenario: Explicit MinimalWebHost Urls still wins

- **WHEN** `MinimalWebHost:Urls` is set (for example `MinimalWebHost__Urls` or appsettings)
- **THEN** the diagnostic host SHALL bind to that configured URL regardless of `SystemSettings.Urls`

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

