## Context

Admin 控制台服务城管（`5001`）与资源化利用（`5020`）两套工控产品。`ProjectListView.vue` 已采用 `productCode` prop + 独立路由隔离，但「客户端日志」与「客户端更新」仍停留在公共 `/ops/*` 路由，造成导航割裂与跨页跳转断链。

## Goals / Non-Goals

**Goals**
- 侧栏取消「工控机运维」公共组，`城管 · 5001` 与 `资源化 · 5020` 各自拥有独立的项目、日志与更新入口（方案 C）。
- 路由与视图组件全部由 `productCode` prop 驱动，彻底移除 `ClientUpdatesView.vue` 的页内产品 Tab。
- 在线日志客户端与在线 OTA 客户端查询均支持 `productCode` 参数，按产品域隔离。
- `ProjectListView.vue` 的跨页排查链接按 `productCode` 直达对应域的日志/更新页。

**Non-Goals**
- 不改造已缓存日志的物理磁盘目录结构（保留现有 `ClientLogs/` 兼容历史缓存）。
- 不修改客户端 SignalR 协议签名（复用 `RegisterSession` 已上报的 `ProductCode` 与 `_connectionProIdMap` 映射，缺省归 `5001`）。

## Decisions

1. **侧栏与路由**：
   - `城管 · 5001`：`/urban/projects`、`/urban/weighing`、`/urban/checkpoint-passage`、`/urban/finished-product-passage`、`/urban/weighing-approval`、`/urban/client-logs`、`/urban/client-updates`。
   - `资源化 · 5020`：`/recycle/projects`、`/recycle/client-logs`、`/recycle/client-updates`。
   - `/ops/client-logs` → 重定向 `/urban/client-logs`；`/ops/client-updates` → 重定向 `/urban/client-updates`。
2. **日志客户端 ProductCode 归属**：
   - `DeviceStatusHub.LogCapabilityRegistration` 新增 `ProductCode` 字段；
   - `RegisterSession` 写入 `DeviceStatusService.NormalizeProductCode(hello.ProductCode)`；
   - 旧版 `RegisterLogCapability` 优先从 `_connectionProIdMap` 获取该连接的 `ProductCode`，缺失时默认 `5001`；
   - `ClientInfoDto` 新增 `ProductCode` 字段；`DeviceStatusHub.GetAllLogCapabilities(int? productCode = null)` 与 `IClientLogAppService.GetOnlineClientsAsync(int? productCode = null)` 支持可选过滤。
3. **OTA 在线客户端过滤**：
   - `IClientOtaAppService.GetOnlineClientsAsync(int? productCode = null)` 与 `GET /api/admin/client-ota/online-clients?productCode=...` 支持可选过滤，前端传当前路由的 `productCode`。
