# Urban License Startup Gate Specification

## Purpose

定义 MaterialClient.Urban 启动时 JWT 授权门禁：无有效 `ProId` 时阻塞进入称重主界面，并向用户展示未授权提示。
## Requirements
### Requirement: Startup blocks when authorization is invalid

MaterialClient.Urban 2.0 SHALL validate startup authorization via `TryExecuteStartupLicenseCheckAsync` in both Debug and Release builds before presenting the weighing main window. Authorization SHALL be considered valid only when startup JWT validation succeeds via `IStaticLicenseChecker`, yields a non-empty `ProId` in `LicenseCheckResult`, and carries `productCode = 5002` (tokens with `productCode = 5001` or missing `productCode` MUST be rejected), except that Debug builds MAY skip JWT `machineCode` claim mismatch while still requiring a valid RS256-signed, non-expired `5002` token with required claims. Invalid authorization MUST block the main window and normal services in Release; Debug follows the same gate except for the machineCode relaxation.

#### Scenario: Legacy 5001 JWT is rejected by 2.0 client startup gate

- **WHEN** MaterialClient.Urban 2.0 starts with a locally cached JWT whose `productCode` is `5001` or omitted
- **THEN** startup authorization SHALL be invalid
- **AND** the client SHALL NOT open `UrbanAttendedWeighingWindow`
- **AND** the client SHALL require online activation with a valid `5002` activation code

#### Scenario: Valid 5002 JWT allows startup and persists Slot and SiteName

- **WHEN** MaterialClient.Urban 2.0 starts with a valid `5002` JWT containing `proId`, `machineCode`, `slot`, and `siteName`
- **THEN** startup authorization SHALL succeed
- **AND** `LicenseInfo` SHALL persist `ProductCode = 5002`, `Slot`, and `SiteName`
- **AND** `UrbanAttendedWeighingWindow` SHALL open normally

### Requirement: Unauthorized notice dialog

When startup authorization is invalid, MaterialClient.Urban SHALL display a modal notice to the user before exit. The notice MUST use user-facing Chinese text indicating the software is not authorized. The notice SHALL instruct the user to obtain a valid Urban license file (`license.urban`) and place it in the application directory, then restart. The notice MAY include the technical failure message from `LicenseCheckResult.Message` as secondary detail.

#### Scenario: User sees unauthorized message

- **WHEN** startup authorization is invalid
- **THEN** SHALL display a dialog with a title or primary message equivalent to 「软件未授权」
- **AND** SHALL include guidance to deploy `license.urban`
- **AND** SHALL NOT display the weighing main interface behind the dialog

#### Scenario: User confirms and application exits

- **WHEN** the user dismisses the unauthorized notice
- **THEN** SHALL call application shutdown
- **AND** SHALL NOT start SignalR client, polling upload worker, or device services for weighing

### Requirement: Startup authorization result exposed to App layer

The authorization outcome from `MaterialClientUrbanModule` initialization SHALL be available to `App.axaml.cs` through an injectable service or equivalent ABP-registered singleton so the UI layer can branch without duplicating JWT validation logic.

#### Scenario: App reads module authorization result

- **WHEN** `AbpApplication.InitializeAsync` completes
- **THEN** `App.axaml.cs` SHALL read whether startup authorization succeeded
- **AND** SHALL branch to main window or unauthorized notice based on that result only

