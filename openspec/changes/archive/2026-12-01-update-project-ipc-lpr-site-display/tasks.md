## 1. MaterialClient health payload

- [x] 1.1 Add optional `SiteType` / `UrbanSiteType` to `DeviceEndpointHealthItem`
- [x] 1.2 LPR probe: pass `config.SiteType` / `config.UrbanSiteType` into health items

## 2. UrbanManagement aggregation

- [x] 2.1 Extend `DeviceEndpointHealthDto` and `ProjectLprItemDto` with site fields; map in aggregator
- [x] 2.2 Extend Admin `ProjectLprItemDto` TS type; format 场地/站点 in `ProjectListView` detail + tooltip

## 3. Verify

- [x] 3.1 Build MaterialClient.Common and UrbanManagement.Core (or Admin) to confirm compile
