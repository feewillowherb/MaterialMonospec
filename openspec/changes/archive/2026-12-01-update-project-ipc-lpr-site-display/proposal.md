## Why

项目管理页「项目下工控机明细」的抓拍机状态目前只展示设备名与在线/离线，现场多台 LPR 时难以区分所属场地（工地/消纳）与站点（地磅/卡口/成品），运维需要在状态文案中直接看到这两项。

## What Changes

- 客户端 LPR 健康快照每路明细增加 `siteType`（站点）与 `urbanSiteType`（场地）
- 服务端 `ProjectLprItemDto` / 健康明细解析透传上述字段
- Admin 工控机明细「抓拍机状态」及汇总 tooltip 展示场地、站点中文标签

## Capabilities

### New Capabilities

（无）

### Modified Capabilities

- `device-health-polling`: LPR 结构化健康明细携带站点与场地
- `admin-vue-workspace`: 工控机明细抓拍机状态展示场地与站点

## Impact

- `MaterialClient`：`DeviceEndpointHealthItem`、LPR probe 上报
- `UrbanManagement`：健康明细 DTO、项目状态聚合、Admin `ProjectListView`
