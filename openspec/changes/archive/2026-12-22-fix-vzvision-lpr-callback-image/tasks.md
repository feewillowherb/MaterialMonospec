# Tasks: fix-vzvision-lpr-callback-image

## 1. MaterialClient SDK & Service Implementation (`repos/MaterialClient`)

- [x] 1.1 Declare `VzLPRClient_ImageEncodeToJpeg` in `src/MaterialClient.Common/Services/Vzvision/VzvisionSdk.cs`
- [x] 1.2 Update `VzvisionLprService.TryOpenDeviceLocked` in `src/MaterialClient.Common/Services/Vzvision/VzvisionLprService.cs` to pass `bEnableImage = 1` to `VzLPRClient_SetPlateInfoCallBack`
- [x] 1.3 Rewrite `VzvisionLprService.TrySaveVzLprAttachment` to encode `pImgFull` via `VzLPRClient_ImageEncodeToJpeg` with `JpegCompressionUtil.LprCompressionQuality`, persist valid JPEG bytes under `Lpr/{yyyy}/{MM}/{dd}/`, remove raw-buffer copy and `FindJpegEndMarker`, and log warnings on empty pointers or encode failure

## 2. Verification & Tests (`repos/MaterialClient`)

- [x] 2.1 Add unit tests in `tests/MaterialClient.Common.Tests/Tests/VzvisionLprAttachmentTests.cs` covering real `VzLPRSDK.dll` encoding via `TrySaveVzLprAttachment`, JPEG validity, null pointer degradation, and invalid image failure handling
- [x] 2.2 Run `dotnet build` and `dotnet test` in `repos/MaterialClient` and verify all targeted tests pass
- [x] 2.3 Run `openspec validate fix-vzvision-lpr-callback-image --strict` in `MaterialMonospec`
