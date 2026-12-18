## Context

`UrbanManagement.Admin` and `UrbanManagement.Recycle` are both Vue 3 + TypeScript + Element Plus SPAs under `repos/UrbanManagement/src/`. Currently:
- Admin writes filters/pagination to URL query strings (`router.replace({ query })`) and loses them when navigating between sidebar menus; text inputs on server-paginated tables only search on Enter or clicking "查询".
- Recycle PC keeps filters in component memory only (`draft`/`applied`), loses them on reload or top-tab switch, and requires clicking "搜索" for every change; Recycle mobile has instant reactive search but loses query/chip state on refresh or back navigation.

## Goals / Non-Goals

**Goals:**
- Establish one consistent 3-tier client caching convention across both Admin and Recycle:
  1. **Page filter & pagination state** → `sessionStorage` (tab-isolated, survives reload and route switches, cleared when tab closes, clean URLs).
  2. **UI preferences** (e.g., table column widths) → `localStorage` (unchanged).
  3. **Cross-page one-shot drill-down parameters** (Admin project → weighing / logs / updates) → Vue Router `history.state` (consumed once on mount, persisted into target page's `sessionStorage`, never exposed in URL query).
- Establish one consistent reactive search convention across both apps:
  - Discrete controls (selects, date pickers/shortcuts, segmented tabs, status toggles, clear buttons) trigger search/filter immediately and update `sessionStorage`.
  - Text inputs trigger search/filter after a 300ms debounce (Enter triggers immediately and cancels pending debounce; clear triggers immediately).
  - Server-paginated views retain request-sequence guards (`latestListRequest`) so stale responses never overwrite newer results.
  - Reset buttons clear the page's `sessionStorage` entry and restore default filters.

**Non-Goals:**
- No backend API changes, no new npm packages (no Pinia needed for a 40-line `sessionStorage` composable).
- No changes to `localStorage` column-width persistence (`useColumnWidths`) or Recycle's `recycle_view_mode` session toggle.
- No changes to page copy or business terminology (preserving Recycle Web demo UI copy constraints).

## Decisions

1. **Shared Composable Pattern (`usePageFilterCache`)**:
   - Both `UrbanManagement.Admin/client/src/composables/usePageFilterCache.ts` and `UrbanManagement.Recycle/client/src/composables/usePageFilterCache.ts` expose the same lightweight API:
     - `read<T>(defaults: T): T` — safely reads and merges JSON from `sessionStorage` under `<prefix>:filter:v1:<pageKey>` (prefixes: `um-admin` / `um-recycle`), ignoring corrupt JSON or storage errors.
     - `write<T>(state: T): void` — persists plain serializable state to `sessionStorage`.
     - `clear(): void` — removes the key on explicit reset.
   - Version segment `v1` ensures future schema changes can bump cleanly without stale reads.

2. **Admin Cross-Page Drill-Down via `history.state`**:
   - `ProjectListView` navigates via `router.push({ path, state: { filterHandoff: { ... } } })` instead of `query`.
   - Target views (`WeighingRecordView`, `RecycleWeighingView`, `ClientLogsView`, `ClientUpdatesView`) read `window.history.state?.filterHandoff` on mount, consume it (replacing state without `filterHandoff` via `window.history.replaceState` so browser reloads use `sessionStorage` rather than re-applying stale handoff), apply it over defaults, and persist into `sessionStorage`.
   - Initialization precedence: `history.state.filterHandoff` > `sessionStorage` > view defaults.

3. **Adaptive Pagination Integration in Admin**:
   - `useAdaptivePagination` stops calling `router.replace({ query })` when adjusting `currentPage` on viewport resize; instead it invokes `onChange(true)` so the view persists the updated page/mode to `sessionStorage` without touching the URL.

4. **Reactive Search & Debounce**:
   - Admin server-paginated views (`WeighingRecordView`, `WeighingApprovalView`, `PassageListView`, `RecycleWeighingView`):
     - Watch text input (`plateNumber`) with a 300ms debounce timer (cleared on Enter, Reset, and `onBeforeUnmount`) that resets `currentPage = 1`, persists to `sessionStorage`, and calls `loadRecords()` / `loadData()` / `loadList()`.
     - Keep explicit "查询" button as an immediate trigger (cancels pending debounce) and "重置" button to clear cache and reload.
   - Admin client-filtered views (`ProjectListView`, `ClientUpdatesView`):
     - Already reactive via `computed`; persist `keyword`, `statusFilter`, `abnormalOnly`, `currentPage`, `pageSizeMode` to `sessionStorage` (debounced 250ms for text input, immediate for discrete controls).
   - Recycle PC views (`Vehicles`, `Transports`, `Contracts`):
     - Remove the `draft` vs `applied` split so filters bind directly to reactive state backed by `sessionStorage`.
     - Discrete controls (selects, date range) filter immediately, reset `page = 1`, and persist to `sessionStorage`.
     - Text inputs debounce 250ms before updating the applied keyword / persisting (Enter applies immediately), keeping smooth typing on larger lists.
     - Keep the "搜索" and "重置" buttons in the toolbar for familiar affordance ("搜索" flushes any pending debounce immediately; "重置" clears `sessionStorage` and restores defaults).
   - Recycle Mobile views (`MobilePending`, `MobileTransports`, `MobileVehicles`):
     - Keep immediate reactive filtering (`computed`), and persist `query` and `filter`/`sort` chip selections to `sessionStorage` so navigating to detail/unload and returning (or refreshing) restores the user's filter state.

## Risks / Trade-offs

- **Loss of URL-shareable filtered links in Admin**: Trade-off explicitly accepted by the user to keep URLs clean and unify caching style across Admin and Recycle.
- **Same-component route transitions** (e.g., `/urban/projects` ↔ `/recycle/projects`, `/urban/checkpoint-passage` ↔ `/urban/finished-product-passage`): Each route uses a distinct cache key (`projects-5001`, `projects-5020`, `passage-checkpoint`, `passage-finished`) and reloads its own cached state when `props.productCode` or `props.source` changes.
- **Dynamic default dates** (e.g., "today" in `WeighingRecordView`, `WeighingApprovalView`, `RecycleWeighingView`, `Transports`): Cached in `sessionStorage`, which naturally clears when the browser tab closes, avoiding stale multi-day persisted dates.
