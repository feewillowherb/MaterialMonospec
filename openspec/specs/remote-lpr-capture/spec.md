# remote-lpr-capture Specification

## Purpose
TBD - created by archiving change add-remote-lpr-capture. Update Purpose after archive.
## Requirements
### Requirement: V2 Client Remote LPR Capture Capability Registration
The V2 desktop client (`MaterialClient.Urban`) SHALL advertise `"LprCapture"` in its `RegisterSession` capabilities list, and `UrbanManagement` SHALL persist this capability flag on the live Redis connection cache item and expose it on project IPC summaries without modifying database schemas.

#### Scenario: V2 client registers session with LprCapture capability
- **WHEN** a V2 client connects to `DeviceStatusHub` and invokes `RegisterSession` with `"LprCapture"` in `Capabilities`
- **THEN** `DeviceStatusHub` records the active `ConnectionId` in its LPR capture registry and persists `SupportsLprCapture = true` on the live Redis `ClientConnectionCacheItem`
- **AND** subsequent `ClientHeartbeat` calls preserve `SupportsLprCapture = true`
- **AND** `GET /api/admin/projects/status-summary` returns `supportsLprCapture: true` on that IPC summary and `deviceType` on each configured `ProjectLprItemDto`

#### Scenario: Client disconnects from DeviceStatusHub
- **WHEN** the V2 client disconnects from `DeviceStatusHub`
- **THEN** its LPR capture registry entry is removed so stale connections cannot receive capture commands

#### Scenario: Legacy, V1, or older V2 clients without LprCapture capability
- **WHEN** a `Legacy`, `V1`, or older `V2` client connects without reporting `"LprCapture"`
- **THEN** `supportsLprCapture` is `false` in the project status summary and dispatch requests for that client are rejected with a clear message

### Requirement: Pure Snapshot Capture Without Business Side Effects
The client remote LPR capture handler SHALL capture a live JPEG snapshot directly from the target Hikvision or Vzvision LPR device without triggering license plate recognition callbacks, passage creation, weighing state changes, gate I/O actions, or business attachment persistence.

#### Scenario: Remote snapshot capture for Hikvision LPR device
- **WHEN** the client receives `ReceiveLprCaptureCommand` targeting a configured Hikvision LPR device
- **THEN** the client resolves the device strictly from local `LicensePlateRecognitionConfigs` (rejecting unconfigured endpoints)
- **AND** captures a JPEG snapshot via Hikvision SDK direct JPEG capture (`NET_DVR_CaptureJPEGPicture_NEW`) sharing the existing login session store
- **AND** does NOT publish `LicensePlateRecognizedEventData` or write to the business `Lpr/` attachment directory

#### Scenario: Remote snapshot capture for Vzvision LPR device
- **WHEN** the client receives `ReceiveLprCaptureCommand` targeting a configured Vzvision LPR device
- **THEN** the client resolves the device from local `LicensePlateRecognitionConfigs`
- **AND** captures a JPEG snapshot via `VzLPRClient_GetSnapImageToBuf` using the device handle
- **AND** does NOT invoke `VzLPRClient_ForceTrigger` or publish `LicensePlateRecognizedEventData`

#### Scenario: Remote snapshot capture for unsupported vendor or unconfigured device
- **WHEN** the target device is `Huaxiazhixin` or is not present in local `LicensePlateRecognitionConfigs`
- **THEN** the client does not probe any arbitrary IP address and immediately reports a structured failure (`errorCode` and `errorMessage`) to the callback upload endpoint

#### Scenario: Per-device concurrency guard, SDK timeout, and compression
- **WHEN** multiple capture commands arrive for the same device IP concurrently, or an unmanaged SDK call stalls
- **THEN** concurrent capture on the same device IP is rejected cleanly without piling up SDK connections
- **AND** unmanaged SDK capture calls run off the UI thread with an 8-second timeout guard
- **AND** successful snapshots are compressed for weak-network upload (max dimension 1920px, JPEG quality 75) before uploading

### Requirement: Asynchronous Dispatch, Atomic Disk Overwrite, and Streaming Preview
`UrbanManagement` SHALL dispatch remote LPR capture asynchronously, receive the client's HTTP upload with single-use token validation, overwrite a single local disk file per `(clientId, deviceName)` atomically without keeping image bytes in memory, and stream the image to authenticated Admin users.

#### Scenario: Asynchronous dispatch and single-use upload callback
- **WHEN** an authenticated Admin user posts to `POST /api/admin/client-captures` for an online V2 client supporting `"LprCapture"`
- **THEN** `um-admin` forwards the dispatch to `um-realtime` (`/internal/client-capture/dispatch`)
- **AND** `um-realtime` issues a `requestId` and single-use 60-second `uploadToken`, pushes `ReceiveLprCaptureCommand` over SignalR, and returns immediately with status `Pending`
- **AND** when the client posts the JPEG to `POST /api/client-capture/upload` via `um-gateway` with the valid token, `um-realtime` streams the payload to a temporary file and atomically replaces the device's single slot file (`overwrite: true`), marking the job `Completed`

#### Scenario: Subsequent capture immediately overwrites previous image
- **WHEN** a new capture succeeds for the same `(clientId, deviceName)`
- **THEN** the existing disk file for that `(clientId, deviceName)` is atomically replaced without leaving historical image files behind
- **AND** any still-pending previous request for the same device slot is marked `Superseded`

#### Scenario: Invalid token, client failure report, or weak-network timeout
- **WHEN** an upload arrives with an invalid, expired, or reused token
- **THEN** `POST /api/client-capture/upload` returns HTTP 401 without modifying disk files or job state
- **WHEN** the client reports a capture error (`errorMessage`)
- **THEN** the job transitions immediately to `Failed` with the reported `errorCode` and `errorMessage`
- **WHEN** no callback arrives within 30 seconds
- **THEN** status polling (`GET /api/admin/client-captures/{requestId}`) returns status `Timeout`

#### Scenario: Authenticated streaming image preview
- **WHEN** an authenticated Admin user requests `GET /api/admin/client-captures/{requestId}/image` for a completed capture
- **THEN** `um-admin` streams the JPEG from `um-realtime` (`/internal/client-capture/image/{requestId}`) with `Content-Type: image/jpeg` and `Cache-Control: no-store`
- **AND** unauthenticated requests are rejected by Admin SSO authentication

### Requirement: Admin UI Remote Capture Trigger and Temporary Preview Dialog
`ProjectListView.vue` SHALL provide a remote capture trigger next to each LPR device item inside the expanded IPC detail table and display the captured image in a temporary preview dialog.

#### Scenario: Trigger button enablement rules in expanded IPC detail table
- **WHEN** an operator expands a project row in `ProjectListView.vue`
- **THEN** each LPR device item under `ipc.lprItems` displays a 「抓拍」 action button
- **AND** the button is disabled with an explanatory tooltip when the IPC is offline, `clientType` is not `V2`, `supportsLprCapture` is `false`, or `deviceType` is `Huaxiazhixin`
- **AND** when the IPC is online and supports `"LprCapture"`, the button remains enabled even if the LPR device's health probe currently reports offline

#### Scenario: Preview dialog lifecycle with polling, overwrite, download, and retry
- **WHEN** the operator clicks 「抓拍」 on a supported LPR item
- **THEN** a temporary preview dialog opens, dispatches the capture, and polls status every 1 second until `Completed`, `Failed`, `Superseded`, or `Timeout`
- **AND** on completion it renders the streamed JPEG preview with device metadata (name, endpoint, vendor, capture time, duration, file size) plus 「重新抓拍」, 「下载图片」, and 「关闭」 actions
- **AND** clicking 「重新抓拍」 dispatches a new capture and overwrites the displayed preview; closing the dialog stops active polling

