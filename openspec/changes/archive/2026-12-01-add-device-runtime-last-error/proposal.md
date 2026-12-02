# Change: Add Runtime Device Last-Error Tracking and Admin Display

## Why

Field operators troubleshooting peripheral failures (cameras, LPR devices, GateIO) currently see only online/offline status or generic probe text in the Admin console, without knowing the last concrete error message, error code, or when it occurred. Storing last-error fields inside SQLite device configuration (`SettingsEntity`) would introduce SQLite write-lock contention, risk lost-update conflicts with settings edits, and cause `ConfigHash` churn on every transient fault.

Keeping per-device last-error state in a bounded in-memory runtime store on the client and transporting it through the existing SignalR device-status + heartbeat channel avoids all SQLite write burden while giving operators immediate visibility in the Admin UI.

## What Changes

- **MaterialClient (`repos/MaterialClient`)**:
  - Add a bounded in-memory runtime error store (`IDeviceRuntimeErrorStore` / `DeviceRuntimeErrorStore`) keyed by `(DeviceType, EndpointKey)` with overwrite-only semantics (1 latest record per configured endpoint, hard cap of 100 entries, stale-key pruning on probe).
  - Add pure normalization/truncation (`DeviceRuntimeError.Create(...)`): `LastError` trimmed and single-line truncated to at most 256 characters, optional `LastErrorCode` trimmed and truncated to at most 64 characters, `LastErrorAt` recorded in local time (`DateTime`, non-UTC).
  - Extend `DeviceEndpointHealthItem` (serialized into `DeviceStatusMessage.AdditionalData`) with optional `LastError`, `LastErrorCode`, and `LastErrorAt` fields so errors automatically flow via both immediate SignalR status push and periodic `ClientHeartbeatPayload.Devices` heartbeats without writing to `SettingsEntity` or changing `ConfigHash`.
  - Wire `DeviceHealthProbeService` to record runtime errors on probe failure and attach the latest runtime error metadata to probed endpoints.
- **UrbanManagement (`repos/UrbanManagement`)**:
  - Extend `DeviceHealthDetailItem` and `ProjectLprItemDto` to parse and expose `lastError`, `lastErrorCode`, and `lastErrorAt`.
  - Enrich `GetClientConfigSnapshotAsync` output (`ClientConfigSnapshotOutputDto`) by stitching runtime per-endpoint health/error data from existing Redis `DeviceStatusCacheItem` without mutating the cached config snapshot or `ConfigHash`.
  - Update Admin Vue UI (`ClientConfigDialog.vue` and `ProjectListView.vue`) to display runtime last-error code, message, and local occurrence time alongside camera/LPR rows.

## Capabilities

### Modified Capabilities
- `device-health-polling`: Extend structured per-endpoint health items with bounded runtime `lastError` (<= 256 chars), optional `lastErrorCode` (<= 64 chars), and local-time `lastErrorAt`, tracked in bounded memory and transported via existing SignalR status + heartbeat payloads.
- `admin-client-config-readonly`: Stitch runtime per-endpoint last-error metadata from Redis device status cache onto the read-only client configuration response and display it in the Admin read-only configuration dialog without storing errors in configuration snapshots.

## Impact

- **MaterialClient**: `DeviceHealthSnapshot.cs`, new `DeviceRuntimeErrorStore.cs`, `DeviceHealthProbeService.cs`, and unit tests. Zero SQLite schema changes and zero SQLite writes on peripheral errors.
- **UrbanManagement**: `DeviceHealthDetailDtos.cs`, `ProjectIpcStatusSummaryDtos.cs`, `ClientConfigSnapshotDtos.cs`, `DeviceStatusService.cs`, `ClientConfigDialog.vue`, `ProjectListView.vue`, `clientOta.ts`, `projects.ts`. Backward-compatible with existing 1.0/2.0 clients that omit the new optional JSON fields.
