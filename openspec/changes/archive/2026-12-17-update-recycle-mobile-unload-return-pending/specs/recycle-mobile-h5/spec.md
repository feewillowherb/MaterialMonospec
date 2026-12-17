## MODIFIED Requirements

### Requirement: Mobile unload workflow supports plate replacement, contract cascade, and 1-3 required watermarked photos

The mobile pending list (`/m/pending`) SHALL list unreceived transports showing `待收货` or `待补皮重` and plate search. The mobile unload page (`/m/unload/:id`) SHALL allow searching and selecting an enabled project vehicle (`GET /api/vehicles?enabledOnly=true`) to replace or assign the plate, searching contracts by buyer to cascade contract number, unload point, and product line, editing receiving time, and attaching 1 to 3 receiving proof photos. Submitting without at least one receiving photo SHALL be blocked. Selected photos SHALL be compressed and stamped with a capture timestamp via browser Canvas before upload to `POST /api/transports/{id}/photos` (`purpose=receive`). After receiving details and proof photos are submitted successfully, `/m/unload/:id` SHALL navigate back to the mobile pending list (`/m/pending`) so operators can continue processing remaining unreceived transports.

#### Scenario: Submit blocked when no receiving photo is attached

- **WHEN** a user selects a contract and product on `/m/unload/:id` and taps submit without uploading any receiving photo
- **THEN** the page SHALL block submission and prompt the user to upload at least one receiving photo

#### Scenario: Unload submits details, uploads multiple photos, and returns to pending list

- **WHEN** a user completes `/m/unload/:id` with a valid plate, contract, product, receiving time, and 2 receiving photos
- **THEN** the page SHALL submit `PUT /api/transports/{id}` and upload both compressed watermarked photos to `POST /api/transports/{id}/photos` with `purpose=receive`
- **AND** the page SHALL navigate to `/m/pending` instead of `/m/transports`
- **AND** the completed transport SHALL no longer appear in 「待卸货列表」 and SHALL appear in 「车运清单」 with both receiving photos viewable in detail
