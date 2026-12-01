## 1. Server aggregation

- [x] 1.1 Add `GetClientLprConfigsByClientIdAsync` (or equivalent) on `IDeviceStatusService` reading config snapshot cache
- [x] 1.2 Update `ProjectIpcStatusAggregator` to fill LPR site/station from config; prefer config-driven items when snapshot exists
- [x] 1.3 Wire Admin BFF `status-summary` to load configs and pass into Aggregate

## 2. Roll back client DeviceHealth site fields

- [x] 2.1 Remove `SiteType` / `UrbanSiteType` from `DeviceEndpointHealthItem` and LPR probe
- [x] 2.2 Drop unused site fields from server `DeviceEndpointHealthDto`

## 3. Verify

- [x] 3.1 Build UrbanManagement.Core / Admin host compile
