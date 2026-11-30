## MODIFIED Requirements

### Requirement: Standardized Packaging and Watchdog Exclusion Scripts

`repos/MaterialClient/scripts/` SHALL provide `pack-urban-ota.ps1` (enforcing `--runtime win-x64` and asserting `appsettings.json` is absent from publish output), and `MaterialClient.Urban.exe` SHALL provide built-in `--watchdog-tick` execution (skipping relaunch while a fresh `.updating.lock` exists under `<InstallDrive>\ProgramData\MaterialClient.Urban\` or fallback paths) and Velopack `OnBeforeUninstallFastCallback` cleanup without depending on external `.ps1` watchdog scripts.

#### Scenario: Built-in watchdog tick skips relaunch during active OTA update lock

- **WHEN** `MaterialClient.Urban.exe --watchdog-tick` runs and `<InstallDrive>\ProgramData\MaterialClient.Urban\.updating.lock` (or fallback `%ProgramData%` / `<InstallRoot>` lock paths) exists within the 10-minute lock timeout window
- **THEN** the process SHALL exit immediately without launching a new `MaterialClient.Urban.exe` instance

#### Scenario: Velopack uninstall removes watchdog task and registry entries

- **WHEN** Velopack invokes `OnBeforeUninstallFastCallback` during `MaterialClient.Urban` uninstallation
- **THEN** the client SHALL delete the `MaterialClient.Urban.Watchdog` Windows Scheduled Task and any legacy `HKCU\Software\Microsoft\Windows\CurrentVersion\Run` value for `MaterialClient.Urban` without blocking uninstallation
