# Change: Propagate Concrete Hikvision Probe Errors to Runtime Last-Error Tracking

## Why

When a Hikvision LPR device (or Hikvision camera) fails online probing in `MaterialClient` — for example, `NET_DVR_Login_V40` failing with `ErrorCode=1` (`Login failed ErrorCode=1`, i.e., wrong username or password) — `HikvisionLprService.IsOnline` and `HikvisionService.IsOnline` log the error locally and return only `bool false`.

Because neither `IHikvisionLprService`, `ILprDeviceOnlineStatusService` (`LprOnlineStatusItem`), nor `IHikvisionService` propagates the failure code or message to `DeviceHealthProbeService`, `DeviceHealthProbeService` hardcodes generic offline errors (`LPR_OFFLINE` / `车牌识别设备离线` and `CAMERA_OFFLINE` / `摄像头离线或登录失败`) into `IDeviceRuntimeErrorStore` and `DeviceEndpointHealthItem`. Consequently, operators viewing the UrbanManagement Admin console (`ClientConfigDialog.vue` and `ProjectListView.vue`) only see `[LPR_OFFLINE] 车牌识别设备离线` instead of the actionable SDK error (`[HIK_1] 用户名或密码错误 (Login failed ErrorCode=1)`).

## What Changes

- **MaterialClient (`repos/MaterialClient`)**:
  - Add an immutable `DeviceOnlineProbeResult` record (with type-owned static factories `Online()`, `Offline(...)`, and `FromHikvisionFailure(...)`) plus a pure static `HikvisionErrorDescriptions` helper (no DI) as the single source of truth for HCNetSDK error code descriptions.
  - Extend `IHikvisionLprService` and `IHikvisionService` with `ProbeOnline(...)` returning `DeviceOnlineProbeResult` while keeping existing `bool IsOnline(...)` methods delegating to `ProbeOnline(...).IsOnline` for full backward compatibility.
  - Extend `LprOnlineStatusItem` with optional `ErrorCode` and `ErrorMessage` properties and add `ProbeOnline(...)` to `ILprDeviceOnlineStatusService` so `GetOnlineStatuses(...)` carries concrete failure details (and catches per-device probe exceptions without aborting sibling devices).
  - Update `DeviceHealthProbeService` to record and report concrete `ErrorCode` / `ErrorMessage` from probe results on both `IDeviceRuntimeErrorStore` and `DeviceEndpointHealthItem.Detail`, falling back to `LPR_OFFLINE` / `车牌识别设备离线` (and `CAMERA_OFFLINE` / `摄像头离线或登录失败`) only when no concrete detail is provided.
  - Add unit tests verifying end-to-end propagation of `ErrorCode=1` (`HIK_1`) and fallback behavior for non-Hikvision / unspecified offline results.
- **UrbanManagement (`repos/UrbanManagement`)**:
  - No code changes required; `DeviceHealthDetailParser`, `ClientConfigDialog.vue`, and `ProjectListView.vue` already render dynamic `detail`, `lastError`, `lastErrorCode`, and `lastErrorAt`.

## Capabilities

### Modified Capabilities
- `device-health-polling`: Propagate concrete Hikvision LPR and camera probe/login failure codes and descriptions into bounded runtime last-error tracking and structured health items, while preserving generic offline fallbacks when no concrete error detail is available.

## Impact

- **MaterialClient**:
  - New/updated types: `DeviceOnlineProbeResult`, `HikvisionErrorDescriptions`, `IHikvisionLprService` / `HikvisionLprService`, `IHikvisionService` / `HikvisionService`, `LprOnlineStatusItem` / `ILprDeviceOnlineStatusService` / `LprDeviceOnlineStatusService`, `DeviceHealthProbeService`, `MockHikvisionLprService`, and unit tests.
  - Zero SQLite schema changes, zero new DI registrations, and full backward compatibility with existing `IsOnline(...)` callers.
- **UrbanManagement**: Zero changes; Admin UI immediately displays the concrete `HIK_<code >` code and reason in both「最后错误」and LPR status views.
