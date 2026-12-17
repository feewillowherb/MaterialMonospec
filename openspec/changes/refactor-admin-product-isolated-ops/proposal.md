## Why

当前 Admin 控制台把城管（5001）与资源化（5020）的「客户端日志」「客户端更新」混合放在公共「工控机运维」分组下：
- 运维管理资源化项目在「资源化 · 5020」，但查日志或推更新必须跳转到公共分组并手动切换 Tab，心智割裂；
- 从「资源化项目」点击工控机跳转到 `/ops/client-updates?q=<clientId>` 时，页面默认选中 `5001`，导致直接搜不到目标工控机；
- 「客户端日志」在线工控机列表未按 `ProductCode` 隔离，5001 与 5020 混在一起。

## What Changes

- 採用方案 C（单栏按产品独立分组）：移除公共「工控机运维」侧栏分组，`城管 · 5001` 与 `资源化 · 5020` 各自包含独立的「客户端日志」与「客户端更新」菜单入口。
- 路由按产品域彻底隔离：`/urban/client-logs`、`/urban/client-updates`（`productCode = 5001`）与 `/recycle/client-logs`、`/recycle/client-updates`（`productCode = 5020`）；保留 `/ops/client-logs` 与 `/ops/client-updates` 重定向至 `/urban/...` 兼容旧书签。
- `ClientUpdatesView.vue` 与 `ClientLogsView.vue` 统一改为通过路由 `productCode` prop 驱动，移除更新页内的 `5001 / 5020` 手动切换 Tab。
- `ProjectListView.vue` 的「远程日志 / 客户端更新」跨页跳转按当前 `productCode` 指向对应产品域路由。
- 后端 `DeviceStatusHub`、`ClientLogAppService`、`ClientOtaAppService` 与 `AdminBffEndpoints` 补齐按 `productCode` 过滤在线客户端的能力。
- 在 `资源化 · 5020` 分组下新增运营视角「称重记录」页面（`/recycle/weighing`），跨项目查询 `RecycleTransportRecords`，字段与名称对齐 Recycle Web（车牌、运输人、状态、合同、产品、毛/皮/净、出货时间、收货时间、卸点、出货/收货照片）并补充所属项目、市平台同步状态与「重试上报」按钮；在「资源化项目」页行操作增加「称重记录」便捷入口带参直达。

## Capabilities

### New Capabilities

### Modified Capabilities

- `admin-recycle-ota`: 将「页内 Tab 隔离」改为「按产品分组与独立路由隔离」，并补齐在线日志/OTA 客户端按 `productCode` 过滤与跨页直达。

## Impact

- 仅修改 `repos/UrbanManagement`（`UrbanManagement.Core` 与 `UrbanManagement.Admin` 前后端及单元测试）；不涉及数据库迁移、不修改 `MaterialClient`。
