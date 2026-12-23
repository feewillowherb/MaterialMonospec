# Design: Duplicate Receive Attachment Linking & Vzvision Invalid-Plate Image Retention

## Context

In `MaterialClient.Urban`, late LPR binding updates a weighing record's local LPR attachment and re-queues `UrbanWeighingExtension.SyncStatus` to `Pending`. On the second sync, `UrbanAttachmentSyncService` uploads the LPR image to `/api/urban-attachment/upload-multipart` and passes the returned `AttachmentIds` to `POST /api/app/urban-weighing-record/receive` with the same `ClientRecordId`.

## Key Decisions

1. **Idempotent attachment linking on duplicate `ReceiveAsync` (`UrbanManagement`)**
   - `UrbanWeighingRecordAppService.LinkAttachmentsAsync` and `UrbanCheckpointPassageAppService`/`UrbanFinishedProductPassageAppService.LinkAsync` already query existing join rows and skip already-linked `AttachmentFileId`s.
   - Calling the link helper inside the `existing != null` branch when `input.AttachmentIds is { Count: > 0 }` is strictly additive and idempotent, preserving existing attachments while attaching newly uploaded ones.
2. **Invalid-plate image retention in `VzvisionLprService` (`MaterialClient`)**
   - Move `_handleToIp` / `_configs` lookup before plate validation in `OnPlateInfo` so device identity is always known.
   - Save `pImgFull` via `TrySaveVzLprAttachment` even when `license` is empty or fails `PlateNumberValidator.IsValidChinesePlateNumber` (using `"unknown"` or sanitized plate prefix for invalid placeholders such as `_无_`).
   - If `!isValidPlate`: log warning with raw plate and saved path; if `lrpPath` is non-empty, publish `LicensePlateRecognizedEventData` with `PlateNumber = string.Empty`, `ColorType = null`, `PlateColor = null`, `LprImagePath = lrpPath`; otherwise skip publishing.
   - Matches `HikvisionLprService.ProcessRecognizedPlate` and works seamlessly with `CycleLprCandidate` priority (a later valid-plate image still supersedes an earlier empty-plate image).

## Risks & Trade-offs

- **Extra saved images on repeated `_无_` triggers**: Consistent with existing Hikvision behavior and existing dated `Lpr/{yyyy}/{MM}/{dd}/` retention cleanup.
- **Duplicate linking on already-linked attachments**: Deduplicated in `LinkAttachmentsAsync` / `LinkAsync` via `HashSet<Guid>` against existing join rows.
