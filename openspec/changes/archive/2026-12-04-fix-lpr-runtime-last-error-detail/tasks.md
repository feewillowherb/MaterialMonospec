# Tasks: fix-lpr-runtime-last-error-detail

Git workflow: **Mode A (Trunk-direct)** — branches named `fix-lpr-runtime-last-error-detail` in `MaterialMonospec` and `repos/MaterialClient`.

## 1. MaterialClient (`repos/MaterialClient`)

- [x] 1.1 Add `HikvisionErrorDescriptions` static helper (pure static, no DI) in `MaterialClient.Common/Services/Hikvision/` and reuse it from `HikvisionLprService.GetErrorDescription`.
- [x] 1.2 Add `DeviceOnlineProbeResult` record with `Online()`, `Offline(...)`, and `FromHikvisionFailure(...)` static factories in `MaterialClient.Common/Models/DeviceHealthSnapshot.cs`.
- [x] 1.3 Add `ProbeOnline(LicensePlateRecognitionConfig)` to `IHikvisionLprService` / `HikvisionLprService` (delegating `IsOnline` to `ProbeOnline(...).IsOnline`) and update `MockHikvisionLprService`.
- [x] 1.4 Add `ProbeOnline(HikvisionDeviceConfig)` to `IHikvisionService` / `HikvisionService` (delegating `IsOnline` to `ProbeOnline(...).IsOnline`).
- [x] 1.5 Extend `LprOnlineStatusItem` with optional `ErrorCode` / `ErrorMessage` and `FromProbeResult(...)`, and add `ProbeOnline(...)` with per-device exception isolation to `ILprDeviceOnlineStatusService` / `LprDeviceOnlineStatusService`.
- [x] 1.6 Update `DeviceHealthProbeService` LPR and Camera offline branches to record concrete `ErrorCode` / `ErrorMessage` into `IDeviceRuntimeErrorStore` and `DeviceEndpointHealthItem.Detail`, falling back to `LPR_OFFLINE` / `车牌识别设备离线` and `CAMERA_OFFLINE` / `摄像头离线或登录失败` when absent.

## 2. Tests & Verification

- [x] 2.1 Add unit tests covering `DeviceOnlineProbeResult.FromHikvisionFailure`, `HikvisionLprService.ProbeOnline`, `LprDeviceOnlineStatusService.GetOnlineStatuses`, and `DeviceHealthProbeService.ProbeAllAsync` (Hikvision `ErrorCode=1` propagation, fallback to `LPR_OFFLINE` / `CAMERA_OFFLINE`, invalid port / exception isolation, and persistence of last error after recovery).
- [x] 2.2 Run `dotnet test` for `MaterialClient.Common.Tests` and `dotnet build` verification.
- [x] 2.3 Run `openspec validate fix-lpr-runtime-last-error-detail --strict` and `scripts/validate-agents-implementation.ps1`.
