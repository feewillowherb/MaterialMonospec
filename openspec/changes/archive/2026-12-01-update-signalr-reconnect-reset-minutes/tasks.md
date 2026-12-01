## 1. Options and defaults (MaterialClient)

- [x] 1.1 Rename `SignalRClientOptions.ReconnectResetHours` → `ReconnectResetMinutes` (default `30`); update XML docs
- [x] 1.2 Replace `MaterialClientConfigurationDefaults.DefaultUrbanSignalRReconnectResetHours` with `DefaultUrbanSignalRReconnectResetMinutes = 30`
- [x] 1.3 Update `MaterialClientUrbanModule` to assign `ReconnectResetMinutes` from the new constant before `SignalR` Bind

## 2. Reconnect loop behavior

- [x] 2.1 In `DeviceStatusSignalRClient.ReconnectLoopAsync`, use `Math.Max(15, ReconnectResetMinutes)` and `TimeSpan.FromMinutes(...)`; update log messages to minutes
- [x] 2.2 Remove remaining references to `ReconnectResetHours` / hour-based reset comments in MaterialClient

## 3. Verify

- [x] 3.1 Confirm no `appsettings` / secret still documents or sets `ReconnectResetHours`
- [x] 3.2 Build MaterialClient.Urban (or Common + Urban) to ensure compile success
