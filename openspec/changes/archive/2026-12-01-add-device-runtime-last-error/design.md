# Design: Runtime Device Last-Error Tracking

## Context

- `MaterialClient` stores device configuration in SQLite `SettingsEntity` (single-row JSON aggregate) and periodically probes peripheral health via `DeviceHealthProbeService`, publishing `DeviceStatusChangedEventData` to `DeviceStatusEventHandler`.
- `DeviceStatusEventHandler` already caches the latest `DeviceStatusChangedEventData` per `DeviceType` in memory, pushes changes over SignalR `UploadStatusAsync` (with deduplication and 1s throttle), and exposes `GetLatestDeviceSnapshots()` for `ClientHeartbeatPayload.Devices`.
- `UrbanManagement` caches `DeviceStatusMessage` per `(ProId, ClientId, DeviceType)` in Redis (`DeviceStatusCacheItem`) and parses `AdditionalData` JSON via `DeviceHealthDetailParser.TryParse`.

## Goals / Non-Goals

### Goals
- Record per-endpoint `LastError` (max 256 chars, silent truncation), optional `LastErrorCode` (max 64 chars, silent truncation), and `LastErrorAt` (local `DateTime`, non-UTC) in bounded process memory on the client.
- Guarantee constant memory usage (no unbounded history growth, overwrite-only per endpoint, stale-key pruning, hard cap).
- Transport error metadata through existing `DeviceEndpointHealthItem` (`AdditionalData` JSON) on both immediate SignalR status updates and periodic heartbeats.
- Display runtime last-error info in Admin Vue `ClientConfigDialog.vue` (camera & LPR tabs) and `ProjectListView.vue` (LPR status details) without polluting `SettingsEntity` or `ClientConfigSnapshotDto.ConfigHash`.

### Non-Goals
- Persisting device error history to SQLite or SQL Server.
- Adding a new SignalR Hub method or separate heartbeat/polling channel.
- Changing `ClientConfigSnapshotPayload` or `ConfigHash` computation.

## Decisions

### 1. Bounded Runtime Error Store (`MaterialClient`)
- Introduce `DeviceRuntimeError` (immutable `record` with `LastError`, `LastErrorCode`, `LastErrorAt`) and `DeviceRuntimeError.Create(string? message, string? errorCode, DateTime? occurredAt = null)` as a type-owned factory:
  - Normalizes `message`: `Trim()`, replaces `\r` / `\n` with a single space; if length > 256, silently truncates to `text[..253] + "..."` (length <= 256).
  - Normalizes `errorCode`: `Trim()`; empty -> `null`; if length > 64, silently truncates to `code[..64]`.
  - Sets `LastErrorAt`: `occurredAt ?? DateTime.Now` (explicitly local time, non-UTC).
- Introduce `IDeviceRuntimeErrorStore : ISingletonDependency` / `DeviceRuntimeErrorStore` backed by `ConcurrentDictionary<DeviceRuntimeErrorKey, DeviceRuntimeError>`:
  - `DeviceRuntimeErrorKey(string DeviceType, string EndpointKey)` (case-insensitive normalization).
  - `RecordError(string deviceType, string endpointKey, string? message, string? errorCode = null, DateTime? occurredAt = null)`: overwrites existing entry; if count exceeds `MaxEntries` (100), evicts oldest entry by `LastErrorAt`.
  - `TryGetError(string deviceType, string endpointKey)`: returns `DeviceRuntimeError?`.
  - `PruneDeviceType(string deviceType, IReadOnlyCollection<string> activeEndpointKeys)`: removes keys for `deviceType` no longer in active configuration.

### 2. Transport via Existing `DeviceEndpointHealthItem`
- Extend `DeviceEndpointHealthItem`:
  ```csharp
  public sealed record DeviceEndpointHealthItem(
      string Name,
      string Endpoint,
      bool IsOnline,
      string? Detail = null,
      string? LastError = null,
      string? LastErrorCode = null,
      DateTime? LastErrorAt = null);
  ```
- `DeviceHealthSnapshotFormatter.SerializerOptions` already uses `DefaultIgnoreCondition = JsonIgnoreCondition.WhenWritingNull` and camelCase naming, so legacy/healthy items with no error add zero JSON overhead.
- In `DeviceHealthProbeService`:
  - On failed probe, call `_runtimeErrorStore.RecordError(...)` with a concise error code (e.g., `CAMERA_CONFIG_INVALID`, `CAMERA_OFFLINE`, `CAMERA_PROBE_EXCEPTION`, `LPR_OFFLINE`, `GATE_SERVICE_STOPPED`, `GATE_DEGRADED`, `GATE_LPR_OFFLINE`) and message, then populate `LastError` / `LastErrorCode` / `LastErrorAt`.
  - On healthy probe (`IsOnline == true`), read `_runtimeErrorStore.TryGetError(...)` so previously recorded last-error + local timestamp remain visible alongside `IsOnline = true` (operators can tell "online now, last fault at HH:mm:ss").
  - After probing each device group, call `_runtimeErrorStore.PruneDeviceType(...)` with active endpoint keys.

### 3. Server Parsing & Read-Only Config View Stitching (`UrbanManagement`)
- Extend `DeviceHealthDetailItem` in `DeviceHealthDetailDtos.cs` with `LastError`, `LastErrorCode`, `LastErrorAt` (`DateTime?`).
- Extend `ProjectLprItemDto` in `ProjectIpcStatusSummaryDtos.cs` with `LastError`, `LastErrorCode`, `LastErrorAt`.
- Add `ClientDeviceRuntimeStatusDto(string DeviceType, string Name, string Endpoint, bool IsOnline, string? Detail, string? LastError, string? LastErrorCode, DateTime? LastErrorAt)` and include `IReadOnlyList<ClientDeviceRuntimeStatusDto>? DeviceStatuses = null` on `ClientConfigSnapshotOutputDto`.
- In `DeviceStatusService.GetClientConfigSnapshotAsync`: when a snapshot is found and `cached.ProId` is present, read the existing Redis `DeviceStatusCacheItem` for `cached.ProId`, filter messages matching `cached.ClientId`, parse `AdditionalData` via `DeviceHealthDetailParser.TryParse`, and return the flattened `DeviceStatuses` list.
- Admin Vue `ClientConfigDialog.vue` matches each Camera / LPR config row against `deviceStatuses` by `deviceType` + (`endpoint` / `ip` / `name`) to render a read-only「最后错误」column; `ProjectListView.vue` displays `lastErrorCode` / `lastError` / `lastErrorAt` in LPR details when present.

## Risks / Trade-offs
- Runtime errors reset when `MaterialClient` restarts (intentional trade-off to avoid SQLite write amplification and stale pre-restart errors).
- `LastErrorAt` uses local machine time per user requirement; Admin UI formats it directly without applying an extra UTC-to-local shift when no timezone offset is present.
