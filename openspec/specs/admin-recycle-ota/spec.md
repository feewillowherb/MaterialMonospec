# admin-recycle-ota Specification

## Purpose
TBD - created by archiving change add-admin-recycle-ota-management. Update Purpose after archive.
## Requirements
### Requirement: Admin OTA catalog resolves package feeds by product code

`GET /api/admin/client-ota/catalog` SHALL accept an optional `productCode` query parameter (defaulting to `5001`). Product code `5001` SHALL resolve to `/updates/urban` (`MaterialClient.Urban`) and product code `5020` SHALL resolve to `/updates/recycle` (`MaterialClient.Recycle`). Unsupported product codes SHALL return `isAvailable = false` with an error message.

#### Scenario: Query Recycle OTA catalog

- **WHEN** Admin requests `GET /api/admin/client-ota/catalog?productCode=5020`
- **THEN** the catalog service SHALL fetch `/updates/recycle/releases.win.json`
- **AND** SHALL resolve setup downloads under `/updates/recycle/` using `MaterialClient.Recycle` file names

#### Scenario: Default query preserves Urban catalog

- **WHEN** Admin requests `GET /api/admin/client-ota/catalog` without `productCode`
- **THEN** the catalog service SHALL fetch `/updates/urban/releases.win.json`

### Requirement: OTA trigger rejects cross-product mismatches

`ClientOtaAppService.TriggerUpdateAsync` SHALL reject triggering an update when `ExpectedProductCode` does not match the online client's `ProductCode`, or when `FeedUrlOverride` explicitly targets another product's feed path (`/updates/urban` for `5020` or `/updates/recycle` for `5001`).

#### Scenario: Mismatched expected product code is rejected

- **WHEN** an online client is registered with `ProductCode = 5020` and `TriggerUpdateAsync` is called with `ExpectedProductCode = 5001`
- **THEN** the service SHALL return `Accepted = false`
- **AND** SHALL NOT dispatch `ReceiveOtaTriggerCommand`

#### Scenario: Cross-product feed override is rejected

- **WHEN** an online client is registered with `ProductCode = 5020` and `TriggerUpdateAsync` is called with `FeedUrlOverride = "http://host/updates/urban"`
- **THEN** the service SHALL return `Accepted = false`
- **AND** SHALL NOT dispatch `ReceiveOtaTriggerCommand`

### Requirement: Admin updates page separates Urban and Recycle by product tab

`ClientUpdatesView.vue` SHALL provide product tabs for Urban (`5001`) and Recycle (`5020`). Switching tabs SHALL load the selected product's OTA catalog, filter the online client table to matching `productCode` entries, and pass `expectedProductCode` when triggering an update.

#### Scenario: Switching to Recycle tab isolates catalog and clients

- **WHEN** an operator selects the Recycle (`5020`) tab on the Client Updates page
- **THEN** the page SHALL request `/api/admin/client-ota/catalog?productCode=5020`
- **AND** the client table SHALL show only online clients whose `productCode` is `5020`

