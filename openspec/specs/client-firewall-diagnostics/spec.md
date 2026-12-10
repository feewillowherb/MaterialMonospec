# client-firewall-diagnostics Specification

## Purpose
TBD - created by archiving change add-client-firewall-network-diagnostics. Update Purpose after archive.
## Requirements
### Requirement: Client read-only Windows inbound firewall probe

The client SHALL provide a read-only Windows inbound firewall probe (`WindowsInboundFirewallProbe`) that inspects active Windows Firewall profiles and inbound rules without requiring administrator privileges. When an active enabled profile contains an explicit inbound `Block` rule matching the current executable or the configured TCP listen port, or enforces default inbound block without any matching inbound `Allow` rule for the executable or TCP listen port, the probe SHALL report `FirewallStatus = "Blocked"` with a concise `FirewallDetail`. When the firewall is disabled on active profiles or inbound traffic for the executable/port is allowed without conflicting `Block` rules, it SHALL report `FirewallStatus = "Ok"`. On unsupported platforms or probe errors, it SHALL report `FirewallStatus = "Unknown"` without throwing.

#### Scenario: Explicit program inbound Block rule overrides Allow rules
- **WHEN** an active Windows Firewall profile (such as `Public`) is enabled
- **AND** an enabled inbound `Block` rule matches `MaterialClient.Urban.exe`
- **AND** an enabled inbound `Allow` rule also exists for the executable or port `9960`
- **THEN** the probe SHALL evaluate `FirewallStatus` as `"Blocked"`
- **AND** `FirewallDetail` SHALL indicate the blocking profile and program Block rule

#### Scenario: Active profile has default inbound block with valid Allow rule and no Block rule
- **WHEN** an active Windows Firewall profile is enabled with default inbound action `Block`
- **AND** an enabled inbound `Allow` rule covers TCP port `9960` (or the executable)
- **AND** no inbound `Block` rule matches the executable or TCP port `9960`
- **THEN** the probe SHALL evaluate `FirewallStatus` as `"Ok"`

#### Scenario: Active profile has default inbound block with no matching Allow rule
- **WHEN** an active Windows Firewall profile is enabled with default inbound action `Block`
- **AND** no enabled inbound `Allow` rule covers the executable or TCP port `9960`
- **THEN** the probe SHALL evaluate `FirewallStatus` as `"Blocked"`

### Requirement: Heartbeat carries optional firewall diagnostics without altering network quality rating

`ClientHeartbeatBackgroundWorker` SHALL refresh the inbound firewall probe on session registration and at the periodic health-probe interval, and SHALL attach `FirewallStatus`, `FirewallDetail`, and `FirewallListenPort` onto `ClientNetworkDiagnosticsPayload` in heartbeats. Firewall status MUST NOT alter the existing `NetworkQualityStatus` (`Good` / `Degraded` / `Poor`) calculation.

#### Scenario: Heartbeat attaches firewall diagnostics to NetworkDiagnostics
- **WHEN** `ClientHeartbeatBackgroundWorker` sends a heartbeat with `NetworkDiagnostics`
- **THEN** `NetworkDiagnostics` SHALL include the latest `FirewallStatus`, `FirewallDetail`, and `FirewallListenPort`
- **AND** `NetworkDiagnostics.Status` SHALL remain determined solely by link quality metrics

### Requirement: UrbanManagement passes through firewall diagnostics and renders hover description

`UrbanManagement.Core` SHALL preserve optional `FirewallStatus`, `FirewallDetail`, and `FirewallListenPort` fields from `ClientHeartbeatDto.NetworkDiagnostics` through Redis `ClientConnectionCacheItem` to `ClientNetworkDiagnosticsSummaryDto`, defaulting to `null` for older clients. `UrbanManagement.Admin` SHALL display an inbound firewall status line inside the network status hover tooltip (`ProjectListView.vue`) whenever `firewallStatus` is present, highlighting `Blocked` states and omitting the line when `firewallStatus` is absent.

#### Scenario: Backend preserves optional firewall fields through cache and summary DTO
- **WHEN** a heartbeat contains `NetworkDiagnostics` with `FirewallStatus = "Blocked"`, `FirewallDetail`, and `FirewallListenPort = 9960`
- **THEN** `ClientNetworkDiagnosticsCacheItem.FromDto` and `ClientNetworkDiagnosticsSummaryDto.FromCacheItem` SHALL preserve those exact fields
- **AND** when those fields are `null` (legacy client), mapping SHALL succeed with `null` values

#### Scenario: Network status hover tooltip displays client inbound firewall text
- **WHEN** the operator hovers over the network status badge in `ProjectListView.vue`
- **AND** `ipc.networkDiagnostics.firewallStatus` is `"Blocked"` or `"Ok"`
- **THEN** the tooltip SHALL render a dedicated line describing the client inbound firewall status (and port/reason when available)
- **AND** when `firewallStatus` is absent (`null` or `undefined`), the tooltip SHALL NOT render that line

