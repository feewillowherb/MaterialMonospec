# urban-v2-four-machine-code Specification

## Purpose
TBD - created by archiving change add-urban-v2-four-machine-code. Update Purpose after archive.
## Requirements
### Requirement: Urban V2 independent product code and fixed four-slot sub-table model

The system SHALL introduce Urban V2 as an independent product (`ProductCode = 5002`) supporting up to 4 concurrent industrial PCs per project via fixed slots `Slot ∈ {1, 2, 3, 4}`. Both BasePlatform and UrbanManagement MUST persist V2 slot bindings in dedicated slot sub-tables without database foreign keys (`Slot`, nullable `MachineCode`, `SiteName`), and MUST NOT alter the single-machine overwrite behavior of `ProductCode = 5001`. A single project (`ProId`) SHALL be allowed to hold both `5001` and `5002` authorizations concurrently without mutual exclusion.

#### Scenario: Four slots bind four concurrent machines on the same project

- **WHEN** a project authorized for `ProductCode = 5002` activates distinct machines A, B, C, and D on slots 1, 2, 3, and 4 respectively
- **THEN** all four slot rows SHALL be persisted with their respective `MachineCode` and `SiteName`
- **AND** all four machines SHALL be able to upload weighing and passage records concurrently without triggering `DeviceChanged`

#### Scenario: Coexisting 5001 and 5002 authorizations on the same project

- **WHEN** a project holds both a `5001` authorization and a `5002` authorization
- **THEN** `5001` SHALL continue reading and writing the single-machine fields on `JC_ProductAuthority` / `GovProject`
- **AND** `5002` SHALL read and write the slot sub-tables and V2-scoped `AuthEndTime` independently without overwriting `5001` data

#### Scenario: Empty slot model reserves future unbind capability

- **WHEN** a slot row exists or is later cleared with `MachineCode = null`
- **THEN** the slot sub-table schema, F4 verification, and catalog synchronization SHALL treat only non-empty `MachineCode` rows as active bindings
- **AND** this phase MUST NOT expose unbind UI or unbind API endpoints

### Requirement: Slot-targeted activation code generation, overwrite, and duplicate-machine rejection

BasePlatform SHALL require selecting a target slot (`1..4`) when issuing an online activation code for `ProductCode = 5002`, storing `ProId`, `ProductCode`, `Slot`, `SiteName`, `AccessCode`, and `AuthEndTime` in Redis. Activation SHALL reuse the `ActivateUrban` endpoint branching on `ProductCode`. Activating slot `N` MUST overwrite only slot `N` while leaving other slots intact, MUST succeed idempotently when the same machine reactivates the same slot, and MUST reject activation when the same `MachineCode` already occupies another slot of the same project. `ProductCode = 5002` MUST NOT provide offline `.urban` license file downloads.

#### Scenario: Replacing a machine on slot 1 preserves slots 2 to 4

- **WHEN** slot 1 is bound to machine A and slots 2–4 are bound to machines B–D
- **AND** machine E activates using a `5002` activation code issued for slot 1
- **THEN** slot 1 SHALL be updated to machine E
- **AND** slots 2–4 SHALL remain unchanged
- **AND** machine A SHALL receive `DeviceChanged` on its next F4 check while machines B–E continue operating normally

#### Scenario: Same machine reactivating the same slot is idempotent

- **WHEN** machine A is already bound to slot 2 of a `5002` project
- **AND** machine A activates again with a valid activation code for slot 2
- **THEN** activation SHALL succeed and return a refreshed JWT for machine A on slot 2

#### Scenario: Same machine attempting to bind a second slot is rejected

- **WHEN** machine A is already bound to slot 1 of a `5002` project
- **AND** machine A attempts to activate using a code issued for slot 2 of the same project
- **THEN** BasePlatform SHALL reject the activation with a clear error message
- **AND** slot 2 SHALL NOT be overwritten

#### Scenario: Offline .urban download is not offered for 5002

- **WHEN** an operator views a `5002` authorization in BasePlatform
- **THEN** offline `.urban` file download SHALL NOT be enabled for `5002`
- **AND** online activation code issuance with slot selection SHALL be used instead

### Requirement: BasePlatform-authoritative SiteName and business record snapshot

Each `5002` slot SHALL carry a `SiteName` field that MUST ONLY be created or edited in BasePlatform. When issuing an activation code for slot `N`, `SiteName` SHALL be optional and MUST default to `场地{N}` when omitted or blank. BasePlatform SHALL allow editing `SiteName` for an existing slot without re-issuing an activation code. UrbanManagement SHALL sync `SiteName` from BasePlatform (via activation and catalog pull) as read-only metadata, and weighing/passage records SHALL persist a redundant `SiteName` snapshot at record ingestion time so later slot renames do not mutate historical records.

#### Scenario: Default SiteName applied when omitted during code issuance

- **WHEN** an operator issues a `5002` activation code for slot 3 with an empty `SiteName`
- **THEN** BasePlatform SHALL normalize `SiteName` to `场地3`
- **AND** the activated slot and issued JWT SHALL carry `siteName = "场地3"`

#### Scenario: Renaming a slot in BasePlatform preserves historical snapshots

- **WHEN** a weighing record and a passage record are uploaded while slot 1 has `SiteName = "东门1号地磅"`
- **AND** an operator later renames slot 1 in BasePlatform to `"东门新地磅"`
- **THEN** the previously persisted weighing and passage records SHALL retain `SiteName = "东门1号地磅"`
- **AND** after catalog sync and JWT refresh, subsequent uploads from slot 1 SHALL snapshot `"东门新地磅"`

### Requirement: F4 set-membership verification and per-request RefreshJwt for 5002

UrbanManagement `JwtAntiTamperService` SHALL branch F4 verification by the JWT `productCode` claim (defaulting missing `productCode` to `5001` for legacy 1.0 client compatibility). For `5002` tokens, F4 SHALL verify that `jwt.machineCode` is a member of the project's non-empty `GovProjectMachineSlot` set (case-insensitive) and that the project's V2 `AuthEndTime` is valid. When refreshing a `5002` JWT, UrbanManagement MUST pass the requesting machine's `machineCode` and `productCode = 5002` to BasePlatform, and BasePlatform MUST verify membership in the project's non-empty `5002` slots before signing a refreshed JWT bound to that requesting machine with the latest `siteName` and `authEndTime`.

#### Scenario: Valid 5002 token passes F4 and refreshes for the requesting machine

- **WHEN** machine B (bound to slot 2 of a `5002` project) sends a request with a valid `5002` JWT
- **THEN** UrbanManagement SHALL verify `machineB` is present in the project's non-empty `GovProjectMachineSlot` rows and V2 `AuthEndTime` has not expired
- **AND** UrbanManagement SHALL call BasePlatform `RefreshJwt` with `machineCode = machineB` and `productCode = 5002`
- **AND** the returned JWT SHALL retain `machineCode = machineB`, `productCode = 5002`, `slot = 2`, and the latest `siteName`

#### Scenario: Legacy 5001 token without productCode claim continues using V1 F4

- **WHEN** a legacy 1.0 client sends a valid JWT without a `productCode` claim (or with `productCode = 5001`)
- **THEN** UrbanManagement SHALL verify `jwt.machineCode` strictly equals `GovProject.MachineCode`
- **AND** SHALL refresh the token using the `5001` path

