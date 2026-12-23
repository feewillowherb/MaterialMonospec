## MODIFIED Requirements

### Requirement: End-to-end attachment association on receive

When MaterialClient.Urban calls receive with `attachmentIds` produced by the upload endpoint, the system SHALL create `UrbanWeighingRecordAttachment` join rows for both newly created weighing records and duplicate `ClientRecordId` re-submissions, deduplicating against already-linked attachment IDs. Passage receive services (`UrbanCheckpointPassageAppService.ReceiveAsync` and `UrbanFinishedProductPassageAppService.ReceiveAsync`) SHALL apply the same idempotent attachment linking on duplicate `ClientRecordId` re-submissions.

#### Scenario: Receive with uploaded attachment Guids

- **WHEN** `ReceiveAsync` is called with a new `ClientRecordId` and `attachmentIds` containing Guids returned from the upload endpoint
- **THEN** the system SHALL insert the `UrbanWeighingRecord`
- **AND** SHALL create one `UrbanWeighingRecordAttachment` per Guid
- **AND** government sync worker SHALL later be able to read those files from `FilesPhysicalPath`-resolved storage

#### Scenario: Duplicate receive links newly uploaded attachment Guids

- **WHEN** `ReceiveAsync` is called with an existing `ClientRecordId` and a non-empty `attachmentIds` list (for example after late LPR binding or manual edit)
- **THEN** the system SHALL update the existing `UrbanWeighingRecord` fields via `ApplyDuplicateReceive`
- **AND** SHALL invoke `LinkAttachmentsAsync` to link every new attachment Guid not already associated with that record
- **AND** MUST NOT create duplicate `UrbanWeighingRecordAttachment` rows for Guids already linked
