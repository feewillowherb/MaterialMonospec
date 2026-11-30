## MODIFIED Requirements

### Requirement: Standardized Packaging and Watchdog Exclusion Scripts

`repos/MaterialClient/scripts/` SHALL provide `pack-urban-ota.ps1` (enforcing `--runtime win-x64` and asserting `appsettings.json` is absent from publish output), `urban-watchdog-tick.ps1` (skipping relaunch while a fresh `.updating.lock` exists under `<InstallDrive>\ProgramData\MaterialClient.Urban\` or fallback paths), and `install-urban-watchdog.ps1` (registering and uninstalling the interactive Windows Scheduled Task watchdog).

#### Scenario: Watchdog tick skips relaunch during active OTA update lock

- **WHEN** `urban-watchdog-tick.ps1` runs and `<InstallDrive>\ProgramData\MaterialClient.Urban\.updating.lock` (or fallback `%ProgramData%` / `<InstallRoot>` lock paths) exists within the lock timeout window
- **THEN** the script SHALL exit without launching `MaterialClient.Urban.exe`
