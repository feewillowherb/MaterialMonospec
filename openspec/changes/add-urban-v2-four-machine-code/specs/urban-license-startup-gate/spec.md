# urban-license-startup-gate Specification Delta

## MODIFIED Requirements

### Requirement: Startup blocks when authorization is invalid

MaterialClient.Urban 2.0 SHALL validate startup authorization via `TryExecuteStartupLicenseCheckAsync` in both Debug and Release builds before presenting the weighing main window. Authorization SHALL be considered valid only when startup JWT validation succeeds via `IStaticLicenseChecker`, yields a non-empty `ProId` in `LicenseCheckResult`, and carries `productCode = 5050` (tokens with `productCode = 5001` or missing `productCode` MUST be rejected), except that Debug builds MAY skip JWT `machineCode` claim mismatch while still requiring a valid RS256-signed, non-expired `5050` token with required claims. Invalid authorization MUST block the main window and normal services in Release; Debug follows the same gate except for the machineCode relaxation.

#### Scenario: Legacy 5001 JWT is rejected by 2.0 client startup gate

- **WHEN** MaterialClient.Urban 2.0 starts with a locally cached JWT whose `productCode` is `5001` or omitted
- **THEN** startup authorization SHALL be invalid
- **AND** the client SHALL NOT open `UrbanAttendedWeighingWindow`
- **AND** the client SHALL require online activation with a valid `5050` activation code

#### Scenario: Valid 5050 JWT allows startup and persists Slot and SiteName

- **WHEN** MaterialClient.Urban 2.0 starts with a valid `5050` JWT containing `proId`, `machineCode`, `slot`, and `siteName`
- **THEN** startup authorization SHALL succeed
- **AND** `LicenseInfo` SHALL persist `ProductCode = 5050`, `Slot`, and `SiteName`
- **AND** `UrbanAttendedWeighingWindow` SHALL open normally
