# Change: MaterialClient.Recycle 接入 Velopack OTA 更新与远程控制

## Why

`MaterialClient.Urban`（`5001`）已具备 Velopack 安装包、称重空闲门禁、SignalR 在线状态上报及 Admin 远程选择性推送更新的能力；而 `MaterialClient.Recycle`（`5020`）尚未引入 Velopack 启动钩子与 OTA 协调服务，无法从 `/updates/recycle` 接收更新或在 Admin 的资源化利用 OTA 页面中集中管控。

## What Changes

1. **Common 共享配置与上报模型扩展**：
   - `MaterialClientConfigurationDefaults` 新增 `DefaultOtaRecycleFeedPath = "/updates/recycle"` 与按 `HostProduct` 派生 Feed URL 的 `ResolveOtaFeedUrl(..., HostProduct)` 重载。
   - `ClientOtaStatusReport` 新增 `ProductCode`（默认 `5001`，Recycle 上报 `5020`），使服务端准确区分产品通道。
2. **MaterialClient.Recycle 接入 Velopack 与 OTA 协调**：
   - `MaterialClient.Recycle.csproj` 引入 `Velopack`，`Program.cs` 在单实例 Mutex 之前执行 `VelopackApp.Build().Run()`（含卸载前清理自启动回调）。
   - 新增 `RecycleOtaOptions`、`RecycleUpdateService`（含称重空闲门禁 `OffScale` 与 `.updating.lock`）、`RecycleOtaControlService`（对接 `IDeviceStatusSignalRClient` 上报 `ProductCode = 5020` 并响应 `ReceiveOtaTriggerCommand`）、`RecycleUpdateBackgroundWorker`。
   - `MaterialClientRecycleModule` 绑定 `SignalR` 与 `Ota` 配置并在启动时初始化 SignalR 与 OTA 协调。

## Capabilities

### New Capabilities

- `recycle-client-velopack-ota`: 定义 `MaterialClient.Recycle` 的 Velopack 生命周期钩子、`/updates/recycle` 默认更新源派生、称重空闲门禁以及 `ProductCode = 5020` 的 SignalR OTA 状态上报与远程推送响应。

## Impact

- **受影响仓库**：仅 `repos/MaterialClient`（`MaterialClient.Common`、`MaterialClient.Recycle` 及单元测试）。
- **分支策略**：Mode A（Trunk-direct），分支名 `add-recycle-client-velopack-ota`。
