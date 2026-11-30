## ADDED Requirements

### Requirement: Project management separates completed projects

Project management SHALL provide a dedicated 「已竣工」 filter with an independent count and a read-only project list. The list SHALL support existing project search and pagination.

#### Scenario: Completed project reports device data

- **WHEN** a project's synchronized completion flag is true
- **THEN** the project SHALL appear only in 「已竣工」 and SHALL be omitted from 「全部」, online, offline, uninstalled and abnormal counts and lists
- **AND** the completed view SHALL display project information without device detail, weighing, log or sync controls

#### Scenario: BasePlatform corrects project status

- **WHEN** a subsequent catalog pull updates the completion flag to false
- **THEN** the project SHALL leave 「已竣工」 and return to the applicable device-status grouping
