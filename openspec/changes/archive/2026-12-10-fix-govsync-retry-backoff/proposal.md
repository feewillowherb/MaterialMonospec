# Proposal: fix-govsync-retry-backoff

## Why

191 生产环境 `urbanmanagement-um-worker-1` 实机日志（`log-20261210.txt`）显示，2026-12-10 当日 13 条政府平台同步失败记录全部由瞬时 30 秒 `HttpClient.Timeout` 引起，其中 10 条在首次超时后永久停止重试。根因在于 `GovSyncManager`、`GovCheckpointSyncManager` 和 `GovProductSyncManager` 存在两处重试逻辑缺陷：
1. `catch (Exception ex)` 分支直接将 `RetryCount` 置为 `10`（`MaxRetryCount` / `ExhaustedRetries`），导致一次瞬时网络超时即耗尽全部重试额度（0 次自动重试）。
2. `GetPendingRecordIdsAsync` / `GetPendingIdsAsync` 未结合 `LastErrorTime` 与 `RetryCount` 做退避过滤，5 秒轮询会在约 50 秒内连续耗尽 10 次重试额度。

## What Changes

1. **统一退避重试策略（`GovSyncRetryPolicy`）**：
   - 新增静态纯策略类 `GovSyncRetryPolicy`（不注册 DI），定义阶梯退避间隔（第 1 次失败后 30 秒，随后 1m → 2m → 5m → 10m → 15m → 30m，10 次重试总跨度约 2 小时 18 分钟）及 `IsDueForRetry(retryCount, lastErrorTime, now)` 判定。
2. **异常不再一步打满重试上限**：
   - `GovSyncManager`、`GovCheckpointSyncManager`、`GovProductSyncManager` 的 `catch (Exception ex)` 统一改为 `RetryCount = record.RetryCount + 1`（与业务码失败一致），记录 `LastErrorTime = DateTime.Now`，不再一步置为 `10`。
3. **待同步查询按退避过滤**：
   - 三个同步服务的 `GetPending*IdsAsync` 在 SQL 层先粗筛 `RetryCount == 0 || LastErrorTime == null || LastErrorTime <= minBackoffCutoff`（30 秒），再按 `GovSyncRetryPolicy.IsDueForRetry` 精确筛选后取 `batchSize`，既避免在退避期内反复打政府接口，也避免冷却中记录占满批次造成队头阻塞。
4. **非目标**：
   - 不修改或修复数据库中的历史失败数据（用户明确要求）。
   - 不新增数据库表、列或迁移。

## Capabilities

### New Capabilities

- `gov-sync-retry-backoff`: 政府平台同步（称重、卡口、成品）的渐进退避重试与异常计数规范。

### Modified Capabilities

- 无。

## Impact

- **受影响仓库**：仅 `repos/UrbanManagement`（`UrbanManagement.Core` 与 `UrbanManagement.Core.Tests`）。
- **分支策略**：Mode A（Trunk-direct），主仓与 `repos/UrbanManagement` 使用同名分支 `fix-govsync-retry-backoff`。
- **兼容性**：无数据库 schema 变更，无外部 API 契约变更。
