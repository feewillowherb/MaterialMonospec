## MODIFIED Requirements

### Requirement: WeighingWindowBase UserControl layout structure
MaterialClient.UI SHALL provide a `WeighingWindowBase` UserControl with a 4-row Grid layout: header bar (Row 0), weight area content slot (Row 1), main content slot (Row 2), and device status bar (Row 3).

#### Scenario: Four-row Grid structure
- **WHEN** WeighingWindowBase is rendered
- **THEN** Row 0 SHALL be a header bar with `Background="{DynamicResource PrimaryBlue}"`
- **AND** Row 1 SHALL contain a ContentPresenter bound to the `WeightAreaContent` dependency property
- **AND** Row 2 SHALL contain a ContentPresenter bound to the `MainContent` dependency property
- **AND** Row 3 SHALL contain a `DeviceStatusBar` bound to the `DeviceStatuses` and `CameraStatusDetails` dependency properties
- **AND** Row 3 SHALL consume no layout space when no device status indicators are available

#### Scenario: Header bar three-column layout
- **WHEN** the header bar (Row 0) is rendered
- **THEN** it SHALL use a 3-column Grid (Auto, *, Auto)
- **AND** Column 0 SHALL contain a ContentPresenter bound to `HeaderLeftContent` DP (logo/title area)
- **AND** Column 1 SHALL contain a ContentPresenter bound to `MenuItems` DP (center menu area)
- **AND** Column 2 SHALL contain minimize and close buttons using `titlebar-minimize-button` and `titlebar-close-button` style classes
