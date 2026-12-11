## 0. Git Workflow (Mode A — Trunk-direct)

- [x] 0.1 Before editing code in `repos/MaterialClient`, create and switch to branch `fix-hikvision-login-lockout-and-pinvoke` from trunk (`origin/HEAD`).

## 1. Fix HCNetSDK Login P/Invoke Struct Layouts (`repos/MaterialClient`)

- [x] 1.1 Update `HikvisionSdk.NET_DVR_USER_LOGIN_INFO` in `src/MaterialClient.Common/Services/Hikvision/HikvisionSdk.cs` to include `byRes3` (`byte[119]`, total 416 bytes on x64) and provide a helper/factory ensuring fixed arrays are initialized.
- [x] 1.2 Update `HikvisionSdk.NET_DVR_DEVICEINFO_V30` (exact 80 bytes, byte-typed fields, no `dwSize`) and `HikvisionSdk.NET_DVR_DEVICEINFO_V40` (exact 344 bytes with full `byRes2` buffer and `Create()` factory initializing `sSerialNumber` and `byRes2`).
- [x] 1.3 Remove duplicate unused `NET_DVR_USER_LOGIN_INFO`, `NET_DVR_DEVICEINFO_V30`, `NET_DVR_DEVICEINFO_V40`, and `NET_DVR_Login_V40` declarations from the internal `NET_DVR` class in `src/MaterialClient.Common/Services/Hikvision/HikvisionService.cs`.
- [x] 1.4 Update `HikvisionLoginSessionStore.Login` in `src/MaterialClient.Common/Services/Hikvision/HikvisionLoginSessionStore.cs` to initialize `byRes3 = new byte[119]` and `NET_DVR_DEVICEINFO_V40.Create()` before calling `HikvisionSdk.NET_DVR_Login_V40`.

## 2. Error Classification & Per-Device Lockout Cooldown (`repos/MaterialClient`)

- [x] 2.1 In `src/MaterialClient.Common/Services/Hikvision/HikvisionErrorDescriptions.cs`, add `72 => "绑定套接字失败"` and `153 => "用户被锁定"`, plus static helpers `IsAuthOrLockoutError(uint errorCode)` (`1, 13, 18, 153`) and `IsLockoutError(uint errorCode)` (`18, 153`).
- [x] 2.2 In `HikvisionLoginSessionStore`, add per-device-key lockout cooldown tracking (`_lockoutUntilByKey`) using `deviceInfo.dwSurplusLockTime` (when `bySupportLock == 1 && dwSurplusLockTime > 0`, clamped to `[60s, 1800s]`) or default 5 minutes on `IsLockoutError`; short-circuit `Acquire` during active cooldown without calling `NET_DVR_Login_V40`; preserve active lockout cooldowns across `InvalidateAll()`.

## 3. Fast-Fail Auth Errors & Reuse Healthy Sessions (`repos/MaterialClient`)

- [x] 3.1 Propagate exact login `ErrorCode` from `HikvisionService.EnsureLogin` (via `out uint loginError`) into `CaptureJpegFromStream` and `CaptureJpegFromStreamBatchOnceAsync` so auth/lockout codes are never lost to subsequent SDK calls.
- [x] 3.2 In `HikvisionService.CaptureJpegFromStreamBatchOnceAsync`, skip `CaptureJpeg` fallback when `HikvisionErrorDescriptions.IsAuthOrLockoutError(result.HcNetSdkError)` is true, logging a warning.
- [x] 3.3 In `HikvisionService.CaptureJpegFromStreamBatchAsync`, skip `TrySoftResetSdkAsync()` and batch retry when all failed items have `IsAuthOrLockoutError(r.HcNetSdkError)`, logging a warning.
- [x] 3.4 In `HikvisionService.CaptureJpegFromStreamBatchOnceAsync` and `CaptureJpegBatchInternalAsync`, remove unconditional `LogoutAndClearCache` on success; invalidate the cached session only when capture fails after a successful login (or throws an exception).

## 4. Guard LPR Listen Rebuild on Soft-Reset (`repos/MaterialClient`)

- [x] 4.1 In `src/MaterialClient.Common/Services/Hikvision/HikvisionLprService.cs`, track `_wasListeningBeforeReset = _listenHandle >= 0` in `OnSessionsClearedForSdkReset` and skip calling `StartAsync()` in `OnSdkReinitialized` when `_wasListeningBeforeReset` is false.

## 5. Verification & Tests (`repos/MaterialClient`)

- [x] 5.1 Add unit tests asserting `Marshal.SizeOf` for `NET_DVR_USER_LOGIN_INFO` (416), `NET_DVR_DEVICEINFO_V30` (80), and `NET_DVR_DEVICEINFO_V40` (344), plus `HikvisionErrorDescriptions` (`72`, `153`, `IsAuthOrLockoutError`, `IsLockoutError`).
- [x] 5.2 Add unit tests for `HikvisionLoginSessionStore` lockout cooldown (suppresses login during cooldown, preserves across `InvalidateAll`, resumes after expiry).
- [x] 5.3 Add unit tests for `HikvisionService`: auth/lockout error skips fallback and skips soft-reset retry; healthy capture retains session; post-login failure invalidates session.
- [x] 5.4 Add unit tests for `HikvisionLprService`: soft-reset does not call `StartAsync` when `_listenHandle < 0`, and rebuilds when `_listenHandle >= 0`.
- [x] 5.5 Run `dotnet test` for `MaterialClient.Common.Tests` and verify all existing and new Hikvision tests pass. (Hardware live-camera verification on site remains required for full ICD L2/L3 delivery sign-off.)
