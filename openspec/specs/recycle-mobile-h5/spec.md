# recycle-mobile-h5 Specification

## Purpose
TBD - created by archiving change add-recycle-mobile-h5-and-qr-login. Update Purpose after archive.
## Requirements
### Requirement: PC Web issues short-lived one-time mobile QR login tickets

An authenticated user on `UrbanManagement.Recycle` SHALL be able to request a one-time mobile QR login ticket via `POST /api/mobile-auth/tickets`. The endpoint SHALL return a URL pointing to `/m/auth?ticket=<token>` on the same host along with its expiration time (180 seconds). Opening `/m/auth?ticket=<token>` from a mobile browser SHALL atomically consume the ticket, establish the same `RecycleSessionCookie` session for the issuing user and project, and redirect to `/m/home`.

#### Scenario: Valid ticket signs in mobile browser once

- **WHEN** an authenticated PC session requests `POST /api/mobile-auth/tickets` and a mobile browser opens the returned `/m/auth?ticket=<token>` URL before expiry
- **THEN** the server SHALL sign in the mobile browser with `RecycleSessionCookie`
- **AND** SHALL redirect the mobile browser to `/m/home`
- **AND** a second request with the same ticket SHALL be rejected and redirected to `/login?returnUrl=%2Fm%2Fhome&reason=qr_expired`

#### Scenario: Expired or missing ticket redirects to password login

- **WHEN** a mobile browser opens `/m/auth` with an expired, unknown, or missing ticket
- **THEN** the server SHALL NOT issue a session cookie
- **AND** SHALL redirect to `/login?returnUrl=%2Fm%2Fhome&reason=qr_expired`

#### Scenario: Unauthenticated caller cannot issue tickets

- **WHEN** an unauthenticated request calls `POST /api/mobile-auth/tickets`
- **THEN** the server SHALL return HTTP 401

### Requirement: Same web host serves independent mobile and desktop views with password login

`UrbanManagement.Recycle` SHALL serve both desktop and mobile views from the same web host and SPA. Mobile browsers SHALL be able to sign in with username and password via the existing `/login` page. When a mobile viewport (`<= 768px`) accesses desktop routes without explicitly opting into desktop view, the SPA SHALL redirect to `/m/home`.

#### Scenario: Mobile viewport lands on mobile home after login

- **WHEN** an authenticated mobile browser with viewport width `<= 768px` opens `/`
- **THEN** the SPA SHALL navigate to `/m/home` and render the mobile layout instead of the desktop table shell

#### Scenario: Desktop viewport keeps existing table shell

- **WHEN** an authenticated desktop browser with viewport width `> 768px` opens `/`
- **THEN** the SPA SHALL render the existing desktop `Shell.vue` layout and routes

### Requirement: Mobile home omits manual weighing entry and keeps a lean surface

The mobile home page (`/m/home`) SHALL present entries for 「卸货确认」, 「车运清单」, and 「车辆管理」 together with a bottom tab bar (「主页」 and 「个人中心」). The mobile home page SHALL NOT present a manual 「出货打卡」 entry. Mobile transport views SHALL NOT expose transport deletion, gross weight editing, or contract unit-price / total-amount calculation.

#### Scenario: Mobile home displays three operational entries

- **WHEN** an authenticated user opens `/m/home`
- **THEN** the page SHALL show 「卸货确认」, 「车运清单」, and 「车辆管理」
- **AND** SHALL NOT show 「出货打卡」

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

### Requirement: Mobile transport detail and vehicle management reuse Recycle APIs

The mobile transport list (`/m/transports`) and detail (`/m/transports/:id`) SHALL display received transports with plate search, weighing photo, and all receiving photos (`receivePhotoUrls`). Mobile vehicle management (`/m/vehicles`) SHALL support plate search, newest/oldest sorting, creating, editing (including exact kilogram tare and enabled/disabled status), and deleting vehicles via `/api/vehicles`, without showing vehicle run-status badges or vehicle QR codes.

#### Scenario: Detail page displays weighing and multiple receiving photos

- **WHEN** a user opens `/m/transports/:id` for a received transport with multiple receiving photos
- **THEN** the page SHALL display the weighing photo (if present) and every URL in `receivePhotoUrls`

