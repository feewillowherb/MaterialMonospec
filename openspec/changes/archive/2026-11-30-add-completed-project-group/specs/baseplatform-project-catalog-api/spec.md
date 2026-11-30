## ADDED Requirements

### Requirement: Project catalog reports completion from BasePlatform

The project catalog SHALL return `isCompleted` from the BasePlatform project status for each item matching the existing catalog criteria.

#### Scenario: Completed project with expired authorization

- **WHEN** a project otherwise matches catalog criteria, its status is 2, and its authorization has expired
- **THEN** the project SHALL remain in the catalog and its `isCompleted` SHALL be true

#### Scenario: Project without completed status

- **WHEN** a matching project has a status other than 2 or has no status value
- **THEN** its `isCompleted` SHALL be false
