# materialclient-urban-desktop Specification Delta

## MODIFIED Requirements

### Requirement: Urban 配置模式

MaterialClient.Urban 2.0 MUST use `UrbanMode = 201` and `ProductCode.UrbanV2 = 5002`, MUST NOT support `5001` or other `WeighingMode` values. Configuration SHALL be queried via `ISettingsService`.

#### Scenario: Urban 2.0 mode and product code identification

- **WHEN** MaterialClient.Urban 2.0 queries current `WeighingMode` and product code
- **THEN** `WeighingMode` SHALL return `UrbanMode (201)`
- **AND** `GetProductCodeAsync()` SHALL return `ProductCode.UrbanV2 (5002)`
- **AND** online activation requests SHALL send `ProductCode = 5002`

## ADDED Requirements

### Requirement: Weighing and passage uploads include SiteName snapshot

MaterialClient.Urban 2.0 SHALL include the local `LicenseInfo.SiteName` snapshot on weighing record uploads (`UrbanWeighingRecordSubmitDto`) and passage record uploads (`UrbanPassageSubmitDto`). UrbanManagement SHALL persist the received `SiteName` snapshot on the corresponding record.

#### Scenario: Weighing record upload snapshots local SiteName

- **WHEN** `UrbanServerUploadService` submits a pending weighing record while `LicenseInfo.SiteName` is `"北门地磅"`
- **THEN** `UrbanWeighingRecordSubmitDto.SiteName` SHALL be `"北门地磅"`
- **AND** UrbanManagement SHALL store `"北门地磅"` on the persisted weighing record

#### Scenario: Passage record upload snapshots local SiteName

- **WHEN** `UrbanPassageUploadService` submits a pending passage record while `LicenseInfo.SiteName` is `"东门卡口"`
- **THEN** `UrbanPassageSubmitDto.SiteName` SHALL be `"东门卡口"`
- **AND** UrbanManagement SHALL store `"东门卡口"` on the persisted passage record

### Requirement: Multi-IPC approval broadcast ignores non-local records

When multiple MaterialClient.Urban 2.0 instances operate under the same `ProId` and receive a `WeighingRecordApproved` SignalR broadcast for that `ProId` group, each instance SHALL check whether `ClientRecordId` belongs to a local record and MUST silently ignore messages targeting records created on other industrial PCs.

#### Scenario: Approval broadcast for another IPC is silently ignored

- **WHEN** IPC-1 and IPC-2 are both connected under the same `ProId`
- **AND** UrbanManagement broadcasts `WeighingRecordApproved` for a `ClientRecordId` created by IPC-1
- **THEN** IPC-1 SHALL apply the approval update and ACK normally
- **AND** IPC-2 SHALL NOT throw an error, SHALL NOT mutate unrelated records, and SHALL NOT send a spurious ACK
