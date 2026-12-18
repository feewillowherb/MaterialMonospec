# recycle-web-filter-cache Specification

## Purpose
TBD - created by archiving change refactor-web-filter-cache-and-reactive-search. Update Purpose after archive.
## Requirements
### Requirement: Recycle PC list views persist filters and pagination in sessionStorage

`UrbanManagement.Recycle` PC list views (`Vehicles.vue`, `Transports.vue`, `Contracts.vue`) SHALL persist their active filter values, current page, and page size in `sessionStorage` under namespaced per-view keys (`um-recycle:filter:v1:<pageKey>`) without writing query parameters to the URL. Reloading the browser or switching between top shell tabs SHALL restore the view's cached filters and pagination. Clicking `重置` SHALL clear that view's `sessionStorage` entry and restore default filters.

#### Scenario: Switching top tabs or reloading preserves Recycle PC filters

- **WHEN** a user filters `运输清单`, `车辆管理`, or `合同管理`, switches to another tab or reloads the page, and returns
- **THEN** the view SHALL restore the previously active filters, page number, and page size from `sessionStorage`
- **AND** the URL SHALL remain clean without filter query parameters

#### Scenario: Resetting Recycle PC filters clears cached state

- **WHEN** a user clicks `重置` on a Recycle PC list view
- **THEN** the view SHALL restore default filter values, reset pagination to page 1, and clear its `sessionStorage` entry

### Requirement: Recycle PC list views provide reactive search

`UrbanManagement.Recycle` PC list views (`Vehicles.vue`, `Transports.vue`, `Contracts.vue`) SHALL filter results reactively without requiring the user to click `搜索` after each change. Changing any dropdown or date range SHALL update the filtered list and reset pagination to page 1 immediately; typing in a text filter input SHALL update the filtered list after a short debounce (250ms, or immediately on Enter, clear, or clicking `搜索`).

#### Scenario: Selecting a dropdown or typing a filter updates Recycle PC results automatically

- **WHEN** a user selects a contract, company, material, status, or date range on a Recycle PC list view
- **THEN** the table SHALL immediately filter to matching rows and reset to page 1
- **WHEN** a user types into a text search input (such as plate number, carrier, contract number, producer, or buyer)
- **THEN** the table SHALL automatically filter to matching rows after the debounce interval without requiring a click on `搜索`

### Requirement: Recycle mobile list views persist search and filter chips in sessionStorage

`UrbanManagement.Recycle` mobile list views (`/m/pending`, `/m/transports`, `/m/vehicles`) SHALL retain their existing immediate reactive search and chip filtering while persisting each view's active search text and selected filter/sort chip in `sessionStorage` under `um-recycle:filter:v1:<pageKey>`. Navigating to a detail or unload page and returning, or reloading the page, SHALL restore the active mobile search and chip selection.

#### Scenario: Returning from mobile detail or unload preserves list filters

- **WHEN** a user enters a plate search or selects a filter/sort chip on `/m/pending`, `/m/transports`, or `/m/vehicles`, opens a detail or unload page, and returns
- **THEN** the mobile list view SHALL restore the previous search text and chip selection from `sessionStorage`

