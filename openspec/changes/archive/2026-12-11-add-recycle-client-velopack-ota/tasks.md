# Implementation Tasks: add-recycle-client-velopack-ota

> **Git Workflow**: Mode A (Trunk-direct) — 分支 `add-recycle-client-velopack-ota`。

- [x] 1.1 更新 `MaterialClient.Common/Configuration/MaterialClientConfigurationDefaults.cs`：新增 `DefaultOtaRecycleFeedPath` 与按 `HostProduct` 派生的 `ResolveOtaFeedUrl` 重载
- [x] 1.2 更新 `MaterialClient.Common/Models/ClientOtaStatusReport.cs`：新增 `ProductCode` 字段（默认 `5001`）
- [x] 1.3 更新 `MaterialClient.Recycle/MaterialClient.Recycle.csproj` 引入 `Velopack`，并在 `Program.cs` 中接入 `VelopackApp.Build().Run()`
- [x] 1.4 在 `MaterialClient.Recycle` 新增 `RecycleOtaOptions`、`RecycleUpdateService`、`RecycleOtaControlService`（上报 `ProductCode = 5020`）与 `RecycleUpdateBackgroundWorker`，并在 `MaterialClientRecycleModule` 完成配置与初始化
- [x] 1.5 编写单元测试验证 `ResolveOtaFeedUrl(..., HostProduct.Recycle)`
- [x] 1.6 构建 `MaterialClient.Recycle`、运行单元测试并通过 `openspec validate add-recycle-client-velopack-ota --strict`
