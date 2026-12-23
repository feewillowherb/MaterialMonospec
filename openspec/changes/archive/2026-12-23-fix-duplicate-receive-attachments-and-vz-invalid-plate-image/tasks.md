# Tasks: fix-duplicate-receive-attachments-and-vz-invalid-plate-image

## 1. UrbanManagement (`repos/UrbanManagement`)

- [x] 1.1 Link `input.AttachmentIds` via `LinkAttachmentsAsync` inside the duplicate `ClientRecordId` branch of `UrbanWeighingRecordAppService.ReceiveAsync`
- [x] 1.2 Link `input.AttachmentIds` via `LinkAsync` inside the duplicate `ClientRecordId` branch of `UrbanCheckpointPassageAppService.ReceiveAsync` and `UrbanFinishedProductPassageAppService.ReceiveAsync`
- [x] 1.3 Add unit tests in `UrbanWeighingRecordAppServiceTests`, `UrbanCheckpointPassageAppServiceTests`, and `UrbanFinishedProductPassageAppServiceTests` verifying duplicate receive links new attachments and deduplicates existing ones

## 2. MaterialClient (`repos/MaterialClient`)

- [x] 2.1 Update `VzvisionLprService.OnPlateInfo` to resolve device config first, retain `pImgFull` JPEG when plate is empty/invalid (e.g. `_无_`), and publish empty-plate `LicensePlateRecognizedEventData` with `LprImagePath` when saved
- [x] 2.2 Add unit tests in `VzvisionLprAttachmentTests` for invalid plate with valid image (retains JPEG and publishes empty-plate event) and invalid plate without image (no event published)

## 3. Verification

- [x] 3.1 Run `dotnet test` in `repos/UrbanManagement` for weighing and passage receive tests
- [x] 3.2 Run `dotnet test` in `repos/MaterialClient` for `VzvisionLprAttachmentTests` and related LPR tests
- [x] 3.3 Run `openspec validate fix-duplicate-receive-attachments-and-vz-invalid-plate-image --strict` in `MaterialMonospec`
