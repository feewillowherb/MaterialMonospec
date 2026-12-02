# gov-project-baseplatform-pull-sync Specification Delta

## MODIFIED Requirements

### Requirement: Sync validates product code at boundary without persisting

UrbanManagement SHALL accept remote catalog `productCode` values **5001** (`ProductCode.Urban`), **5020** (`ProductCode.Recycle`), and **5002** (`ProductCode.UrbanV2`) at the pull-sync boundary. Accepted items SHALL be persisted such that `5001`, `5020`, and `5002` authorizations for the same `ProId` can coexist without overwriting or deleting one another. Other `productCode` values SHALL be skipped with a warning log.

#### Scenario: Urban V2 product code 5002 accepted alongside 5001

- **WHEN** pull sync receives both a `productCode = 5001` item and a `productCode = 5002` item for the same `proId`
- **THEN** the sync SHALL persist `5001` fields on `GovProject` (`MachineCode`, `AuthEndTime`)
- **AND** SHALL persist `5002` slots into `GovProjectMachineSlot` and V2 expiry into `GovProject.V2AuthEndTime` without overwriting `5001` fields

#### Scenario: Unsupported product code is skipped

- **WHEN** pull sync receives a catalog item with `productCode` not in `{5001, 5020, 5002}`
- **THEN** the sync SHALL NOT insert or update a project authorization for that item
- **AND** SHALL log a warning including `proId` and the unexpected `productCode`

## ADDED Requirements

### Requirement: Pull sync reconciles 5002 slot bindings and SiteName updates

When UrbanManagement pull sync processes a `ProductCode = 5002` catalog item, it SHALL synchronize `GovProjectMachineSlot` rows for that `ProId` from the catalog `slots` array (including updated `SiteName` values and empty/null `MachineCode` slots) and update `GovProject.V2AuthEndTime` without modifying `GovProject.MachineCode` or `GovProject.AuthEndTime` belonging to `5001`.

#### Scenario: BasePlatform SiteName update propagates on pull sync

- **WHEN** a `5002` slot's `SiteName` is updated in BasePlatform from `"场地1"` to `"西门地磅"`
- **AND** UrbanManagement runs its periodic catalog pull
- **THEN** `GovProjectMachineSlot.SiteName` for `(ProId, Slot=1)` SHALL be updated to `"西门地磅"`
- **AND** previously persisted weighing and passage records SHALL keep their historical `SiteName` snapshot unchanged
