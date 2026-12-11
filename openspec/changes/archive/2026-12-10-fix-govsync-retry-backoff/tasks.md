# Tasks: fix-govsync-retry-backoff

> 分支模式：Mode A（Trunk-direct），主仓与 `repos/UrbanManagement` 须在首次改代码前切至同名分支 `fix-govsync-retry-backoff`。不修复历史数据。

## 1. Retry Policy & GovSync Managers (`repos/UrbanManagement`)

- [x] 1.1 新增 `UrbanManagement.Core/Services/GovSyncRetryPolicy.cs`，定义 `GovSyncRetryCandidate` record、`GetRetryDelay`、`IsDueForRetry` 与 `SelectDueIds`。
- [x] 1.2 更新 `GovSyncManager.cs`：`catch (Exception)` 改为 `RetryCount + 1`（不一步打满 `10`），`GetPendingRecordIdsAsync` 增加最小退避粗筛 + `GovSyncRetryPolicy.SelectDueIds` 精确过滤。
- [x] 1.3 更新 `GovCheckpointSyncManager.cs` 与 `GovProductSyncManager.cs`：同样改为 `RetryCount + 1` 与退避过滤。

## 2. Unit Tests & Build Verification (`repos/UrbanManagement`)

- [x] 2.1 在 `UrbanManagement.Core.Tests` 中补充单元测试：验证 `GovSyncRetryPolicy` 各档位退避时间、冷却期内跳过与到期选中、不饥饿阻塞新记录，以及 `GovSyncManager` / `GovCheckpointSyncManager` / `GovProductSyncManager` 捕获异常时 `RetryCount` 递增 1 而非直接置 10。
- [x] 2.2 运行 `dotnet test` 确保全部 GovSync 相关测试通过。
