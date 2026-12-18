## ADDED Requirements

### Requirement: User-scoped multi-project resolution via BasePlatform PublicApi

`FdSoft.BasePlatform.PublicApi` SHALL expose `GET /api/ProjectCatalog/ListUserProjects` accepting `userId`, `roleProductCode` (default `5041`), and `projectProductCode` (default `5020`). The endpoint SHALL resolve corporations from active `JC_UserRole` rows matching `JC_Role.ProductId == roleProductCode`, directly include project-level corporations (`JC_Corporation.ProId != null`), automatically expand company-level corporations (`JC_Corporation.ProId == null`) to all active child projects where `JC_Corporation.RootCoId == corp.CoId`, and intersect with active `JC_ProductAuthority` rows matching `projectProductCode` and active `JC_Project` rows.

#### Scenario: Company-level role expands authorized 5020 projects

- **WHEN** a user has an active `5041` role on a company-level corporation (`ProId == null`, `CoId = C`) whose `RootCoId = C` has two active projects authorized for `5020`
- **THEN** `ListUserProjects` SHALL return both `5020` projects with their `proId` and `proName`

### Requirement: Recycle session stores and validates active project switching

`UrbanManagement.Recycle` SHALL resolve authorized `5020` projects for the authenticated `userId`, store the active project's `SourceProId` in the signed session cookie (`active_pro_id`), and expose `POST /api/session/switch-project` that verifies the requested `proId` belongs to the user's authorized project set before re-issuing the session cookie.

#### Scenario: Switching to an authorized project updates session context

- **WHEN** an authenticated user with access to projects A and B posts `{ "proId": B }` to `/api/session/switch-project`
- **THEN** the server SHALL re-issue the `Recycle.Session` cookie with `active_pro_id = B`
- **AND** subsequent requests to `/api/transports` and `/api/vehicles` SHALL read and write only project B data

#### Scenario: Switching to an unauthorized project is rejected

- **WHEN** an authenticated user posts a `proId` not in their authorized `5020` project set to `/api/session/switch-project`
- **THEN** the server SHALL return HTTP `403` and keep the existing active project unchanged
