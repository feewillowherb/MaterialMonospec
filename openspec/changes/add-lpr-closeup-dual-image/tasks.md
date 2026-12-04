## 1. Enum and UrbanManagement whitelist

- [x] 1.1 Add `AttachType.LprCloseUp = 7` to MaterialClient `AttachType` and UrbanManagement `AttachType` with matching numeric value
- [x] 1.2 Extend `IsUrbanWeighingAttachment` (and FileService / multipart / Tus / controller validation messages) to accept `Lpr` / `LprCloseUp` / `UrbanPhoto`
- [x] 1.3 Update UrbanManagement unit tests for attach-type accept/reject matrix

## 2. Hikvision dual capture and event

- [x] 2.1 In `HikvisionLprService.HandleItsPlateResult`, extract scene (`byType == 1`) and first non-scene close-up; save both via existing LPR compression path (named `record` for dual buffers; no tuple)
- [x] 2.2 Add `LprCloseUpImagePath` to `LicensePlateRecognizedEventData`; set both paths in `ProcessRecognizedPlate` / publishers
- [x] 2.3 Update Urban/Recycle test inject MinimalWebHost endpoints to optionally accept close-up path

## 3. Passage Large / Small binding (Urban)

- [x] 3.1 `UrbanPassageLprHandler`: create `Lpr` → Large and `LprCloseUp` → Small; stop hard-coding Small as null
- [x] 3.2 Ensure passage query/upload paths include `SmallImageAttachmentId` when set

## 4. Weighing attachment binding (Urban + Recycle shared)

- [x] 4.1 Update `AttachmentService` / weighing create side-effects so `Lpr` and `LprCloseUp` upsert independently (no cross-type overwrite)
- [x] 4.2 Wire recognition-cycle paths so both relative paths become weighing attachments under UrbanMode
- [x] 4.3 Recycle sync photo-type lists: include `LprCloseUp` where LPR images are aggregated; keep EntryPhoto priority ahead of LPR

## 5. Client upload to UrbanManagement

- [x] 5.1 Expand Urban sync attach-type arrays and Tus client guards to allow `LprCloseUp`
- [x] 5.2 Confirm `AttachmentIds` / passage Large+Small upload carries close-up Guids on success

## 6. Admin display and Gov snapImages

- [x] 6.1 Label `Lpr` as「车牌全景」and `LprCloseUp` as「车牌特写」in preview/gallery DTOs and photo dialogs
- [x] 6.2 Assemble `snapImages` as `[Lpr?, LprCloseUp?]` without padding missing slots

## 7. Verification

- [x] 7.1 Build MaterialClient Urban/Recycle and UrbanManagement affected projects
- [x] 7.2 Run UrbanManagement attach-type / related unit tests
- [ ] 7.3 Manual or pipeline smoke: ITS dual-frame fixture → local dual files → upload → Admin shows two labeled LPR images
