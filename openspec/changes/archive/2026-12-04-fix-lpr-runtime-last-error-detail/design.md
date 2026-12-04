# Design: Propagate Concrete Hikvision Probe Errors to Runtime Last-Error Tracking

## Context

- `HikvisionLoginSessionStore.Acquire(...)` already returns a structured `HikvisionSessionAcquireResult(bool Success, int UserId, uint ErrorCode, string Message)` (for example, `ErrorCode = 1`, `Message = "Login failed ErrorCode=1"`).
- `HikvisionLprService.IsOnline(...)` logs `acquire.Message` locally and returns `bool`. `LprDeviceOnlineStatusService.GetOnlineStatuses(...)` wraps that `bool` into `LprOnlineStatusItem(Config, IsOnline)`.
- `HikvisionService.IsOnline(...)` similarly collapses `EnsureLogin(...)` into `bool`.
- `DeviceHealthProbeService.ProbeAllAsync(...)` is the sole producer calling `_runtimeErrorStore.RecordError(...)`. Because it only receives `bool`, it hardcodes `"LPR_OFFLINE"` / `"车牌识别设备离线"` (and `"CAMERA_OFFLINE"` / `"摄像头离线或登录失败"`).
- `UrbanManagement.Admin` already renders:
  - `ClientConfigDialog.vue`: `[${lastErrorCode}] ${lastError}`
  - `ProjectListView.vue`: `${detail || lastError || '离线'}(${lastErrorCode})`

## Goals / Non-Goals

### Goals
- Surface concrete Hikvision SDK login/probe error codes and messages (e.g., `HIK_1` and `用户名或密码错误 (Login failed ErrorCode=1)`) in `IDeviceRuntimeErrorStore` and `DeviceEndpointHealthItem` (`Detail`, `LastError`, `LastErrorCode`, `LastErrorAt`).
- Keep all existing `bool IsOnline(...)` signatures intact and non-breaking.
- Isolate per-device probe exceptions in `LprDeviceOnlineStatusService.GetOnlineStatuses(...)` so one throwing device does not abort probing for remaining LPR devices or GateIo.
- Follow `type-owned-methods`, `minimal-di`, and Record-over-Tuple rules (no tuples, no mapper services, no new DI registrations).

### Non-Goals
- Changing `UrbanManagement` DTOs, SignalR contracts, or Vue templates.
- Changing `VzvisionLprService` or `HuaxiazhixinLprService` SDK contracts (they continue to fall back to `LPR_OFFLINE` / `车牌识别设备离线` when offline).
- Persisting runtime errors to SQLite.

## Decisions

### 1. Immutable Probe Result Record & Pure Static Error Descriptions (No DI)
- Define `DeviceOnlineProbeResult` in `MaterialClient.Common.Models`:
  ```csharp
  public sealed record DeviceOnlineProbeResult(
      bool IsOnline,
      string? ErrorCode = null,
      string? ErrorMessage = null)
  {
      public static DeviceOnlineProbeResult Online() => new(true);

      public static DeviceOnlineProbeResult Offline(string? errorCode = null, string? errorMessage = null) =>
          new(false, errorCode, errorMessage);

      public static DeviceOnlineProbeResult FromHikvisionFailure(uint errorCode, string? rawMessage)
      {
          var normalizedRaw = string.IsNullOrWhiteSpace(rawMessage) ? null : rawMessage.Trim();
          if (errorCode > 0)
          {
              var code = $"HIK_{errorCode}";
              var desc = HikvisionErrorDescriptions.TryGetChineseDescription(errorCode);
              var message = desc is not null
                  ? normalizedRaw is not null
                      ? $"{desc} ({normalizedRaw})"
                      : $"{desc} (ErrorCode={errorCode})"
                  : normalizedRaw ?? $"Login failed ErrorCode={errorCode}";
              return Offline(code, message);
          }

          return Offline(null, normalizedRaw);
      }
  }
  ```
- Define pure static helper `HikvisionErrorDescriptions` in `MaterialClient.Common.Services.Hikvision` (no DI registration):
  - `TryGetChineseDescription(uint errorCode)` returns a known Chinese description for standard HCNetSDK error codes (e.g., `1 => "用户名或密码错误"`, `7 => "连接设备失败"`, `10 => "超时"`, `18 => "用户被锁定"`, etc.) or `null` when unknown.
  - `GetChineseDescription(uint errorCode)` delegates to `TryGetChineseDescription` with fallback `$"未知错误 (ErrorCode={errorCode})"`, replacing the private duplicate in `HikvisionLprService`.

### 2. Structured Probing on Hikvision Services
- `IHikvisionLprService` adds `DeviceOnlineProbeResult ProbeOnline(LicensePlateRecognitionConfig config);`:
  - Invalid port -> `DeviceOnlineProbeResult.Offline("LPR_CONFIG_INVALID", $"设备端口无效: Port={config.Port}")`.
  - Cached session `Probe` valid -> `DeviceOnlineProbeResult.Online()`.
  - Cached session `Probe` invalid -> invalidate and re-acquire via `_sessionStore.Acquire(...)`.
  - `!acquire.Success` -> log warning as before and return `DeviceOnlineProbeResult.FromHikvisionFailure(acquire.ErrorCode, acquire.Message)`.
  - `IsOnline(config)` delegates to `ProbeOnline(config).IsOnline`.
- `IHikvisionService` adds `DeviceOnlineProbeResult ProbeOnline(HikvisionDeviceConfig config);`:
  - Same session-probe + `_sessionStore.Acquire(...)` flow; on failure returns `DeviceOnlineProbeResult.FromHikvisionFailure(acquire.ErrorCode, acquire.Message)`.
  - `IsOnline(config)` delegates to `ProbeOnline(config).IsOnline`.

### 3. Structured LPR Status Aggregation (`LprDeviceOnlineStatusService`)
- Extend `LprOnlineStatusItem`:
  ```csharp
  public sealed record LprOnlineStatusItem(
      LicensePlateRecognitionConfig Config,
      bool IsOnline,
      string? ErrorCode = null,
      string? ErrorMessage = null)
  {
      public static LprOnlineStatusItem FromProbeResult(
          LicensePlateRecognitionConfig config,
          DeviceOnlineProbeResult probe) =>
          new(config, probe.IsOnline, probe.ErrorCode, probe.ErrorMessage);
  }
  ```
- Add `DeviceOnlineProbeResult ProbeOnline(LprDeviceType deviceType, LicensePlateRecognitionConfig config)` to `ILprDeviceOnlineStatusService`:
  - Null config or blank IP -> `Offline("LPR_CONFIG_INVALID", "车牌识别设备 IP 未配置")`.
  - `LprDeviceType.Hikvision` -> `_hikvisionLprService.ProbeOnline(config)` inside `try/catch (Exception ex)` returning `Offline("LPR_PROBE_EXCEPTION", string.IsNullOrWhiteSpace(ex.Message) ? "车牌识别设备探测异常" : ex.Message)`.
  - `LprDeviceType.Vzvision` / `LprDeviceType.Huaxiazhixin` -> `Online()` when `IsOnline(...)` is true, else `Offline()` (allowing `DeviceHealthProbeService` to apply the default `LPR_OFFLINE` / `车牌识别设备离线`).
  - `IsOnline(deviceType, config)` delegates to `ProbeOnline(deviceType, config).IsOnline`.
  - `GetOnlineStatuses(configs)` maps each config via `LprOnlineStatusItem.FromProbeResult(config, ProbeOnline(config.ResolvedDeviceType, config))`.

### 4. `DeviceHealthProbeService` Integration
- LPR offline branch:
  - `errorMessage = string.IsNullOrWhiteSpace(item.ErrorMessage) ? "车牌识别设备离线" : item.ErrorMessage`
  - `errorCode = string.IsNullOrWhiteSpace(item.ErrorCode) ? "LPR_OFFLINE" : item.ErrorCode`
  - Record `(errorMessage, errorCode)` into `_runtimeErrorStore` and pass `errorMessage` as `detail` to `BuildHealthItem(...)` so both `ClientConfigDialog.vue` (`[lastErrorCode] lastError`) and `ProjectListView.vue` (`detail || lastError`) display the concrete error.
- Camera offline branch:
  - Call `_hikvisionService.ProbeOnline(hikConfig)`.
  - If `probe is not { IsOnline: true }`, fall back to `"摄像头离线或登录失败"` / `"CAMERA_OFFLINE"` only when `probe?.ErrorMessage` / `probe?.ErrorCode` is blank; record into `_runtimeErrorStore` and pass `errorMessage` as `detail`.

## Risks / Trade-offs

- **Existing mock implementers**: `MockHikvisionLprService` in `MaterialClient.Common.Tests` implements `IHikvisionLprService` and must implement `ProbeOnline(...)`. NSubstitute mocks of `IHikvisionService` in unrelated tests do not exercise `DeviceHealthProbeService`, and `DeviceHealthProbeService` handles null `ProbeOnline` return defensively.
- **Message length**: `DeviceRuntimeErrorStore` already enforces single-line normalization and silent 256-char / 64-char truncation, so any exception or SDK message remains safely bounded.
