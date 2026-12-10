# hikvision-listen-upload-align Specification

## Purpose
TBD - created by archiving change add-hikvision-listen-upload-self-heal. Update Purpose after archive.
## Requirements
### Requirement: Event-decoupled self-heal trigger on Hikvision shoot callback timeout and remote capture

When `HikvisionLprService` detects that a `ContinuousShoot` call received no plate or ITS callback within the 5-second timeout window, the system SHALL publish a `HikvisionListenUploadSelfHealRequestedEto` via `ILocalEventBus` containing the device configuration, the active listen bind IP and port, and trigger reason `ShootCallbackTimeout`, in addition to logging the existing Warning. When `ClientLprCaptureService` handles a remote capture command from UrbanManagement for a configured Hikvision LPR device, after snapshot capture finishes, the system SHALL also publish `HikvisionListenUploadSelfHealRequestedEto` via `ILocalEventBus` with the parsed `SystemSettings.Urls` listen endpoint and trigger reason `RemoteCaptureCommand`, without blocking snapshot upload. The handler SHALL invoke the singleton `ILprListenUploadAligner` asynchronously (sharing the same per-device cooldown across both triggers) and SHALL NOT re-trigger `ContinuousShoot` after alignment.

#### Scenario: Hikvision shoot callback times out and publishes self-heal event
- **WHEN** `ContinuousShoot` succeeds for a configured Hikvision LPR device
- **AND** no plate or ITS callback arrives within the timeout window
- **THEN** the system SHALL log the no-callback Warning
- **AND** SHALL publish `HikvisionListenUploadSelfHealRequestedEto` with trigger reason `ShootCallbackTimeout` via `ILocalEventBus`
- **AND** SHALL NOT invoke `ContinuousShoot` again after self-heal completes

#### Scenario: UrbanManagement remote capture triggers shared-cooldown self-heal for Hikvision
- **WHEN** `ClientLprCaptureService` handles a remote capture command for a configured Hikvision LPR device
- **THEN** after snapshot capture completes, the system SHALL publish `HikvisionListenUploadSelfHealRequestedEto` with trigger reason `RemoteCaptureCommand` via `ILocalEventBus`
- **AND** the handler SHALL share the same 10-minute per-device cooldown with the shoot callback timeout trigger
- **AND** non-Hikvision remote capture commands SHALL NOT trigger Hikvision self-heal

#### Scenario: Self-heal failure does not disrupt weighing, LPR service, or remote capture
- **WHEN** `HikvisionListenUploadSelfHealEventHandler` handles the self-heal event
- **AND** the aligner fails or throws an unexpected exception
- **THEN** the handler SHALL log a Warning
- **AND** SHALL NOT propagate the exception to `HikvisionLprService`, `ClientLprCaptureService`, or weighing flows

### Requirement: Hikvision-only listen upload alignment with vendor skip

`ILprListenUploadAligner` SHALL perform device listen-upload configuration alignment only when `config.ResolvedDeviceType` is `LprDeviceType.Hikvision`. For `LprDeviceType.Vzvision`, `LprDeviceType.Huaxiazhixin`, or any other non-Hikvision vendor, the aligner SHALL immediately return `ListenUploadAlignStatus.SkippedUnsupported` without attempting SDK calls or logging an Error.

#### Scenario: Non-Hikvision device is skipped cleanly
- **WHEN** `AlignAsync` is called with a configuration whose `ResolvedDeviceType` is `LprDeviceType.Vzvision` or `LprDeviceType.Huaxiazhixin`
- **THEN** the aligner SHALL return `ListenUploadAlignStatus.SkippedUnsupported`
- **AND** SHALL NOT invoke HCNetSDK APIs or log an Error

### Requirement: Per-device cooldown and concurrency guard

The aligner MUST enforce a per-device cooldown window (default 10 minutes, keyed by device IP) and prevent concurrent alignment executions for the same device. Calls within the cooldown window or while an alignment for the same device is already running SHALL return `ListenUploadAlignStatus.SkippedCooldown` without calling device configuration APIs. Cooldown on one device MUST NOT block alignment of a different device.

#### Scenario: Second timeout within 10-minute cooldown is skipped
- **WHEN** an alignment attempt has completed for device `192.168.1.20`
- **AND** another alignment request arrives for `192.168.1.20` within 10 minutes
- **THEN** the aligner SHALL return `ListenUploadAlignStatus.SkippedCooldown`
- **AND** SHALL NOT call `NET_DVR_GetDVRConfig` or `NET_DVR_SetDVRConfig`

#### Scenario: Cooldown is isolated per device IP
- **WHEN** device `192.168.1.20` is inside its 10-minute cooldown window
- **AND** an alignment request arrives for a different Hikvision device `192.168.1.21`
- **THEN** the aligner SHALL proceed with aligning `192.168.1.21`

### Requirement: Target listen endpoint resolution respects active bind IP

The aligner MUST resolve the target listen endpoint from the active `StartListen` bind IP and port. If `StartListen` is bound to a specific non-wildcard unicast IPv4 address, the aligner MUST use that exact IPv4 address. Only when `StartListen` is bound to `0.0.0.0` (or empty) SHALL the aligner resolve the local outbound IPv4 address toward the device IP via OS routing or interface subnet mask. The aligner MUST NOT write `0.0.0.0`, `127.0.0.1`, or an invalid port into the device; if no valid target can be resolved, it SHALL return `ListenUploadAlignStatus.SkippedNoListenTarget`.

#### Scenario: Specific bound listen IP is used directly
- **WHEN** `StartListen` is bound to `192.168.1.10:9960`
- **THEN** the resolved expected host SHALL be `192.168.1.10:9960`

#### Scenario: Wildcard bind resolves outbound IPv4 for device
- **WHEN** `StartListen` is bound to `0.0.0.0:9960`
- **AND** a non-loopback local IPv4 route exists toward the device IP
- **THEN** the aligner SHALL use that resolved local IPv4 with port `9960`
- **AND** SHALL NOT write `0.0.0.0` to the device

#### Scenario: Invalid listen port skips alignment
- **WHEN** `listenLocalPort` is `0` or out of range `1..65535`
- **THEN** the aligner SHALL return `ListenUploadAlignStatus.SkippedNoListenTarget`

### Requirement: Session-store reuse and read-before-write partial overwrite

For Hikvision devices, the aligner MUST acquire the device session through `IHikvisionLoginSessionStore` and release its reference on completion, and MUST NOT call `NET_DVR_Login_V40` or `NET_DVR_Logout` directly. The aligner MUST read `NET_DVR_NETCFG_V30` first; if `struAlarmHostIpAddr` and `wAlarmHostIpPort` already match the expected target, it MUST NOT call `NET_DVR_SetDVRConfig` for `NETCFG_V30`. When a mismatch exists, it MUST patch only the alarm host fields in the raw `Get` buffer before calling `NET_DVR_SetDVRConfig` and re-reading to verify. If `NET_ITS_GET_UPLOAD_CFG` succeeds for the configured channel (default `1`) and `struRemoteDataHost1` does not match the target or has upload disabled/suspended, the aligner SHALL update and verify `NET_ITS_UPLOAD_CFG` as well.

#### Scenario: Already aligned configuration performs Get only without Set
- **WHEN** `NET_DVR_GET_NETCFG_V30` returns an alarm host matching the expected `listenHost:listenPort`
- **AND** `NET_ITS_GET_UPLOAD_CFG` either matches or is unsupported by the device
- **THEN** the aligner SHALL NOT call `NET_DVR_SetDVRConfig`
- **AND** SHALL return `ListenUploadAlignStatus.AlreadyAligned`

#### Scenario: Mismatched alarm host is patched in raw buffer and verified
- **WHEN** `NET_DVR_GET_NETCFG_V30` returns an alarm host different from the expected `listenHost:listenPort`
- **THEN** the aligner SHALL patch only `struAlarmHostIpAddr` and `wAlarmHostIpPort` in the raw `Get` buffer
- **AND** SHALL call `NET_DVR_SetDVRConfig` with `NET_DVR_SET_NETCFG_V30`
- **AND** SHALL re-read with `NET_DVR_GET_NETCFG_V30` to verify the updated host and return `ListenUploadAlignStatus.Updated`

