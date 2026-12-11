# Design: fix-govsync-retry-backoff

## Context

`GovSyncBackgroundWorker` 每 5 秒轮询调用 `IGovSyncManager`、`IGovCheckpointSyncManager` 和 `IGovProductSyncManager`（`MaxRetryCount = 10`，`DefaultBatchSize = 50`）。

## Decisions

### 1. 静态退避策略（`GovSyncRetryPolicy`，无 DI 注册）

位置：`repos/UrbanManagement/src/UrbanManagement.Core/Services/GovSyncRetryPolicy.cs`

```csharp
public sealed record GovSyncRetryCandidate(
    Guid Id,
    int RetryCount,
    DateTime? LastErrorTime);

public static class GovSyncRetryPolicy
{
    public static readonly TimeSpan MinBackoffDelay = TimeSpan.FromSeconds(30);

    public static TimeSpan GetRetryDelay(int retryCount) => retryCount switch
    {
        <= 0 => TimeSpan.Zero,
        1 => TimeSpan.FromSeconds(30),
        2 => TimeSpan.FromMinutes(1),
        3 => TimeSpan.FromMinutes(2),
        4 => TimeSpan.FromMinutes(5),
        5 => TimeSpan.FromMinutes(10),
        6 => TimeSpan.FromMinutes(15),
        _ => TimeSpan.FromMinutes(30)
    };

    public static bool IsDueForRetry(int retryCount, DateTime? lastErrorTime, DateTime now)
    {
        if (retryCount <= 0 || lastErrorTime is null)
            return true;

        return now - lastErrorTime.Value >= GetRetryDelay(retryCount);
    }

    public static List<Guid> SelectDueIds(
        IEnumerable<GovSyncRetryCandidate> candidates,
        int batchSize,
        DateTime now) =>
        candidates
            .Where(c => IsDueForRetry(c.RetryCount, c.LastErrorTime, now))
            .Take(batchSize)
            .Select(c => c.Id)
            .ToList();
}
```

### 2. 三个同步服务的统一修复

- `GovSyncManager`、`GovCheckpointSyncManager`、`GovProductSyncManager`：
  1. `GetPendingRecordIdsAsync` / `GetPendingIdsAsync`：
     - SQL 条件增加 `&& (r.RetryCount == 0 || r.LastErrorTime == null || r.LastErrorTime <= minBackoffCutoff)`（`minBackoffCutoff = now - GovSyncRetryPolicy.MinBackoffDelay`）。
     - 投影为 `GovSyncRetryCandidate(r.Id, r.RetryCount, r.LastErrorTime)`，拉取候选窗口 `Math.Max(batchSize * 4, 200)` 条，再由 `GovSyncRetryPolicy.SelectDueIds(candidates, batchSize, now)` 精确按退避表截断返回 `batchSize` 条。
  2. `catch (Exception ex)`：
     - 统一将 `record.RetryCount = record.RetryCount + 1;`（替代原有的 `= MaxRetryCount` / `= ExhaustedRetries`），保留 `record.SyncType = SyncStatus.Failed;` 与 `record.LastErrorTime = DateTime.Now;`。
     - 同步日志附带 `RetryCount`，便于运维直观观察当前重试次数。

## Risks / Trade-offs

- **使用 `DateTime.Now` 对齐既有约定**：现有 `GovSyncManager`、`GovCheckpointSyncManager`、`GovProductSyncManager` 全部使用 `DateTime.Now`（容器时区 `CST`）写入 `LastErrorTime` 与 `SyncTime`，因此退避比较同样使用 `DateTime.Now` 保持时区口径一致。
- **候选窗口大小**：单次拉取最多 `Math.Max(batchSize * 4, 200)` 条轻量 `(Id, RetryCount, LastErrorTime)` 投影，避免少量高 `RetryCount` 长退避记录占满 `Take(batchSize)` 导致新记录被饥饿阻塞。
