# recycle-client-velopack-ota Specification

## Purpose
TBD - created by archiving change add-recycle-client-velopack-ota. Update Purpose after archive.
## Requirements
### Requirement: Recycle OTA feed URL defaults to /updates/recycle

`MaterialClientConfigurationDefaults.ResolveOtaFeedUrl` SHALL derive `{urbanManagementBaseUrl}/updates/recycle` when called for `HostProduct.Recycle` without an explicit `explicitFeedUrl`, and SHALL return `explicitFeedUrl` trimmed when provided.

#### Scenario: Default Recycle feed URL derived from UrbanManagement base URL

- **WHEN** `ResolveOtaFeedUrl(null, "http://192.168.3.138:5333", HostProduct.Recycle)` is called
- **THEN** the result SHALL be `"http://192.168.3.138:5333/updates/recycle"`

#### Scenario: Explicit feed URL overrides default

- **WHEN** `ResolveOtaFeedUrl("C:\\updates\\recycle", "http://192.168.3.138:5333", HostProduct.Recycle)` is called
- **THEN** the result SHALL be `"C:\\updates\\recycle"`

### Requirement: Recycle client reports ProductCode 5020 and defers apply when weighing is active

`MaterialClient.Recycle` SHALL execute `VelopackApp.Build().Run()` before acquiring the single-instance mutex, report `ClientOtaStatusReport` with `ProductCode = 5020` over `DeviceStatusHub`, and defer applying a downloaded update when `IAttendedWeighingService.GetCurrentStatus()` is not `OffScale`.

#### Scenario: Recycle OTA status report carries ProductCode 5020

- **WHEN** `RecycleOtaControlService` reports OTA status to `DeviceStatusHub`
- **THEN** `ClientOtaStatusReport.ProductCode` SHALL be `5020`

