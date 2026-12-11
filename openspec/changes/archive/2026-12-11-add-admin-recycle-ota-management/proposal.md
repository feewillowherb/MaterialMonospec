# Change: Admin 多产品 OTA 管理（支持 Recycle 5020 包源与防错推）

## Why

当前 `UrbanManagement.Admin` 的客户端更新管理（`OtaPackageCatalogService` 与 `ClientUpdatesView.vue`）硬编码了城管端（Urban `5001`）的更新源 `/updates/urban` 与安装包文件名，并将在线客户端与单一包源版本对比。当资源化利用客户端（Recycle `5020`）接入 OTA 后，若不按产品隔离包源与列表，会导致版本号误判及跨产品错推风险。

注：Gateway `/updates/*` 静态包源路由阻断已在 `UrbanManagement` 提交 `a7ef427` 修复，当前已同时支持 `/updates/urban` 与 `/updates/recycle` 静态分发。

## What Changes

1. **按 `productCode` 参数化包源目录（`OtaPackageCatalogService` + `AdminBffEndpoints`）**：
   - `5001`（Urban）→ `/updates/urban`，`PackageId = MaterialClient.Urban`，`MaterialClient.Urban-Installer.exe` / `MaterialClient.Urban-win-Setup.exe`。
   - `5020`（Recycle）→ `/updates/recycle`，`PackageId = MaterialClient.Recycle`，`MaterialClient.Recycle-Installer.exe` / `MaterialClient.Recycle-win-Setup.exe`。
   - `GET /api/admin/client-ota/catalog` 新增可选查询参数 `productCode`（默认 `5001` 保持向后兼容）。
2. **服务端跨产品防错推守卫（`ClientOtaAppService` + `DeviceStatusHub`）**：
   - `TriggerClientOtaInputDto` 新增可选 `ExpectedProductCode`。
   - `TriggerUpdateAsync` 校验目标客户端当前在线的 `ProductCode` 与 `ExpectedProductCode` 一致，且若传入 `FeedUrlOverride`，禁止将 `/updates/urban` 推给 `5020` 或将 `/updates/recycle` 推给 `5001`。
3. **Admin 前端产品 Tab 隔离（`ClientUpdatesView.vue` + `clientOta.ts`）**：
   - 顶部增加产品切换 Tab（`城管端 (5001)` / `资源化利用 (5020)`），切换时重新加载对应产品的包源目录，并按 `productCode` 过滤在线客户端，推送时透传 `expectedProductCode`。

## Capabilities

### New Capabilities

- `admin-recycle-ota`: 定义 Admin 客户端更新页按产品代码（`5001` / `5020`）隔离 Velopack 包源目录、过滤在线客户端与服务端跨产品防错推规则。

## Impact

- **受影响仓库**：仅 `repos/UrbanManagement`（`UrbanManagement.Core`、`UrbanManagement.Admin` 后端与 Vue 前端）。
- **分支策略**：Mode A（Trunk-direct），分支名 `add-admin-recycle-ota-management`。
