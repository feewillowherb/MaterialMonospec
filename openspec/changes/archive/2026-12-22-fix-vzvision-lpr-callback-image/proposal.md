# Fix Vzvision LPR Callback Image Capture

## Why

`VzvisionLprService.TryOpenDeviceLocked` registers `VzLPRClient_SetPlateInfoCallBack` with `bEnableImage = 0`, so `pImgFull` is always `IntPtr.Zero` and weighing records end up with no LPR image attachment (`AttachmentCount=0`). Meanwhile, `TrySaveVzLprAttachment` treats raw `VZ_LPRC_IMAGE_INFO.pBuffer` frames as pre-encoded JPEG bytes (`uWidth * uHeight * 3` copy + `0xFF 0xD9` scan), which would corrupt output, drop >=4MP frames, and risk native out-of-bounds reads once `bEnableImage = 1` is enabled.

## What Changes

- Enable callback image transmission in `VzvisionLprService.TryOpenDeviceLocked` by passing `bEnableImage = 1` to `VzLPRClient_SetPlateInfoCallBack`.
- Declare `VzLPRClient_ImageEncodeToJpeg` in `VzvisionSdk.cs` (exported by bundled `VzLPRSDK.dll`) to encode `VZ_LPRC_IMAGE_INFO` into JPEG bytes in memory with `JpegCompressionUtil.LprCompressionQuality`.
- Rewrite `VzvisionLprService.TrySaveVzLprAttachment` to encode `pImgFull` via `VzLPRClient_ImageEncodeToJpeg` into a bounded buffer before returning from the SDK callback, persist the encoded JPEG bytes directly to `Lpr/{yyyy}/{MM}/{dd}/{plate}_{timestamp}.jpg`, remove raw-buffer JPEG assumptions (`uWidth * uHeight * 3` copy and `FindJpegEndMarker`), and emit structured warning logs on empty pointers or encoding failures.
- Add unit tests verifying `VzLPRClient_ImageEncodeToJpeg` P/Invoke encoding against the bundled `VzLPRSDK.dll` and validating `TrySaveVzLprAttachment` persistence and failure handling.

## Capabilities

### Modified Capabilities
- `vzvision-lpr-sdk`: Enable `bEnableImage = 1` on `VzLPRClient_SetPlateInfoCallBack` and define SDK JPEG encoding + dated disk persistence contract for callback full-scene images (`pImgFull`).

## Impact

- **Sub-repositories affected**: `repos/MaterialClient` only (`MaterialClient.Common`, `MaterialClient.Common.Tests`).
- **Runtime behavior**: `MaterialClient.Urban` and other modes using Vzvision LPR devices will now persist callback full-scene JPEG attachments and populate `LicensePlateRecognizedEventData.LprImagePath` for weighing record binding and server upload.
- **No schema / API / remote capture regression**: Remote Admin snapshot capture (`ClientLprCaptureService` → `VzLPRClient_GetSnapImageToBuf`) remains unchanged.
