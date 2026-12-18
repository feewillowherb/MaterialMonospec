## Why

`UrbanManagement.Admin` currently persists list filter and pagination state in URL query strings, producing noisy percent-encoded address bars and losing per-view filter state when switching sidebar menus. Meanwhile, `UrbanManagement.Recycle` has no page filter or pagination persistence at all on PC or mobile, and its PC views require manual "搜索" submission even for local filtering, creating an inconsistent user experience across the two web applications.

## What Changes

- Replace URL query filter synchronization across `UrbanManagement.Admin` views with a unified `sessionStorage`-backed page filter cache (`usePageFilterCache`), keeping address bars clean across refreshes, pagination, and menu switches.
- Switch Admin cross-page drill-down navigation (project list to weighing records, client logs, and client updates) from URL query parameters to one-shot Vue Router `history.state` handoff (with graceful fallback to `sessionStorage` and defaults).
- Add debounced reactive text search (250–300ms debounce, immediate on Enter and clear) to Admin server-paginated list views (`WeighingRecordView`, `WeighingApprovalView`, `PassageListView`, `RecycleWeighingView`) and debounced cache sync to `ProjectListView` and `ClientUpdatesView`.
- Introduce the same `usePageFilterCache` (`sessionStorage`) convention in `UrbanManagement.Recycle` PC (`Vehicles`, `Transports`, `Contracts`) and mobile (`/m/pending`, `/m/transports`, `/m/vehicles`) list views, and wrap mobile/PC list transitions appropriately so switching tabs or returning from detail pages preserves filter state.
- Upgrade `UrbanManagement.Recycle` PC list views from manual `draft`/`applied` submission to immediate reactive search on dropdown/date changes and debounced reactive search on text input changes, aligning search UX with Admin and Recycle mobile.

## Capabilities

### New Capabilities

- `recycle-web-filter-cache`: Session-scoped filter and pagination caching (`sessionStorage`) and reactive search behavior for `UrbanManagement.Recycle` PC and mobile list views.

### Modified Capabilities

- `admin-vue-workspace`: Replace URL query filter synchronization with `sessionStorage` page filter caching, use `history.state` for cross-page drill-down handoff, and provide debounced reactive search on Admin list views.

## Impact

- `repos/UrbanManagement/src/UrbanManagement.Admin/client/`: New `usePageFilterCache` composable, updates to `useAdaptivePagination` and all 7 list views (`ProjectListView`, `WeighingRecordView`, `WeighingApprovalView`, `PassageListView`, `RecycleWeighingView`, `ClientLogsView`, `ClientUpdatesView`).
- `repos/UrbanManagement/src/UrbanManagement.Recycle/client/`: New `usePageFilterCache` composable, updates to PC views (`Vehicles`, `Transports`, `Contracts`), mobile list views (`MobilePending`, `MobileTransports`, `MobileVehicles`), and `MobileShell` / `Shell` as needed.
- No backend API, database schema, or Gateway routing changes.
