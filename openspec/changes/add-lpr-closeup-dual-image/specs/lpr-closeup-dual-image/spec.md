## ADDED Requirements

### Requirement: Hikvision ITS extracts scene and plate close-up

When handling `COMM_ITS_PLATE_RESULT`, MaterialClient SHALL extract both the scene panoramic image (`byType == HikItsPictureTypeScene` / 1) and the plate close-up (first non-scene `struPicInfo` entry with `dwDataLen > 0`). Both images that exist MUST be saved to local LPR storage under UrbanMode/Recycle paths that persist LPR attachments. The system MUST NOT duplicate one image to force two slots. Vzvision and legacy `COMM_UPLOAD_PLATE_RESULT` paths MAY omit close-up when the device does not provide a separate plate crop.

#### Scenario: Standard mode receives both ITS images

- **WHEN** Standard mode receives an ITS callback with a scene image and a plate close-up
- **THEN** the callback SHALL retain the existing panoramic capture behavior
- **AND** MUST NOT save a close-up file or publish a close-up path

#### Scenario: ITS returns scene and close-up

- **WHEN** an ITS plate result contains a scene picture and a non-scene picture with non-zero data length
- **THEN** the system SHALL persist the scene image as the panoramic LPR file
- **AND** SHALL persist the non-scene image as the plate close-up file
- **AND** SHALL compress both with the existing LPR JPEG quality policy

#### Scenario: ITS returns only scene

- **WHEN** an ITS plate result contains only a scene picture
- **THEN** the system SHALL persist only the panoramic LPR file
- **AND** MUST NOT invent or copy a close-up file

#### Scenario: Vzvision without separate close-up

- **WHEN** Vzvision recognition succeeds without a dedicated plate crop buffer
- **THEN** the system SHALL continue the recognition flow with panoramic (or sole) image only
- **AND** MUST NOT fail the recognition because close-up is missing

### Requirement: Recognition event carries dual image paths

`LicensePlateRecognizedEventData` SHALL expose `LprImagePath` for the panoramic relative path (existing field) and `LprCloseUpImagePath` for the optional close-up relative path. Consumers MUST treat a null/empty close-up path as absent close-up without aborting weighing or passage creation.

#### Scenario: Dual paths published

- **WHEN** Hikvision ITS recognition saves both scene and close-up files
- **THEN** the published event SHALL set `LprImagePath` to the scene relative path
- **AND** SHALL set `LprCloseUpImagePath` to the close-up relative path

#### Scenario: Close-up path omitted

- **WHEN** only a panoramic file is saved
- **THEN** `LprImagePath` SHALL be set when the file exists
- **AND** `LprCloseUpImagePath` SHALL be null or empty
- **AND** downstream handlers SHALL proceed without requiring close-up

### Requirement: Weighing binds Lpr and LprCloseUp separately

Under UrbanMode (and Recycle flows that bind LPR attachments to weighing/waybill), when creating or updating the weighing-side attachment set from a recognition cycle, the system SHALL create or replace `AttachType.Lpr` from `LprImagePath` and, when present, create or replace `AttachType.LprCloseUp` from `LprCloseUpImagePath`. Replacing one type MUST NOT delete or overwrite the other type's file row.

#### Scenario: Both attachments bound on weigh create

- **WHEN** a weighing record is created and the cycle has both panoramic and close-up relative paths
- **THEN** the system SHALL associate one `AttachmentFile` with `AttachType.Lpr`
- **AND** SHALL associate one `AttachmentFile` with `AttachType.LprCloseUp`
- **AND** both SHALL link to the weighing record

#### Scenario: Close-up absent on weigh create

- **WHEN** a weighing record is created and only `LprImagePath` is present
- **THEN** the system SHALL associate `AttachType.Lpr` only
- **AND** MUST NOT create an empty `LprCloseUp` row

### Requirement: Passage binds Large and Small from dual LPR images

When Urban creates a passage record from LPR recognition, the panoramic attachment id MUST map to `LargeImageAttachmentId` (`AttachType.Lpr`) and the close-up attachment id MUST map to `SmallImageAttachmentId` (`AttachType.LprCloseUp`) when the close-up file exists. `SmallImageAttachmentId` MUST NOT be hard-coded to null when a close-up path is available.

#### Scenario: Passage with dual images

- **WHEN** checkpoint or finished-product recognition provides both panoramic and close-up paths
- **THEN** the passage record SHALL store a non-null `LargeImageAttachmentId` for the panoramic file
- **AND** SHALL store a non-null `SmallImageAttachmentId` for the close-up file

#### Scenario: Passage with panoramic only

- **WHEN** recognition provides only a panoramic path
- **THEN** `LargeImageAttachmentId` SHALL be set
- **AND** `SmallImageAttachmentId` SHALL remain null
