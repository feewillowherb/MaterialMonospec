## 1. MaterialClient (`repos/MaterialClient`)

- [x] 1.1 Add `DeviceRuntimeError` record with type-owned `Create(...)` normalization (256-char silent truncation for `LastError`, 64-char silent truncation for optional `LastErrorCode`, local `DateTime` for `LastErrorAt`) and bounded `IDeviceRuntimeErrorStore` / `DeviceRuntimeErrorStore` (overwrite-only per endpoint, max 100 entries, `PruneDeviceType`)
- [x] 1.2 Extend `DeviceEndpointHealthItem` in `DeviceHealthSnapshot.cs` with optional `LastError`, `LastErrorCode`, and `LastErrorAt` fields
- [x] 1.3 Wire `DeviceHealthProbeService` to record runtime errors on Camera/LPR/GateIo probe failures, attach runtime error metadata to health items, and prune stale endpoints
- [x] 1.4 Add unit tests covering 256/64 silent truncation, local-time `LastErrorAt`, bounded capacity eviction, stale endpoint pruning, and JSON serialization in `DeviceHealthSnapshotFormatter`

## 2. UrbanManagement (`repos/UrbanManagement`)

- [x] 2.1 Extend `DeviceHealthDetailItem` (`DeviceHealthDetailDtos.cs`) and `ProjectLprItemDto` / `ProjectIpcStatusAggregator` (`ProjectIpcStatusSummaryDtos.cs`) to parse and surface `lastError`, `lastErrorCode`, and `lastErrorAt`
- [x] 2.2 Add `ClientDeviceRuntimeStatusDto` to `ClientConfigSnapshotOutputDto` and stitch Redis `DeviceStatusCacheItem` entries in `DeviceStatusService.GetClientConfigSnapshotAsync` without altering `ClientConfigSnapshotDto` or `ConfigHash`
- [x] 2.3 Update Admin Vue `clientOta.ts`, `projects.ts`, `ClientConfigDialog.vue`, and `ProjectListView.vue` to render runtime `lastErrorCode`, `lastError`, and `lastErrorAt`
- [x] 2.4 Build `UrbanManagement.Realtime`, `UrbanManagement.Admin`, and Admin Vue frontend (`vite build`) and verify zero errors
