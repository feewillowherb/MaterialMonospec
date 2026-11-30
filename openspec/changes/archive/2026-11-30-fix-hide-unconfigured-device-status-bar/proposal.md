## Why

The weighing window currently shows offline indicators for core devices before it knows whether they are configured. An empty deployment also reserves space for the status bar.

## What Changes

- Show the required scale when configured, and show optional devices when their settings enable them and provide the required details.
- Collapse the status bar when its visible device list is empty.
- Keep online/offline reporting for configured devices.

## Capabilities

### Modified Capabilities

- `device-status-bar`: Configuration-based visibility in the shared weighing window.
- `weighing-window-base-control`: Collapse the device status row when empty.
- `materialclient-urban-desktop`: Apply the shared visibility rules to the Urban window.

## Impact

MaterialClient, MaterialClient.Urban, and MaterialClient.Recycle share this behavior through MaterialClient.UI.
