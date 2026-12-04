## ADDED Requirements

### Requirement: Passage SmallImage uses LprCloseUp attachment

When MaterialClient.Urban creates an `UrbanPassageRecord` from LPR recognition, the handler MUST persist the panoramic capture as `LargeImageAttachmentId` with `AttachType.Lpr` and, when a close-up path is present, persist the close-up as `SmallImageAttachmentId` with `AttachType.LprCloseUp`. Passage upload and server-facing queries that already expose large/small attachment ids MUST include the small id when set. Dedicated list tabs MAY continue showing only the large photo.

#### Scenario: Handler fills SmallImageAttachmentId

- **WHEN** passage LPR handling receives a non-empty close-up image path
- **THEN** the system MUST insert an `AttachmentFile` with `AttachType.LprCloseUp`
- **AND** MUST set `UrbanPassageRecord.SmallImageAttachmentId` to that file id
- **AND** MUST NOT pass a hard-coded null for small image when the close-up path exists

#### Scenario: Upload carries small attachment id

- **WHEN** a pending passage record with both large and small attachment ids is uploaded
- **THEN** the client MUST include both attachment ids in the UrbanManagement passage ingest payload according to the existing Large/Small fields or `AttachmentIds` contract
- **AND** MUST NOT drop the small id solely because list UI shows only the large photo
