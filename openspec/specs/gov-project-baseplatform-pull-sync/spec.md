# gov-project-baseplatform-pull-sync Specification

## Purpose
TBD - created by archiving change sync-gov-project-from-baseplatform-publicapi. Update Purpose after archive.
## Requirements
### Requirement: UrbanManagement periodically pulls project catalog from BasePlatform

UrbanManagement SHALL run a periodic background worker that calls BasePlatform.PublicApi project catalog endpoint to fetch project data over HTTPS. The fetched payload MAY include `fdBuildLicenseNo` in the wire format, but UrbanManagement MUST NOT persist `FdBuildLicenseNo` on `GovProject`. Persisted catalog fields SHALL include `ProId`, `ProName`, `ProAddress`, `ShigongUnitName`, `BuildLicenseNo`, and `AuthEndTime`.

#### Scenario: Worker executes on configured interval

- **WHEN** `BasePlatformSync:Enabled` is true and `PullIntervalMinutes` is configured

- **THEN** the worker SHALL execute using the configured interval

- **AND** each execution SHALL call BasePlatform with configured `BaseUrl`, `ApiKey`, and `PageSize`

### Requirement: Sync inserts only new GovProject records

UrbanManagement sync logic SHALL insert records whose `ProId` does not already exist in local `GovProject.Id`. For existing records, sync SHALL update all catalog-sourced fields from the API response (`ProName`, `ProAddress`, `ShigongUnitName`, access-code / license fields, `AuthEndTime`) and SHALL NOT update local operational fields (**`IsSyncEnabled`**, **`CreationTime`**, soft-delete state).

#### Scenario: First pull inserts all unknown projects

- **WHEN** local `GovProject` table does not contain incoming `ProId` values
- **THEN** the sync SHALL insert new `GovProject` rows for all incoming records with all catalog-sourced fields populated
- **AND** `IsSyncEnabled` SHALL be initialized to `false`

#### Scenario: Repeated pull updates all catalog fields for existing records

- **WHEN** a subsequent pull receives an existing `ProId` with any changed catalog-sourced field
- **THEN** the sync SHALL update catalog-sourced fields from the API response
- **AND** the sync SHALL insert zero new rows for that `ProId`
- **AND** the sync SHALL NOT modify `IsSyncEnabled`, `CreationTime`, `IsDeleted`, or `DeletionTime`

#### Scenario: Repeated pull is idempotent when remote data unchanged

- **WHEN** a subsequent pull receives existing `ProId` values with identical catalog-sourced field values
- **THEN** the sync SHALL insert zero rows
- **AND** the sync MAY perform no-op updates for unchanged records

#### Scenario: Source project name changed remotely

- **WHEN** BasePlatform returns an existing `ProId` with changed `ProName`
- **THEN** UrbanManagement SHALL update local `ProName` to match the remote value
- **AND** SHALL leave `IsSyncEnabled` unchanged

### Requirement: New records initialize license fields via provider abstraction

For each newly inserted `GovProject`, UrbanManagement SHALL populate `BuildLicenseNo` and `AuthEndTime` directly from the BasePlatform catalog API response fields (`buildLicenseNo`, `authEndTime`). For existing records, pull sync SHALL update these same fields from the API response. Pull sync MUST ignore `fdBuildLicenseNo` for persistence.

#### Scenario: Sync maps license fields from API response on insert

- **WHEN** pull sync inserts a new `GovProject` from a catalog item

- **THEN** `BuildLicenseNo` SHALL be set from `buildLicenseNo`

- **AND** `AuthEndTime` SHALL be set from `authEndTime`

- **AND** MUST NOT set `FdBuildLicenseNo`

#### Scenario: Sync updates license fields from API response on existing record

- **WHEN** pull sync updates an existing `GovProject` from a catalog item

- **THEN** `BuildLicenseNo` SHALL be updated from `buildLicenseNo`

- **AND** `AuthEndTime` SHALL be updated from `authEndTime`

- **AND** MUST NOT update or create `FdBuildLicenseNo`

### Requirement: Pull sync handles paging and partial failures safely
UrbanManagement pull sync SHALL read remote data in pages and SHALL keep local consistency when remote calls fail.

#### Scenario: Multi-page pull for large dataset
- **WHEN** remote total records exceed one page size (for example ~1500 with page size 500)
- **THEN** sync SHALL continue paging until all pages are read
- **AND** merged remote set SHALL be used for deduplication and insert decisions

#### Scenario: Unauthorized or server failure from remote API
- **WHEN** remote API responds with 401 or 5xx during pull
- **THEN** worker SHALL log failure with actionable context
- **AND** worker SHALL stop current execution without writing partial inconsistent updates
- **AND** worker SHALL retry on next scheduled cycle

### Requirement: Sync validates product code at boundary without persisting

UrbanManagement SHALL accept remote catalog `productCode` values **5001** (`ProductCode.Urban`) and **5020** (`ProductCode.Recycle`) at the pull-sync boundary. Accepted items SHALL be persisted such that Admin can distinguish Urban vs Recycle authorizations（含持久化产品码或等价区分字段）。其它 `productCode` SHALL 被跳过。

#### Scenario: Urban product code accepted

- **WHEN** pull sync receives a catalog item with `productCode = 5001`
- **THEN** the sync SHALL proceed with insert or full catalog-field update processing for that item
- **AND** the local record SHALL be distinguishable as Urban（5001）

#### Scenario: Recycle product code accepted

- **WHEN** pull sync receives a catalog item with `productCode = 5020`
- **THEN** the sync SHALL proceed with insert or update for that Recycle authorization
- **AND** SHALL NOT replace or delete a coexisting Urban（5001） authorization for the same project identity when both exist

#### Scenario: Unsupported product code is skipped

- **WHEN** pull sync receives a catalog item with `productCode` not equal to `5001` or `5020`
- **THEN** the sync SHALL NOT insert or update a project authorization for that item
- **AND** SHALL log a warning including `proId` and the unexpected `productCode`

### Requirement: Sync persists project address and construction unit name

UrbanManagement SHALL persist `ProAddress` and `ShigongUnitName` from the catalog API when inserting new `GovProject` records and when updating existing records during pull sync.

#### Scenario: Address and unit name mapped on insert

- **WHEN** pull sync inserts a new `GovProject` from a catalog item containing `proAddress` and `shigongUnitName`

- **THEN** `GovProject.ProAddress` SHALL be set from `proAddress`

- **AND** `GovProject.ShigongUnitName` SHALL be set from `shigongUnitName`

#### Scenario: Address and unit name updated on sync for existing record

- **WHEN** pull sync updates an existing local `GovProject` from a catalog item

- **THEN** `GovProject.ProAddress` SHALL be updated from `proAddress`

- **AND** `GovProject.ShigongUnitName` SHALL be updated from `shigongUnitName`

### Requirement: Catalog pull persists project completion

UrbanManagement SHALL persist an explicitly supplied `isCompleted` on the corresponding project and expose it on the Admin project DTO. New projects without the field SHALL default to false.

#### Scenario: Sync completion or a correction

- **WHEN** a successful pull returns an explicit completion flag for a project
- **THEN** the matching project SHALL reflect that flag without changing the processing rules for authorization, device reporting, weighing intake or background synchronization

#### Scenario: Older catalog omits the flag

- **WHEN** a successful pull returns a project without a completion flag
- **THEN** an existing project SHALL keep its stored completion flag

