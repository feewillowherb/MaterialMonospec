# Design: MaterialClient.Recycle Velopack OTA

## 1. Feed URL 单一数据源

在 `MaterialClientConfigurationDefaults` 中新增：
- `DefaultOtaRecycleFeedPath = "/updates/recycle"`
- `ResolveOtaFeedUrl(string? explicitFeedUrl, string? urbanManagementBaseUrl, HostProduct product)`：
  - `explicitFeedUrl` 非空时直接返回；
  - 否则 `HostProduct.Recycle` 拼接 `/updates/recycle`，其余拼接 `/updates/urban`。
  - 既有两参重载保持不变，委托 `HostProduct.Urban`。

## 2. Recycle 宿主生命周期与模块初始化

- `MaterialClient.Recycle/Program.cs`：紧接 `HostProductIdentity.Use(HostProduct.Recycle)` 后调用 `VelopackApp.Build().Run()`（Windows 下挂载 `OnBeforeUninstallFastCallback(_ => WindowsAutoStartCleaner.CleanupForCurrentProduct())`）。
- `MaterialClientRecycleModule.ConfigureServices`：
  - 绑定 `SignalRClientOptions`（`ServerUrl` 默认从 `UrbanManagement:BaseUrl` + `/hubs/devicestatus` 派生）；
  - 绑定 `RecycleOtaOptions`（`FeedUrl` 默认从 `UrbanManagement:BaseUrl` + `/updates/recycle` 派生，`AutoCheckEnabled = false` 仅接受 Admin 选择性推送）。
- `MaterialClientRecycleModule.OnApplicationInitializationAsync`：
  - 清理遗留 `.updating.lock`；
  - 当 `Ota:Enabled` 为 true 时注册 `RecycleUpdateBackgroundWorker`；
  - 启动 `IDeviceStatusSignalRClient` 并初始化 `IRecycleOtaControlService`（上报 `ProductCode = 5020` 与当前版本、安装状态，并订阅 `ReceiveOtaTriggerCommand`）。

## 3. 称重空闲门禁

与 Urban 一致：`RecycleUpdateService.TryApplyPendingUpdateAsync` 仅在 `IAttendedWeighingService.GetCurrentStatus() == AttendedWeighingStatus.OffScale` 时写入 `.updating.lock` 并调用 `ApplyUpdatesAndRestart`；称重进行中则推迟至后台轮询空闲时应用。
