## MODIFIED Requirements

### Requirement: AttachmentFile entity for image storage

The system SHALL provide an `AttachmentFile` entity with fields: `Id` (Guid PK), `FileName` (string, max 200), `LocalPath` (string, max 1000), `AttachType` (`AttachType` enum, `short` underlying type, full definition aligned with `MaterialClient.Common.Entities.Enums.AttachType`: `UnmatchedEntryPhoto = 0`, `EntryPhoto = 1`, `ExitPhoto = 2`, `TicketPhoto = 3`, `Lpr = 5`, `UrbanPhoto = 6`, `LprCloseUp = 7`), and `CreationTime` (DateTime, ABP audited; database column `CreationTime`). The entity SHALL map to the `AttachmentFile` database table. The entity MUST NOT expose `AddTime`. UrbanManagement's `AttachType` enum MUST use the same numeric values for shared members.

#### Scenario: AttachmentFile entity creation

- **WHEN** an image is saved to disk during legacy or new client processing
- **THEN** the system SHALL create an `AttachmentFile` record with the file name, relative local path, appropriate `AttachType` enum value, and current timestamp in `CreationTime`

### Requirement: AttachType restricted to Lrp and UrbanPhoto

Although the `AttachType` enum defines all MaterialClient members, UrbanManagement attachment create/upload APIs and `FileService.SaveAndCompressImagesAsync` / `SaveAndCompressImageBytesAsync` SHALL only accept `AttachType.Lpr` (5), `AttachType.LprCloseUp` (7), and `AttachType.UrbanPhoto` (6). `IsUrbanWeighingAttachment` (or equivalent) MUST return true for these three values. Other enum values MUST NOT be persisted via UrbanManagement APIs in this capability.

#### Scenario: Lrp attach type

- **WHEN** an image is saved from a license plate panoramic recognition upload
- **THEN** the `AttachmentFile.AttachType` SHALL be set to `AttachType.Lpr` (5)

#### Scenario: LprCloseUp attach type

- **WHEN** an image is saved from a license plate close-up recognition upload
- **THEN** the `AttachmentFile.AttachType` SHALL be set to `AttachType.LprCloseUp` (7)

#### Scenario: UrbanPhoto attach type

- **WHEN** an urban camera capture image is uploaded
- **THEN** the `AttachmentFile.AttachType` SHALL be set to `AttachType.UrbanPhoto` (6)

#### Scenario: Non-urban attach type rejected at API

- **WHEN** the upload API receives `attachType` of `0`, `1`, `2`, or `3` (or any value other than `5`, `6`, or `7`)
- **THEN** the system SHALL reject the operation with HTTP 400
- **AND** SHALL NOT create `AttachmentFile` records

## ADDED Requirements

### Requirement: snapImages order prefers panoramic then close-up

When UrbanManagement assembles Xiaoshan/Gov `snapImages` for a weighing or passage record that has LPR attachments, the system SHALL order Base64 entries as panoramic (`AttachType.Lpr`) first and plate close-up (`AttachType.LprCloseUp`) second when both exist. Missing slots MUST be omitted rather than padded with duplicates or empty strings. UrbanPhoto MAY appear according to existing Gov sync preference rules and MUST NOT displace the `[Lpr, LprCloseUp]` relative order when both LPR types are present for the dual-LPR payload path.

#### Scenario: Both LPR types present

- **WHEN** a synced record has both `Lpr` and `LprCloseUp` attachment files on disk
- **THEN** `snapImages` SHALL include the panoramic Base64 before the close-up Base64

#### Scenario: Only panoramic LPR present

- **WHEN** a synced record has `Lpr` but no `LprCloseUp`
- **THEN** `snapImages` SHALL include the panoramic image without inventing a second LPR image

### Requirement: Admin labels distinguish panoramic and close-up

Admin photo dialogs and preview DTOs SHALL label `AttachType.Lpr` as「车牌全景」(or equivalent panoramic wording) and `AttachType.LprCloseUp` as「车牌特写」. `UrbanPhoto` labeling remains「现场抓拍」unless an existing product string already differs.

#### Scenario: Weighing photo gallery shows dual LPR labels

- **WHEN** an admin opens weighing photos that include `Lpr` and `LprCloseUp`
- **THEN** the UI SHALL display distinct labels for panoramic and close-up
- **AND** MUST NOT label both as undifferentiated「照片 1 / 照片 2」only
