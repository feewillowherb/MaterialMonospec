# Design: Admin 多产品 OTA 管理

## 1. 产品通道映射

新增命名 `record` `OtaProductChannel(int ProductCode, string FeedRelativePath, string DefaultPackageId, string InstallerFileName, string SetupFileName)`，由 `OtaPackageCatalogService.ResolveChannel(int productCode)` 解析：

- `5001`（默认）：`/updates/urban`，`MaterialClient.Urban`，`MaterialClient.Urban-Installer.exe`，`MaterialClient.Urban-win-Setup.exe`
- `5020`：`/updates/recycle`，`MaterialClient.Recycle`，`MaterialClient.Recycle-Installer.exe`，`MaterialClient.Recycle-win-Setup.exe`
- 其他未注册 `productCode`：返回 `IsAvailable = false` 与明确错误消息。

## 2. 防错推校验（`ClientOtaAppService`）

- `DeviceStatusHub.TryGetOnlineOtaClient(string clientId)` 返回完整的 `OnlineClientOtaDto`（含 `ConnectionId` 与 `ProductCode`）。
- `ClientOtaAppService.TriggerUpdateAsync` 校验：
  1. 若 `input.ExpectedProductCode.HasValue && client.ProductCode != input.ExpectedProductCode.Value`，拒绝下发；
  2. 若 `feedUrlOverride` 非空：
     - 目标 `client.ProductCode == 5020` 且 URL 路径含 `/updates/urban` → 拒绝；
     - 目标 `client.ProductCode == 5001` 且 URL 路径含 `/updates/recycle` → 拒绝。

## 3. Admin 前端（`ClientUpdatesView.vue`）

- 顶部增加产品切换分段按钮/Tab：`5001`（城管端）与 `5020`（资源化利用），支持从 URL `?productCode=5020` 初始化。
- 切换产品时调用 `getOtaCatalog(selectedProductCode)`；`filteredClients` 先按 `(c.productCode ?? 5001) === selectedProductCode` 过滤，再按关键字过滤。
- `triggerClientOtaUpdate` 传入 `expectedProductCode: selectedProductCode`。
