## 1. Admin Filter Cache, Handoff & Reactive Search (`repos/UrbanManagement/src/UrbanManagement.Admin/client`)

- [x] 1.1 Create `src/composables/usePageFilterCache.ts` with namespaced `sessionStorage` read/write/clear (`um-admin:filter:v1:<key>`) and one-shot `history.state.filterHandoff` reader helper
- [x] 1.2 Update `src/composables/useAdaptivePagination.ts` to remove `router.replace({ query })` and delegate page persistence to the view callback
- [x] 1.3 Refactor `ProjectListView.vue` to use `sessionStorage` cache (keyed by `projects-${productCode}`), `history.state` drill-down navigation (`goWeighing`, `goLogs`, `goIpcLogs`, `goIpcUpdates`), and debounced cache persistence on reactive `keyword`
- [x] 1.4 Refactor `WeighingRecordView.vue`, `WeighingApprovalView.vue`, `PassageListView.vue`, and `RecycleWeighingView.vue` to use `sessionStorage` cache, `history.state` handoff (`proName`), and 300ms debounced reactive plate search (immediate on Enter/clear)
- [x] 1.5 Refactor `ClientLogsView.vue` and `ClientUpdatesView.vue` to use `sessionStorage` cache and `history.state` handoff (`clientId` / `q`) instead of URL query

## 2. Recycle Filter Cache & Reactive Search (`repos/UrbanManagement/src/UrbanManagement.Recycle/client`)

- [x] 2.1 Create `src/composables/usePageFilterCache.ts` with namespaced `sessionStorage` read/write/clear (`um-recycle:filter:v1:<key>`)
- [x] 2.2 Refactor PC `Vehicles.vue`, `Transports.vue`, and `Contracts.vue` to remove `draft`/`applied` split, add reactive filtering (immediate on dropdown/date/clear, 250ms debounced on text inputs, immediate on Enter/搜索), and persist filters + pagination in `sessionStorage`
- [x] 2.3 Refactor Mobile `MobilePending.vue`, `MobileTransports.vue`, and `MobileVehicles.vue` to persist search text and chip selections in `sessionStorage`

## 3. Verification

- [x] 3.1 Run `openspec validate refactor-web-filter-cache-and-reactive-search --strict`
- [x] 3.2 Run TypeScript check and Vite production build for `UrbanManagement.Admin/client`
- [x] 3.3 Run Vite production build for `UrbanManagement.Recycle/client`
