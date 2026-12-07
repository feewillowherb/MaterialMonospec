## Context

In `MaterialClient.SolidWaste`, 4 Hikvision monitoring cameras (`192.168.6.2`–`.5`) are captured sequentially via `HikvisionService.CaptureJpegFromStreamBatchAsync` when weight stabilizes, while LPR is handled by Vzvision on local port `9960`.

Production log analysis (`MaterialClient.SolidWaste-20261207.log`) exposed a cascading failure chain:
1. `HikvisionLoginSessionStore.Login` invokes `HikvisionSdk.NET_DVR_Login_V40` with undersized P/Invoke structs (`NET_DVR_DEVICEINFO_V40` ~112 bytes vs. ~340+ bytes native; `NET_DVR_USER_LOGIN_INFO` missing `byRes3[119]`), causing native memory corruption and intermittent `ErrorCode=1` (`NET_DVR_PASSWORD_ERROR`).
2. `HikvisionService` logs out and invalidates every camera session immediately after every successful capture (`finally { LogoutAndClearCache(request.Config); }`), forcing 4 fresh `NET_DVR_Login_V40` calls per truck instead of reusing sessions in `HikvisionLoginSessionStore`.
3. When `ErrorCode=1` occurs, `CaptureJpegFromStreamBatchAsync` executes 4 login attempts per camera in a single weighing cycle (mainstream → fallback → soft-reset → mainstream → fallback). Two consecutive affected trucks hit Hikvision's illegal-login lock threshold and locked all 4 cameras (`ErrorCode=153`) simultaneously.
4. Every soft-reset fires `SdkReinitialized`, causing `HikvisionLprService` to blindly call `NET_DVR_StartListen_V30(192.168.6.115, 9960)` even though `_listenHandle` was `-1` (Vzvision owns port `9960`), failing with `ErrorCode=72` (`NET_DVR_BINDSOCKET_ERROR`).

## Goals / Non-Goals

**Goals:**
- Align `NET_DVR_USER_LOGIN_INFO`, `NET_DVR_DEVICEINFO_V30`, and `NET_DVR_DEVICEINFO_V40` P/Invoke layouts with HCNetSDK V6.1.9.48 native ABI and verify via unit tests (`Marshal.SizeOf` / field offsets).
- Eliminate redundant login churn by keeping healthy monitoring sessions in `HikvisionLoginSessionStore` and invalidating only when a capture operation fails on a potentially stale session.
- Prevent login retry storms from locking cameras: classify auth/lockout errors (`1`, `13`, `18`, `153`), skip fallback and soft-reset retry on auth/lockout failures, and enforce per-device-key lockout cooldown in `HikvisionLoginSessionStore`.
- Guard `HikvisionLprService` post-reset listen rebuild so it only restarts `StartListen` if listen was actually active before the reset.
- Add `ErrorCode=72` and `ErrorCode=153` to `HikvisionErrorDescriptions`.

**Non-Goals:**
- Do not introduce new DI services (`minimal-di` trait); all error classification and cooldown helpers remain static or owned by `HikvisionLoginSessionStore`.
- Do not change Vzvision LPR behavior or weighing state machine transitions.
- Do not add `NET_DVR_SetupAlarmChan_V50` arming APIs (explicitly out of scope in `hikvision-session-lifecycle`).

## Decisions

### 1. Exact HCNetSDK V6.1.9.48 Login Struct Layouts

In `HikvisionSdk.cs` (single source of truth; remove duplicate unused login structs in `HikvisionService.cs`'s `NET_DVR` class):

- **`NET_DVR_USER_LOGIN_INFO`** (`[StructLayout(LayoutKind.Sequential)]`):
  - `sDeviceAddress` (`byte[129]`), `byUseTransport` (`byte`), `wPort` (`ushort`), `sUserName` (`byte[64]`), `sPassword` (`byte[64]`), `cbLoginResult` (`IntPtr`), `pUser` (`IntPtr`), `bUseAsynLogin` (`int`), `byProxyType` (`byte`), `byUseUTCTime` (`byte`), `byLoginMode` (`byte`), `byHttps` (`byte`), `iProxyID` (`int`), `byVerifyMode` (`byte`), `byRes3` (`byte[119]`).
  - Total size on x64: `416` bytes (matches `HCNetSDK.h` V6.1.9.48; `byRes3` must be allocated as `new byte[119]` before P/Invoke).
- **`NET_DVR_DEVICEINFO_V30`** (`[StructLayout(LayoutKind.Sequential)]`, exact 80 bytes):
  - `sSerialNumber` (`byte[48]`)
  - 14 `byte` fields: `byAlarmInPortNum`, `byAlarmOutPortNum`, `byDiskNum`, `byDVRType`, `byChanNum`, `byStartChan`, `byAudioChanNum`, `byIPChanNum`, `byZeroChanNum`, `byMainProto`, `bySubProto`, `bySupport`, `bySupport1`, `bySupport2`
  - `wDevType` (`ushort`)
  - `bySupport3` (`byte`), `byMultiStreamProto` (`byte`), `byStartDChan` (`byte`), `byStartDTalkChan` (`byte`), `byHighDChanNum` (`byte`), `bySupport4` (`byte`), `byLanguageType` (`byte`), `byVoiceInChanNum` (`byte`), `byStartVoiceInChanNo` (`byte`), `bySupport5` (`byte`), `bySupport6` (`byte`), `byMirrorChanNum` (`byte`), `wStartMirrorChanNo` (`ushort`), `bySupport7` (`byte`), `byRes2` (`byte`)
  - Total size: `48 + 14 + 2 + 12 + 2 + 2 = 80` bytes (all naturally aligned, no `dwSize` field).
- **`NET_DVR_DEVICEINFO_V40`** (`[StructLayout(LayoutKind.Sequential)]`):
  - `struDeviceV30` (`NET_DVR_DEVICEINFO_V30`, 80 bytes)
  - `bySupportLock` (`byte`), `byRetryLoginTime` (`byte`), `byPasswordLevel` (`byte`), `byProxyType` (`byte`)
  - `dwSurplusLockTime` (`uint`)
  - `byCharEncodeType` (`byte`), `bySupportDev5` (`byte`), `bySupport` (`byte`), `byLoginMode` (`byte`)
  - `dwOEMCode` (`uint`), `iResidualValidity` (`int`), `byResidualValidity` (`byte`), `bySingleStartDTalkChan` (`byte`), `bySingleDTalkChanNums` (`byte`), `byPassWordResetLevel` (`byte`), `bySupportStreamEncrypt` (`byte`), `byMarketType` (`byte`)
  - `byRes2` (`byte[238]`)
  - Total size: `80 + 4 + 4 + 4 + 4 + 4 + 6 + 238 = 344` bytes.
  - Initialize `sSerialNumber = new byte[48]` and `byRes2 = new byte[238]` via a static factory `NET_DVR_DEVICEINFO_V40.Create()` before calling `NET_DVR_Login_V40`.

### 2. Auth/Lockout Classification & Fast-Fail Policy

Add pure static helpers on `HikvisionErrorDescriptions` (no DI, no tuple):
- `IsAuthOrLockoutError(uint errorCode)`: returns `true` for `1` (`NET_DVR_PASSWORD_ERROR`), `13` (password error), `18` (user locked), `153` (`NET_ERR_USERNAME_LOCKED`).
- `IsLockoutError(uint errorCode)`: returns `true` for `18`, `153`.
- Extend `TryGetChineseDescription(uint errorCode)` with:
  - `72 => "绑定套接字失败"`
  - `153 => "用户被锁定"`

**Fast-fail rules:**
1. **`HikvisionService.CaptureJpegFromStreamBatchOnceAsync` (Mainstream → Fallback)**:
   - Capture the login/stream `HcNetSdkError` via `EnsureLogin` returning `HikvisionSessionAcquireResult` (or explicit `out uint loginError`) rather than relying solely on `NET_DVR_GetLastError()` which can be overwritten by intermediate calls.
   - If `HikvisionErrorDescriptions.IsAuthOrLockoutError(result.HcNetSdkError)` is `true`, **skip** `CaptureJpeg` fallback, record the clear error message, and log a warning stating fallback was skipped due to auth/lockout error.
2. **`HikvisionService.CaptureJpegFromStreamBatchAsync` (Soft-Reset)**:
   - When `successCount == 0 && failCount > 0`, check if **all** failed results have `IsAuthOrLockoutError(r.HcNetSdkError)`.
   - If so, **skip** `TrySoftResetSdkAsync()` and batch retry, and log a warning (`"HCNetSDK soft reset skipped: all failures are auth/lockout errors"`).
3. **`HikvisionLoginSessionStore` Lockout Cooldown**:
   - Track `_lockoutUntilByKey` (`ConcurrentDictionary<string, DateTimeOffset>`).
   - When `Login(...)` fails with `IsLockoutError(err)`:
     - Determine cooldown duration: if `deviceInfo.bySupportLock == 1 && deviceInfo.dwSurplusLockTime > 0`, use `TimeSpan.FromSeconds(Math.Clamp(deviceInfo.dwSurplusLockTime, 60, 1800))`; otherwise default to `5 minutes` (`DefaultLockoutCooldown`).
     - Store `now + cooldown` in `_lockoutUntilByKey[key]` and log a warning with remaining cooldown.
   - At the start of `Acquire(...)` (inside `_gate`), if `_lockoutUntilByKey.TryGetValue(key, out var until)` and `now < until`, immediately return `new HikvisionSessionAcquireResult(false, -1, 153, $"device locked out; cooldown remaining {(int)(until - now).TotalSeconds}s")` **without** calling `NET_DVR_Login_V40`.
   - On successful login or `InvalidateAll()`, clear expired/succeeded cooldown entry (note: `InvalidateAll()` should **not** clear active lockout cooldowns so soft-reset cannot bypass lockout protection; expose an internal test/clock seam for deterministic unit testing).

### 3. Session Reuse in Monitoring Capture

- In `HikvisionService.CaptureJpegFromStreamBatchOnceAsync` and `CaptureJpegBatchInternalAsync`:
  - **Remove** unconditional `LogoutAndClearCache(request.Config)` from `finally`.
  - When a capture attempt succeeds, keep the cached session in `_sessionStore` (consistent with `Long-lived Hikvision login session`).
  - When a capture attempt fails **after login succeeded** (e.g., `NET_DVR_RealPlay_V40` failed, decoder init timeout, or `NET_DVR_CaptureJPEGPicture_NEW` failed), call `_sessionStore.Invalidate(key)` so the next attempt acquires a fresh session instead of reusing a broken handle.
  - When login itself fails, there is no cached session to invalidate.

### 4. Guarding `HikvisionLprService` Soft-Reset Listen Rebuild

- Add a `private bool _wasListeningBeforeReset;` field in `HikvisionLprService`.
- In `OnSessionsClearedForSdkReset()`:
  - Set `_wasListeningBeforeReset = _listenHandle >= 0;` before stopping and resetting `_listenHandle = -1`.
  - Only log `"SDK soft-reset: clearing LPR listen handle ..."` when `_wasListeningBeforeReset` is `true` (or downgrade to Debug when `-1`).
- In `OnSdkReinitialized()`:
  - If `!_wasListeningBeforeReset`, return immediately without calling `StartAsync()`.
  - Reset `_wasListeningBeforeReset = false;` and rebuild listen only when it was previously active.

## Risks / Trade-offs

- **Risk: Holding long-lived monitoring sessions might hit camera max-user-session limits if other apps also connect.**
  - *Mitigation*: `HikvisionLoginSessionStore` already deduplicates to at most 1 session per `Ip:Port:Username` shared across LPR and monitoring, and probes with `NET_DVR_CHECK_USER_STATUS` (throttled 30s). Standard Hikvision IPCs allow 32+ concurrent login sessions; 1 session per camera is well within limits and strictly better than frequent login/logout churn.
- **Risk: Lockout cooldown might delay recovery if an operator manually reboots cameras immediately after lockout.**
  - *Mitigation*: Cap default cooldown at 5 minutes (or respect device-reported `dwSurplusLockTime` up to 30m) and clear cooldown if settings are saved/updated or process restarts.
- **Risk: P/Invoke struct size drift on x64 vs. x86.**
  - *Mitigation*: `MaterialClient` targets `win-x64`; unit tests assert exact `Marshal.SizeOf` for `NET_DVR_USER_LOGIN_INFO` (416 on x64), `NET_DVR_DEVICEINFO_V30` (80), and `NET_DVR_DEVICEINFO_V40` (344).
