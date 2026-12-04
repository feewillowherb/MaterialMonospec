## MODIFIED Requirements

### Requirement: Upload local attachments before weighing record receive

When `IUrbanServerUploadService.SubmitRecordAsync` runs for a weighing record with `SyncStatus == Pending`, MaterialClient.Urban SHALL upload all associated local attachment files of types `Lpr`, `LprCloseUp`, and `UrbanPhoto` to UrbanManagement before or as part of the same upload transaction, and SHALL pass the returned server `AttachmentFile` Guid values in `UrbanWeighingRecordSubmitDto.AttachmentIds` when calling `ReceiveWeighingRecordAsync`. The default upload transport SHALL be multipart binary (`multipart/form-data`) or Tus as already configured; Base64 JSON upload remains available on the server and as retained client code but is not the default path. Client upload helpers (including Tus clients) MUST accept `AttachType.LprCloseUp` alongside `Lpr` and `UrbanPhoto`.

#### Scenario: Record with LRP and UrbanPhoto uploads then receive

- **WHEN** a pending weighing record has one `Lpr` and two `UrbanPhoto` attachments with valid on-disk files
- **THEN** the client SHALL call the UrbanManagement multipart attachment upload API for each attach type (or batch) with binary image file content
- **AND** SHALL collect all returned Guid values
- **AND** SHALL call `ReceiveWeighingRecordAsync` with `attachmentIds` containing those Guids
- **AND** SHALL NOT send `attachmentIds: null` when local attachments exist and upload succeeded

#### Scenario: Record with panoramic and close-up uploads then receive

- **WHEN** a pending weighing record has one `Lpr` and one `LprCloseUp` with valid on-disk files
- **THEN** the client SHALL upload both attachments with their respective `attachType` values
- **AND** SHALL include both returned Guids in `attachmentIds`

#### Scenario: Record with no attachments

- **WHEN** a pending weighing record has no linked `Lpr`, `LprCloseUp`, or `UrbanPhoto` attachments
- **THEN** the client MAY call `ReceiveWeighingRecordAsync` with `attachmentIds` omitted or null
- **AND** SHALL still upload weighing metadata as today

#### Scenario: Local file missing for one attachment

- **WHEN** an attachment row exists but the normalized local path does not exist on disk
- **THEN** the client SHALL log a warning and skip that file
- **AND** SHALL continue uploading remaining attachments
- **AND** if at least one attachment uploaded successfully, SHALL include successful Guids in `attachmentIds`
