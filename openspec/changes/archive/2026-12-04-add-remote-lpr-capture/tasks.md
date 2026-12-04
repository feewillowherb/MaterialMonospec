# Tasks: Add Remote LPR Capture

## 1. MaterialClient (`repos/MaterialClient` — branch `add-remote-lpr-capture`)

- [x] 1.1 Add `JpegCompressionUtil.CompressForRemotePreview` (max longest side 1920px, JPEG quality 75) with unit tests.
- [x] 1.2 Add `HikvisionService.CaptureJpegBytes` (direct `NET_DVR_CaptureJPEGPicture_NEW` returning `byte[]` via shared `IHikvisionLoginSessionStore`, no business file writes).
- [x] 1.3 Add `VzvisionSdk.VzLPRClient_GetSnapImageToBuf` P/Invoke declaration and `VzvisionLprService.CaptureSnapshotBytes` (reusing `TryEnsureHandle`, no `ForceTrigger`, no event publishing).
- [x] 1.4 Add `LprSnapshotCaptureResult` record and `ILprSnapshotCaptureService` / `ClientLprCaptureService` (whitelist matching against `LicensePlateRecognitionConfigs`, Hikvision + Vzvision dispatch, Huaxiazhixin unsupported response, per-device `SemaphoreSlim(1,1)` + max 2 concurrent, `Task.Run` + 8s timeout, HTTP multipart upload to `uploadPath` with `uploadToken`, guaranteed error callback).
- [x] 1.5 Extend `IDeviceStatusSignalRClient` / `DeviceStatusSignalRClient` with `OnReceiveLprCaptureCommand`, advertise `"LprCapture"` in `ClientHeartbeatBackgroundWorker` `Capabilities`, and initialize `IClientLprCaptureService` in `MaterialClientUrbanModule`.
- [x] 1.6 Add unit tests in `MaterialClient.Common.Tests` covering whitelist validation, vendor routing (Hikvision/Vzvision/Huaxiazhixin), concurrency rejection, timeout handling, compression, and HTTP upload callback (success & error paths).

## 2. UrbanManagement Backend (`repos/UrbanManagement` — branch `add-remote-lpr-capture`)

- [x] 2.1 Extend `ClientConnectionCacheItem`, `ClientConnectionDto`, `DeviceStatusService`, `DeviceStatusHub`, and `ProjectIpcStatusAggregator` to track and expose `SupportsLprCapture` on IPC summaries and `DeviceType` on `ProjectLprItemDto` (no DB schema changes).
- [x] 2.2 Add `ClientCaptureDtos.cs` (named `record` contracts & `ClientCaptureInternalApi` constants) and `ClientCaptureAppService.cs` (`IClientCaptureAppService` + `ClientCaptureAppService`: async dispatch, 1-time 60s upload token, streaming temp write + atomic `File.Move` single-file overwrite per `(clientId, deviceName)`, status polling with 30s timeout & `Superseded` handling, streaming file read).
- [x] 2.3 Add `UrbanManagement.Realtime` controllers: `ClientCaptureController` (`POST /api/client-capture/upload`) and `ClientCaptureInternalController` (`/internal/client-capture/dispatch`, `/status/{requestId}`, `/image/{requestId}`).
- [x] 2.4 Update `UrbanManagement.Gateway/appsettings.json` to route `/api/client-capture/{**rest}` to `realtime`.
- [x] 2.5 Add `UrbanManagement.Admin/Services/RemoteClientCaptureAppService.cs`, register it in `UrbanManagementAdminModule` (excluding `ClientCaptureAppService` from Admin auto-API), and wire authenticated BFF endpoints in `AdminBffEndpoints.cs` (`POST /api/admin/client-captures`, `GET /api/admin/client-captures/{requestId}`, `GET /api/admin/client-captures/{requestId}/image`).
- [x] 2.6 Add unit tests in `UrbanManagement.Core.Tests` covering capability registration/aggregation, async dispatch, single-use token validation, atomic disk overwrite & superseded status, failure callback, and timeout transition.

## 3. UrbanManagement Admin Frontend (`repos/UrbanManagement` — branch `add-remote-lpr-capture`)

- [x] 3.1 Update `src/api/projects.ts` (`supportsLprCapture`, `deviceType`) and add `src/api/captures.ts` (dispatch, poll status, image URL helper).
- [x] 3.2 Update `ProjectListView.vue` to add the 「抓拍」 button next to each LPR item in the expanded IPC detail table (with disable/tooltip rules allowing clicks when IPC is online and LPR probe is offline) and implement the temporary preview dialog (1s polling, preview + zoom, metadata, re-capture overwrite, download, error retry, stop polling on close).

## 4. Verification

- [x] 4.1 Validate OpenSpec change (`openspec validate add-remote-lpr-capture --strict`).
- [x] 4.2 Build & run unit tests in `repos/MaterialClient` and `repos/UrbanManagement`, plus `npm run build` for Admin Vue frontend.
