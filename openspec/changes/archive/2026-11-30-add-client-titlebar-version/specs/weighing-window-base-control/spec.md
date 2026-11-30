## ADDED Requirements

### Requirement: Running client version in the title bar

The Urban and Recycle default weighing windows MUST display the running client's version immediately to the left of the minimize button in the shared title bar.

#### Scenario: Client starts

- **WHEN** the Urban or Recycle default weighing window opens
- **THEN** the title bar SHALL display the executable's build version prefixed with `v`.
- **AND** the version SHALL remain visible when the device status bar is hidden.

#### Scenario: Standalone installer version

- **WHEN** a standalone Urban or Recycle installer is built
- **THEN** the installer SHALL use the executable's version metadata for its application version.
