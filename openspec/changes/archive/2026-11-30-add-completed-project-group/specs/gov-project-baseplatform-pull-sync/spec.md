## ADDED Requirements

### Requirement: Catalog pull persists project completion

UrbanManagement SHALL persist an explicitly supplied `isCompleted` on the corresponding project and expose it on the Admin project DTO. New projects without the field SHALL default to false.

#### Scenario: Sync completion or a correction

- **WHEN** a successful pull returns an explicit completion flag for a project
- **THEN** the matching project SHALL reflect that flag without changing the processing rules for authorization, device reporting, weighing intake or background synchronization

#### Scenario: Older catalog omits the flag

- **WHEN** a successful pull returns a project without a completion flag
- **THEN** an existing project SHALL keep its stored completion flag
