# gov-sync-retry-backoff Specification

## Purpose
TBD - created by archiving change fix-govsync-retry-backoff. Update Purpose after archive.
## Requirements
### Requirement: Transient GovSync exceptions increment retry count by one

When `GovSyncManager.ProcessRecordAsync`, `GovCheckpointSyncManager.ProcessAsync`, or `GovProductSyncManager.ProcessAsync` catches an exception (such as `TaskCanceledException` / `HttpClient.Timeout` or transient network errors), the system SHALL set `SyncType = SyncStatus.Failed`, increment `RetryCount` by `1` (`record.RetryCount + 1`), and update `LastErrorTime`. The system MUST NOT jump `RetryCount` directly to `MaxRetryCount` on a single exception.

#### Scenario: Single HTTP timeout increments RetryCount from 0 to 1
- **WHEN** `GovSyncManager.ProcessRecordAsync` catches a `TaskCanceledException` for a pending record with `RetryCount == 0`
- **THEN** the record SHALL have `SyncType == SyncStatus.Failed`, `RetryCount == 1`, and a non-null `LastErrorTime`
- **AND** the record SHALL remain eligible for automatic retry once its backoff delay elapses

#### Scenario: Checkpoint and Product sync exceptions increment RetryCount by 1
- **WHEN** `GovCheckpointSyncManager.ProcessAsync` or `GovProductSyncManager.ProcessAsync` catches an exception for a record with `RetryCount == 2`
- **THEN** the record SHALL have `SyncType == SyncStatus.Failed` and `RetryCount == 3`

### Requirement: Exponential backoff gates GovSync retries using LastErrorTime

`GovSyncRetryPolicy` SHALL define progressive retry delays based on `RetryCount` (0s for `RetryCount <= 0`, 30s for `1`, 1m for `2`, 2m for `3`, 5m for `4`, 10m for `5`, 15m for `6`, and 30m for `>= 7`). `GovSyncManager.GetPendingRecordIdsAsync`, `GovCheckpointSyncManager.GetPendingIdsAsync`, and `GovProductSyncManager.GetPendingIdsAsync` SHALL only return records whose elapsed time since `LastErrorTime` is greater than or equal to the required backoff delay (or records with `RetryCount == 0` / `LastErrorTime == null`).

#### Scenario: Failed record inside backoff window is skipped
- **WHEN** a failed record has `RetryCount == 1` and `LastErrorTime` is 10 seconds ago
- **THEN** `GovSyncRetryPolicy.IsDueForRetry` SHALL return `false`
- **AND** the pending query SHALL NOT select that record until at least 30 seconds have elapsed

#### Scenario: Failed record past backoff window is selected for retry
- **WHEN** a failed record has `RetryCount == 2` and `LastErrorTime` is 65 seconds ago (exceeding the 1-minute delay)
- **THEN** `GovSyncRetryPolicy.IsDueForRetry` SHALL return `true`
- **AND** the pending query SHALL select that record for retry

#### Scenario: Cooling-down records do not starve new records
- **WHEN** an older failed record is inside its backoff window and a newer pending record (`RetryCount == 0`) exists
- **THEN** `GovSyncRetryPolicy.SelectDueIds` SHALL skip the cooling-down record and return the newer due record

