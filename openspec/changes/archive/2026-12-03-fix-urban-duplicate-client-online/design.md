# Design: 修复 191 城管项目多设备重复在线与历史 ClientId 残留

## Context

### 191 生产实测数据（2026-12-03 16:28）

1. **Redis 实时连接缓存（`urbanmanagement-redis-1`）**：
   - 同时存在旧格式 Key（`c:ClientConnection,k:UM:{ProId}:{ClientId}`）与新格式 Key（`c:ClientConnection,k:UM:{ProId}:5001:{ClientId}`），两者均注册在 `c:ClientRegistry,k:UM:__connection_registry__` 中。
   - 典型案例 `08decaa5-5c03-82f7-1999-0d0d48015962`（杭州中意机械设备）：新旧 Key 的 `ClientId` 均为 `DESKTOP-MA15UL8` 且 `IsConnected = true`，导致同一 `ClientId` 在 `GetRedisClientConnectionsAsync()` 中返回两次。
   - 典型案例 `08de3c76-...`（年处置渣土 300 万吨）与 `08df07ca-...`（杭州高卡粉料）：同一项目同时存在 64 位哈希 Key（旧版 HTTP `/receive` 写入）和 `DESKTOP-*` Key（SignalR 写入），受 `ClientTimeoutIntervalSeconds = 3600`（在线窗口 7200 秒）影响，两者同时投影为 `IsConnected = true`。
2. **SQL Server `ClientOnlineStatuses`（60 行 / 44 个项目）**：
   - 共 14 个项目存在 2~3 条不同 `ClientId`，主要由「64 位哈希 + 裸机器名」「`legacy:` + 裸机器名 + 64 位哈希」「`LITHOPS` + `LITHOPS-7ee9a79a`」组成。
   - `GetLiveClientConnectionsAsync()` 将 Redis 未命中的 EF 行全部以离线兜底合并，导致这些项目长期显示 `异常 1/2` / `异常 1/3`。

## Goals / Non-Goals

### Goals

- 保证同一 `(ProId, ProductCode, ClientId)` 在 Redis 查询、EF 合并与 `ProjectIpcStatusAggregator` 中**永远只出现一次**，彻底修复 Key 格式迁移引发的同 `ClientId` 双倍计数。
- 自动清理 `__connection_registry__` 中已过期和已被规范 Key 取代的旧格式 Key。
- 在不破坏真实多工控机项目（如同一项目部署南/北两台不同工控机）的前提下，自动抑制已被取代的历史分裂 `ClientId`（64 位哈希、升级 V2 后的离线裸机器名、切换现代客户端后的离线 `legacy:`）。
- 提供安全移除废弃离线工控机的后端能力（禁止删除在线实例），方便清理退役/测试设备。

### Non-Goals

- 不更改数据库 Schema，不新增 EF Core 迁移。
- 不修改真实多机项目（同项目存在多台不同在线/有效 `ClientId`）的聚合语义。
- 不在应用启动时自动批量删库（191 存量 SQL/Redis 物理清理走显式运维确认）。
- 本变更不修改 `repos/MaterialClient` 代码（客户端离线队列问题由独立变更 `fix-signalr-stale-status-replay` 负责）。

## Decisions

### Decision 1: Redis 连接去重与注册表自愈（`DeviceStatusService`）

- 引入命名 `record`（禁止 tuple）：
  ```csharp
  internal sealed record ConnectionCacheCandidate(
      string CacheKey,
      bool IsCanonicalKey,
      ClientConnectionDto Dto);
  ```
- 在 `GetRedisClientConnectionsAsync()` 中：
  1. 遍历 `registry.ProIds`，解析每条命中的 `ClientConnectionCacheItem` 并投影为 `ClientConnectionDto`。
  2. 记录未命中（已过期）的 `cacheKey`；对命中项判断 `isCanonical = string.Equals(cacheKey, BuildConnectionCacheKey(parsedProId, dto.ClientId, dto.ProductCode), StringComparison.OrdinalIgnoreCase)`。
  3. 按 `BuildConnectionCoverKey(dto.ProId, dto.ClientId, dto.ProductCode)`（忽略大小写）归并重复项，胜出规则：
     - 优先 `IsCanonicalKey == true`；
     - 其次按 `LastSeenAt ?? ConnectedAt ?? DateTime.MinValue` 降序；
     - 再次优先 `IsConnected == true`。
  4. 被淘汰的旧格式 Key 记入待清理集合；若待清理集合（含未命中过期 Key + 被取代旧格式 Key）非空，将其从 `registry.ProIds` 移除并回写 `ConnectionRegistryCacheKey`（吞掉并发清理时的非致命缓存异常并记调试日志）。
- 同时在 `SnapshotLiveStatusToEfAsync()` 中使用去重后的 `GetRedisClientConnectionsAsync()` 结果，且跳过已被同项目非哈希客户端取代的 64 位哈希条目，防止快照任务把脏哈希重新写回 SQL。

### Decision 2: 历史分裂 `ClientId` 识别与聚合抑制（纯静态规则，遵循 `minimal-di`）

- 不新增 DI 服务；在 `DeviceStatusService`（或 `ProjectIpcStatusAggregator` / 同命名空间静态 helper）提供纯静态判定方法：
  1. **`IsLegacyMachineCodeHashClientId(string? clientId)`**：Trim 后长度恰好 64 且全部字符为 ASCII 十六进制字符 `[0-9a-fA-F]`。
  2. **`TryExtractV2MachineNamePrefix(string? clientId, out string machineNamePrefix)`**：识别 `ClientIdentityResolver` 生成的 `{MachineName}-{8位字母数字}` 模式——具体限定后缀 `-` 之后恰好为 8 位十六进制字符 `[0-9a-fA-F]{8}` 且前缀非空，提取 `{MachineName}`。（避免误伤普通人工命名如 `ipc-north`、`scale-01`。）
- 在 `ProjectIpcStatusAggregator.Aggregate()` 对每个 `ProId` 分组执行两步清洗：
  1. **按 `ClientId`（忽略大小写）防御性去重**：若同组出现多个相同 `ClientId`，保留 `IsConnected` 优先且 `LastSeenAt ?? ConnectedAt` 最新者。
  2. **抑制历史分裂残留条目**（仅在同一 `ProId` 组内判断，绝不影响其他项目）：
     - **规则 A（64 位哈希抑制）**：若该组存在至少 1 条非 `IsLegacyMachineCodeHashClientId` 的条目，则过滤掉组内所有 `IsLegacyMachineCodeHashClientId` 条目（无论其当前是因 2h TTL 残留在 Redis 还是在 EF 离线兜底）。
     - **规则 B（V1→V2 升级裸名抑制）**：收集组内所有匹配 `TryExtractV2MachineNamePrefix` 的前缀集合 `v2Prefixes`；过滤掉组内满足 `IsConnected == false` 且 `ClientId ∈ v2Prefixes`（忽略大小写）的旧裸机器名条目。
     - **规则 C（`legacy:` 切换现代客户端抑制）**：若该组存在至少 1 条非 `legacy:` 且非 64 位哈希的条目，则过滤掉组内所有满足 `IsConnected == false` 且 `IsLegacyPresenceClientId(ClientId)` 的旧 `legacy:` 条目。
- 边界保护：
  - 若某项目**只有** 64 位哈希记录（无其他任何 `ClientId`），规则 A 不触发，项目仍保留状态不会误变「未安装」。
  - 若某项目旧裸机器名或 `legacy:` 仍处于**在线（`IsConnected == true`）**，规则 B / C 不触发，确保正在运行的旧设备仍可见。
  - 若某项目真实部署多台不同工控机（如 `ipc-north`、`ipc-south`，或 `PC1-a1b2c3d4`、`PC2-e5f60708`），全部正常保留并聚合。

### Decision 3: 安全移除废弃离线工控机（`RemoveOfflineClientAsync` + Admin BFF）

- 返回值使用命名 `record`（遵循 `Record 替代 Tuple`）：
  ```csharp
  public sealed record RemoveOfflineClientResultDto(
      bool Removed,
      bool RejectedBecauseOnline,
      string Message);
  ```
- 在 `IDeviceStatusService` / `DeviceStatusService` 新增 `[UnitOfWork]` 方法：
  `Task<RemoveOfflineClientResultDto> RemoveOfflineClientAsync(Guid proId, string clientId, int? productCode = null);`
  1. 校验 `proId != Guid.Empty` 与 `!string.IsNullOrWhiteSpace(clientId)`。
  2. 检查规范 Key `{proId}:{normalizedProductCode}:{clientId}` 与旧格式 Key `{proId}:{clientId}` 在 Redis 中是否处于 `IsLiveConnectionActive(...) == true`；若任一在线，返回 `Removed = false, RejectedBecauseOnline = true`，不做任何删除。
  3. 清理 Redis：删除规范 Key、旧格式 Key，从 `__connection_registry__` 移除对应项，移除 `c:DeviceStatus` 中该 `ClientId` 的消息，删除 `client:config:{productCode}:{clientId}` 快照。
  4. 清理 EF：删除 `ClientOnlineStatus` 与 `ClientDeviceOnlineStatus` 中匹配 `(proId, clientId)`（忽略大小写或精确匹配）的记录。
- 在 `AdminBffEndpoints` 暴露 `DELETE /api/admin/projects/{proId:guid}/clients/{clientId}`（可选查询参数 `productCode`）：
  - `RejectedBecauseOnline == true` → 返回 `409 Conflict` + JSON payload；
  - 其余返回 `200 OK` + `RemoveOfflineClientResultDto`。

### Decision 4: 设备详情新增「客户端类型」分类（老客户端 / V1客户端 / V2客户端）

- **DTO 扩展**：
  - `ClientConnectionDto` 新增 `[JsonPropertyName("hasHeartbeat")] public bool HasHeartbeat { get; init; }`，由 `DeviceStatusService.ProjectConnectionDto` 从 `ClientConnectionCacheItem.HasHeartbeat` 透传（EF 离线兜底行默认为 `false`）。
  - `ProjectIpcSummaryDto` 新增 `[property: JsonPropertyName("clientType")] string ClientType`，取值常量定义在 `ProjectIpcStatusAggregator`：
    - `ClientTypeLegacy = "Legacy"`（前端展示：**老客户端**）
    - `ClientTypeV1 = "V1"`（前端展示：**V1客户端**）
    - `ClientTypeV2 = "V2"`（前端展示：**V2客户端**）
- **判定优先级（纯静态方法 `ResolveClientType(ClientConnectionDto connection)`）**：
  1. `Legacy`：`DeviceStatusService.IsLegacyPresenceClientId(connection.ClientId)`（`legacy:` 前缀，对应旧版 `/Api/Post` HTTP 无 SignalR 客户端）。
  2. `V2`：满足以下任一条件即判为 `V2`：
     - `connection.HasHeartbeat == true`（2.0 心跳/会话注册协议客户端）；
     - `connection.ProductCode == 5002`（Urban V2 独立产品码）；
     - `TryExtractV2MachineNamePrefix(connection.ClientId, out _)` 匹配 `{HostName}-{8位十六进制}`（覆盖 Redis 过期走 EF 离线兜底的 V2 客户端）。
  3. `V1`：其余非 `legacy:` 客户端（1.0 SignalR `UploadStatus` 客户端及无其他标识的遗留单条记录）统一判为 `V1`。
- **Admin UI 展示（`UrbanManagement.Admin/client`）**：
  - `src/api/projects.ts`：`ProjectIpcSummaryDto` 新增 `clientType: 'Legacy' | 'V1' | 'V2' | string`。
  - `src/views/ProjectListView.vue`：在展开行「项目下工控机明细」表格的「工控机标识」列之后新增「客户端类型」列（宽度约 `105px`），分别渲染 `老客户端` / `V1客户端` / `V2客户端` 标签（仅业务文案，不暴露内部协议词）。

## Risks / Trade-offs

- **规则 B 后缀误判风险**：限定后缀必须是 `-` + 恰好 8 位十六进制字符（`[0-9a-fA-F]{8}`），且仅抑制同项目内的**离线**精确前缀匹配项，极大降低误伤手工命名 `Client:Id` 的概率。
- **并发写回 `__connection_registry__`**：在查询路径清理 registry 时可能与并发 `UpdateConnectionRegistryAsync` 竞争；由于新连接下次心跳/上报会重新将自身 Key 写回 registry，且清理只移除确认已 miss 或已被 canonical Key 覆盖的旧格式 Key，风险可控。
- **共享分支说明**：本变更与 `fix-signalr-stale-status-replay` 分别修改不同子仓库（本变更仅改 `repos/UrbanManagement`，另一变更仅改 `repos/MaterialClient`），按用户要求使用同一分支名 `fix-signalr-stale-status-replay` 便于联调与统一合入。
