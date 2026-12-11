## Why

Production logs from SolidWaste (`MaterialClient.SolidWaste-20261207.log`) showed all 4 Hikvision monitoring cameras (`192.168.6.2`–`.5`) simultaneously suffering intermittent `NET_DVR_Login_V40` failures (`ErrorCode=1`, username/password error) and escalating within two weighing cycles (`10:33` and `10:37`) into simultaneous account lockout (`ErrorCode=153`, `NET_ERR_USERNAME_LOCKED`), leaving subsequent weighing records without photos.

Code inspection in `repos/MaterialClient` identified four interacting defects:
1. **P/Invoke struct layout mismatch & buffer overflow**: `HikvisionSdk.NET_DVR_DEVICEINFO_V30` / `NET_DVR_DEVICEINFO_V40` (~112 bytes vs. ~340+ bytes expected by HCNetSDK V6.1.9.48) and `NET_DVR_USER_LOGIN_INFO` (missing `byRes3[119]` tail) cause native buffer overflow and uninitialized tail reads on every `NET_DVR_Login_V40` call, triggering intermittent `ErrorCode=1`. Duplicate broken struct definitions also remain in `HikvisionService.cs` (`NET_DVR`).
2. **Unconditional auth-failure retry storm ("4x login punch")**: On `ErrorCode=1` or `153`, `CaptureJpegFromStreamBatchAsync` immediately retries login via device-side JPEG fallback (+1), triggers HCNetSDK soft reset, and retries both mainstream (+1) and fallback (+1) — 4 failed logins per camera per weighing cycle — rapidly hitting Hikvision's illegal-login lock threshold and preventing automatic unlock.
3. **Forced post-capture logout churn**: `CaptureJpegFromStreamBatchOnceAsync` and `CaptureJpegBatchInternalAsync` unconditionally call `LogoutAndClearCache` in `finally` even after successful captures, defeating `HikvisionLoginSessionStore` session reuse and multiplying `NET_DVR_Login_V40` invocations.
4. **Spurious LPR listen rebuild (`ErrorCode=72`)**: `HikvisionLprService` unconditionally subscribes to `SdkReinitialized` and calls `NET_DVR_StartListen_V30` on `SystemSettings.Urls` after any monitoring soft-reset, even when Hikvision LPR listen was never started (`_listenHandle == -1`, e.g., sites using Vzvision LPR on the same local port `9960`), producing repeated `NET_DVR_BINDSOCKET_ERROR (72)` errors.

## What Changes

- **Fix HCNetSDK login P/Invoke structs (`HikvisionSdk.cs`) and remove duplicate definitions (`HikvisionService.cs`)**: Align `NET_DVR_USER_LOGIN_INFO`, `NET_DVR_DEVICEINFO_V30`, and `NET_DVR_DEVICEINFO_V40` with HCNetSDK V6.1.9.48 native ABI (including `byRes3[119]`, `NET_DVR_DEVICEINFO_V30` 80-byte byte-typed fields, and `NET_DVR_DEVICEINFO_V40` `byRes2` full buffer). Ensure `deviceInfo` arrays are properly sized before `NET_DVR_Login_V40`.
- **Auth/lockout fast-fail and device-key cooldown**: Classify auth/lockout errors (`1`, `13`, `18`, `153`) via pure static helper on `HikvisionErrorDescriptions` / `HikvisionAuthErrorPolicy` (no new DI service):
  - Skip mainstream-to-fallback device-side JPEG retry when mainstream fails with an auth/lockout error.
  - Skip HCNetSDK soft-reset + batch retry when all batch failures are auth/lockout errors.
  - Apply a per-device-key login cooldown (default 5 minutes, or `dwSurplusLockTime` when available) in `HikvisionLoginSessionStore` upon `ErrorCode=153` or `18` so locked accounts stop being spammed and can auto-unlock.
  - Add Chinese descriptions for `ErrorCode=72` (绑定套接字失败) and `ErrorCode=153` (用户被锁定) in `HikvisionErrorDescriptions`.
- **Reuse healthy monitoring sessions**: Remove unconditional `LogoutAndClearCache` on successful batch captures in `HikvisionService`; only invalidate a cached session when capture fails with a non-auth/session/transport error (e.g., preview/capture failure on a stale handle) so `HikvisionLoginSessionStore` actually reuses long-lived sessions.
- **Guard LPR listen rebuild after soft-reset**: In `HikvisionLprService`, record whether a valid listen handle (`_listenHandle >= 0`) was active prior to `OnSessionsClearedForSdkReset`; only invoke `StartAsync()` in `OnSdkReinitialized` if listen was active before the reset.

## Capabilities

### New Capabilities

- (None — all changes refine existing Hikvision session lifecycle and mainstream fallback capabilities.)

### Modified Capabilities

- `hikvision-session-lifecycle`:
  - Enforce HCNetSDK V6.1.9.48 P/Invoke struct layout fidelity for `NET_DVR_USER_LOGIN_INFO`, `NET_DVR_DEVICEINFO_V30`, and `NET_DVR_DEVICEINFO_V40`.
  - Reuse healthy login sessions across monitoring captures instead of unconditionally logging out in `finally`; invalidate only on stale/failed session errors.
  - Suppress SDK soft-reset + batch retry when failures are auth/lockout errors (`1`, `13`, `18`, `153`), and apply per-device-key lockout cooldown on `153` / `18`.
  - Rebuild LPR `StartListen` after soft-reset only when LPR listen was active prior to the reset.
  - Map `ErrorCode=72` and `ErrorCode=153` in `HikvisionErrorDescriptions`.
- `mainstream-capture-fallback`:
  - Suppress device-side JPEG fallback when mainstream capture fails due to login authentication or account lockout (`1`, `13`, `18`, `153`).

## Impact

- **Affected repository**: `repos/MaterialClient` only (Mode A — Trunk-direct, single change branch `fix-hikvision-login-lockout-and-pinvoke`).
- **Affected files**:
  - `src/MaterialClient.Common/Services/Hikvision/HikvisionSdk.cs`
  - `src/MaterialClient.Common/Services/Hikvision/HikvisionLoginSessionStore.cs`
  - `src/MaterialClient.Common/Services/Hikvision/HikvisionService.cs`
  - `src/MaterialClient.Common/Services/Hikvision/HikvisionLprService.cs`
  - `src/MaterialClient.Common/Services/Hikvision/HikvisionErrorDescriptions.cs`
  - `tests/MaterialClient.Common.Tests/Services/Hikvision/*` (unit tests for struct layout sizes, auth fast-fail, lockout cooldown, session reuse, and LPR rebuild guard)
- **Behavioral impact**: Monitoring cameras stop churning TCP logins on every weighing cycle, will not be pushed into 30-minute lockout by retry storms, and Vzvision-LPR sites will no longer emit `ErrorCode=72` during monitoring soft-resets.
