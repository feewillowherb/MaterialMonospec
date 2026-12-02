# baseplatform-project-catalog-api Specification Delta

## MODIFIED Requirements

### Requirement: Project catalog API provides paged ProId and ProName

The `FdSoft.BasePlatform.PublicApi` system SHALL provide a read-only endpoint `GET /Api/ProjectCatalog/ListProjects` that returns paged project catalog data for supported product authorizations including `ProductCode = 5001` (Urban V1) and `ProductCode = 5002` (Urban V2). Each item SHALL include `proId`, `proName`, `productCode`, `proAddress`, `shigongUnitName`, `buildLicenseNo`, `fdBuildLicenseNo`, and `authEndTime`. For `ProductCode = 5002` items, each item SHALL additionally include `slots` containing the project's slot bindings (`slot`, `machineCode`, `siteName`), and a `5002` authorization SHALL qualify for inclusion when at least one slot has a non-empty `MachineCode` (and `DeleteStatus = 0`). When a single project holds both `5001` and `5002` authorizations, both entries SHALL be returned keyed by `(proId, productCode)` without dropping either entry.

#### Scenario: Return paged project catalog with 5002 slot details

- **WHEN** an authorized client calls `/Api/ProjectCatalog/ListProjects?pageIndex=1&pageSize=500`
- **AND** a project has a `ProductCode = 5002` authorization with at least one non-empty slot binding
- **THEN** the API SHALL return a catalog item with `productCode = 5002` and a `slots` array containing each configured slot's `slot`, `machineCode`, and `siteName`
- **AND** the API SHALL NOT include sensitive fields such as secret or organization codes

#### Scenario: Coexisting 5001 and 5002 project returns both catalog entries

- **WHEN** a project has both an active `5001` authorization (non-empty `MachineCode`) and an active `5002` authorization (at least one non-empty slot)
- **THEN** the catalog API SHALL return both the `5001` item and the `5002` item for that `proId`
- **AND** neither entry SHALL overwrite or suppress the other

#### Scenario: Exclude 5002 project with all empty slots

- **WHEN** a project has a `ProductCode = 5002` row in `JC_ProductAuthority` but zero slots have a non-empty `MachineCode`
- **THEN** that `5002` entry SHALL NOT appear in catalog `items`
