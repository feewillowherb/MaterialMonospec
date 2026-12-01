## Why

项目管理「抓拍机状态」的场地/站点若依赖 DeviceHealth 上报，需客户端改版且与「客户端更新 → 查看配置」不一致；应以已缓存的 ClientConfigSnapshot（与查看配置同源）提供场地/站点。

## What Changes

- 项目状态汇总中 LPR 的 `siteType` / `urbanSiteType` **MUST** 来自 ClientConfigSnapshot 的 `lprDevices`，与 Admin 查看配置相同数据源
- 在线/离线仍可与健康明细按名称或 IP 对齐；**不再**依赖健康快照中的场地/站点字段
- **回滚** MaterialClient DeviceHealth item 上的 `SiteType` / `UrbanSiteType` 上报字段

## Capabilities

### New Capabilities

（无）

### Modified Capabilities

- `admin-vue-workspace`: 工控机明细抓拍机场地/站点改为配置快照同源
- `device-health-polling`: 撤销「LPR 健康明细携带站点与场地」要求

## Impact

- `UrbanManagement`：`DeviceStatusService`、`ProjectIpcStatusAggregator`、Admin BFF `status-summary`
- `MaterialClient`：回滚 DeviceHealth 场地/站点字段
- 有配置快照即可显示场地/站点，不依赖健康上报改版
