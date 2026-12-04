# urban-passage-um-list-ui Specification

## Purpose
TBD - created by archiving change update-urban-passage-um-list-photo-sync. Update Purpose after archive.
## Requirements
### Requirement: Passage list shows sync status badge and sync time

UrbanManagement Blazor pages「卡口进出」and「成品进出」SHALL display government sync status with the same badge styling and labels as the weighing list page, and SHALL display sync time.

#### Scenario: Sync columns on checkpoint list

- **WHEN** the operator opens `/checkpoint-passage` with one or more rows
- **THEN** each row MUST show a sync-status badge using labels 待同步 / 同步成功 / 同步失败 according to `SyncType`
- **AND** MUST show a 同步时间 cell formatted as `yyyy-MM-dd HH:mm:ss` when `SyncTime` is present, otherwise `-`

#### Scenario: Sync columns on finished-product list

- **WHEN** the operator opens `/finished-product-passage` with one or more rows
- **THEN** sync status badge and sync time MUST follow the same rules as the checkpoint list

### Requirement: Passage list view-photo action

Both Urban Admin passage list endpoints SHALL return up to two photo references per row in `previewPhotos`, using attachment metadata fetched in a batch for the current page. List queries SHALL avoid reading original image files and SHALL omit Base64 image fields.

#### Scenario: Page contains attached photos

- **WHEN** an operator loads or filters either passage list and a returned row has attached photos
- **THEN** the response includes up to two authenticated attachment URLs in `previewPhotos`
- **AND** the inline photo column loads the images by URL and supports the existing lightbox preview.

#### Scenario: Row has no attached photos

- **WHEN** a returned passage row has no attached photos
- **THEN** the response contains an empty `previewPhotos` list and the page shows the existing missing-photo placeholders.

### Requirement: Passage list actions coexist with reset sync

The passage list SHALL offer inline photo previews in the photo column and retain the existing sync reset control and behavior.

#### Scenario: A row is eligible for sync reset

- **WHEN** a passage row qualifies for sync reset
- **THEN** the action column shows the existing reset control and the photo column continues to show the row's photo previews or placeholders.

