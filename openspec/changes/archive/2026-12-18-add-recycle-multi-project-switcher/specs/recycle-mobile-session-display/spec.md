## ADDED Requirements

### Requirement: PC top-right header displays active ProName and supports multi-project switching

`Shell.vue` SHALL display the active `projectName` (`ProName`) in the top-right header area. When the user has more than one authorized `5020` project, the header SHALL render a searchable project dropdown switcher that posts to `/api/session/switch-project` and reloads the active business view. When the user has exactly one authorized project, it SHALL render a read-only project badge without dropdown controls. When the user has zero authorized projects, the UI SHALL render a clear unassigned-project guidance state instead of triggering unhandled `500` business queries.

#### Scenario: Multi-project user switches project from PC top-right header

- **WHEN** a user with two authorized `5020` projects selects the second project in the top-right switcher
- **THEN** the client SHALL call `POST /api/session/switch-project`
- **AND** the top-right header SHALL update to the new `ProName`
- **AND** the current page (`Transports`, `Vehicles`, `Contracts`, or `Productions`) SHALL reload with the new project's data

### Requirement: Mobile H5 inherits active project on QR login and supports project switching

When PC issues a one-time mobile QR login ticket, the ticket SHALL include the current `activeProId`. After scanning, Mobile H5 SHALL display the active `ProName` on `/m/home` and `/m/profile`, and when multiple authorized projects exist, allow switching projects from the mobile project banner.

#### Scenario: Mobile QR login preserves PC active project

- **WHEN** a PC user switches to project B and generates a mobile QR ticket
- **THEN** scanning the QR code SHALL sign in the mobile session with `active_pro_id = B`
