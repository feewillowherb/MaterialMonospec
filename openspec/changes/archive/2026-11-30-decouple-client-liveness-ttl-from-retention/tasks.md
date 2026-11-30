# Tasks: decouple-client-liveness-ttl-from-retention

## 1. Liveness & Retention Decoupling (`repos/UrbanManagement`)

- [x] 1.1 在 `repos/UrbanManagement` 自 `main` 切出同名分支 `decouple-client-liveness-ttl-from-retention`
- [x] 1.2 更新 `DeviceStatusService.cs`：Redis 连接 Key 统一使用 `OfflineRetentionDays` 保留；新增 `IsLiveConnectionActive` 并在 `ToConnectionDto` / `TouchOnlineAsync` 中按 `LastSeenAt + ResolveLiveTtl` 实时判定在线/离线
- [x] 1.3 更新 `DeviceStatusLegacyLiveTtlTests.cs`，覆盖 2.0 心跳超时转离线与 1.0 老客户端长窗口兼容用例

## 2. Verify, Merge, Archive & Deploy

- [x] 2.1 编译 `UrbanManagement.Realtime` 与 `UrbanManagement.Admin` 确认 0 错误
- [x] 2.2 将 `repos/UrbanManagement` 的 `decouple-client-liveness-ttl-from-retention` 分支 squash 合入 `main` 并清理临时分支
- [x] 2.3 运行 `openspec validate decouple-client-liveness-ttl-from-retention --strict` 并归档变更（同步 specs）
- [x] 2.4 通过 `deploy-urban-lab-138` 部署到 138 并验证健康检查通过
