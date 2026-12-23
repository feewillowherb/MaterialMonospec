# Fix Duplicate Receive Attachment Linking & Vzvision Invalid-Plate Image Retention

## Why

Production logs from `MaterialClient.Urban` 2.0.5 show two chained defects causing weighing records to appear without photos in UrbanManagement:
1. When a weighing record is initially submitted with `AttachmentCount=0` and later re-submitted via `ReceiveAsync` with uploaded `AttachmentIds` (e.g. after late LPR plate recognition or manual edit), `UrbanWeighingRecordAppService.ReceiveAsync` (and both passage `ReceiveAsync` services) updates the existing record and returns early without calling `LinkAttachmentsAsync` / `LinkAsync`, leaving uploaded attachments unlinked.
2. When a Vzvision LPR camera returns an invalid/empty plate placeholder (such as `_无_`) during `OnPlateInfo`, `VzvisionLprService` returns early before saving `pImgFull`, unlike `HikvisionLprService` which retains the full-scene LPR image and publishes an empty-plate event.

## What Changes

- **UrbanManagement (`repos/UrbanManagement`)**:
  - Link `input.AttachmentIds` (idempotently via existing deduplicating `LinkAttachmentsAsync` / `LinkAsync`) inside the duplicate `ClientRecordId` branch of `UrbanWeighingRecordAppService.ReceiveAsync`, `UrbanCheckpointPassageAppService.ReceiveAsync`, and `UrbanFinishedProductPassageAppService.ReceiveAsync`.
  - Add unit tests verifying duplicate `ReceiveAsync` links newly supplied `AttachmentIds` and deduplicates already linked IDs.
- **MaterialClient (`repos/MaterialClient`)**:
  - Update `VzvisionLprService.OnPlateInfo` to align with `HikvisionLprService`: resolve device config first, attempt `TrySaveVzLprAttachment` even when the recognized plate is empty/invalid (e.g. `_无_`), and when an image is saved publish `LicensePlateRecognizedEventData` with `PlateNumber = string.Empty` and `LprImagePath`.
  - Add unit tests in `VzvisionLprAttachmentTests` verifying invalid-plate callbacks persist JPEG images and publish empty-plate events when image data is present, and skip publishing when no image is present.

## Capabilities

### Modified Capabilities
- `urban-weighing-api`: Require duplicate `ReceiveAsync` calls carrying `attachmentIds` to idempotently link attachments to the existing record (and consistently across passage receive services).
- `vzvision-lpr-sdk`: Require invalid/empty plate callbacks carrying `pImgFull` to retain the encoded LPR JPEG and publish an empty-plate recognition event with `LprImagePath`.

## Impact

- **Sub-repositories affected**: `repos/UrbanManagement`, `repos/MaterialClient`.
- **Database / Wire contract**: No schema migration or DTO contract breaking change; uses existing deduplicated join-table link methods.
