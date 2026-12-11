# recycle-web-persistence-api Delta Specification

## MODIFIED Requirements

### Requirement: Transport list shows stored trip facts

The transport page SHALL show `WeighedAt` as 「出货时间」, the weighing photo column as 「出货照片」, the weighing summary section as 「出货记录」, the stored `TransporterName` snapshot, and `UnloadPoint` as 「卸点」. `WeighedAt` SHALL use the same `Asia/Shanghai` display rule as vehicle creation time when its kind is UTC, and SHALL keep an unspecified clock time unchanged. Status SHALL be 「待补皮重」 when tare is missing, 「待收货」 when the row is weighed and `ReceivingTime` is empty, and 「已收货」 when `ReceivingTime` is present. The page SHALL NOT show the old phase filter, the transport batch-report button, or the selection column used only by that button.

#### Scenario: Weighed row waiting for receipt

- **WHEN** a transport row has a tare and no `ReceivingTime`
- **THEN** the list status is 「待收货」
- **AND** 出货时间 shows `WeighedAt`
- **AND** 卸点 shows `UnloadPoint`

#### Scenario: Transport batch report control is absent

- **WHEN** an authenticated user opens 运输清单
- **THEN** the page has no phase filter, no 批量上报 button, and no selection column

## ADDED Requirements

### Requirement: Transport list exposes all receiving proof photo URLs

`GET /api/transports` SHALL include `receivePhotoUrls` containing the ordered list of attachment URLs for all `ReceivingProof` attachments linked to each transport row, while retaining `receivePhotoUrl` as the first receiving photo URL (or null when none exists) for backward compatibility.

#### Scenario: Transport row has multiple receiving photos

- **WHEN** a transport row has two `ReceivingProof` attachments uploaded via `POST /api/transports/{id}/photos`
- **THEN** `GET /api/transports` SHALL return both attachment URLs in `receivePhotoUrls`
- **AND** `receivePhotoUrl` SHALL equal the first URL in `receivePhotoUrls`

#### Scenario: Transport row has no receiving photo

- **WHEN** a transport row has no `ReceivingProof` attachments
- **THEN** `GET /api/transports` SHALL return an empty array for `receivePhotoUrls`
- **AND** `receivePhotoUrl` SHALL be null

### Requirement: Vehicle plate numbers are unique per project and toggleable on desktop

`RecycleVehicleAppService` SHALL reject creating or updating a vehicle when another non-deleted vehicle in the same project already uses the same plate number (case-insensitive after trimming), returning `RECYCLE:VEHICLE_DUPLICATE`. The desktop vehicle page (`Vehicles.vue`) SHALL provide an enable/disable switch in both the table row and the create/edit dialog, and SHALL display server validation error messages on save failure.

#### Scenario: Duplicate plate number is rejected on create

- **WHEN** a user attempts to create a vehicle with a plate number that already exists in the current project
- **THEN** the service SHALL reject the request with `RECYCLE:VEHICLE_DUPLICATE`
- **AND** no duplicate vehicle row SHALL be inserted

#### Scenario: Desktop vehicle switch updates enabled status

- **WHEN** a user toggles the enable/disable switch on a vehicle row in `Vehicles.vue`
- **THEN** the page SHALL send `PUT /api/vehicles/{id}` with the updated `isEnabled` value
- **AND** the vehicle's enabled state SHALL persist
