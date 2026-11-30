## MODIFIED Requirements

### Requirement: DeviceStatusBar configuration per app

Each consuming app MUST derive its visible device indicators from the current device configuration. The weighing window MUST collapse the entire device status bar when the visible set is empty.

#### Scenario: No configured devices

- **WHEN** settings are loading or no device has the configuration required to display its status
- **THEN** the weighing window MUST hide the device status bar without reserving layout space.

#### Scenario: Partial device configuration

- **WHEN** only some devices have valid configuration and are enabled where applicable
- **THEN** the status bar MUST show only those devices.
- **AND** the included devices MUST keep their online/offline indicators.

#### Scenario: Required scale is configured

- **WHEN** the required scale configuration is saved and valid
- **THEN** the status bar MUST show its current online/offline state, even when no optional devices are configured.

#### Scenario: Scale has only fallback defaults

- **WHEN** the scale settings have not been saved and the system supplies built-in defaults
- **THEN** the status bar MUST omit the scale indicator.

#### Scenario: Settings change

- **WHEN** settings are saved with a different set of configured or enabled devices
- **THEN** the device status bar MUST refresh the visible set.
