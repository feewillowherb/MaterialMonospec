## ADDED Requirements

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
