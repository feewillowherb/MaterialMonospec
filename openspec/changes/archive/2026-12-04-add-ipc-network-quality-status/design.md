## Context

- **现网网络拓扑（`CONFIRMED`）**：工控机通过**专线网络**直连中心业务服务端（生产默认 `http://191.12.234.212:5233`，测试默认 `http://192.168.3.138:5333`，定义在 `repos/MaterialClient/src/MaterialClient.Common/Configuration/MaterialClientConfigurationDefaults.cs`），同时具备连接外部公共网络的能力。
- **既有运维链路（`CONFIRMED`）**：
  - `MaterialClient.Urban` 的 `ClientHeartbeatBackgroundWorker` 每 30 秒通过 `IDeviceStatusSignalRClient.SendHeartbeatAsync` 发送 `ClientHeartbeatPayload`（目前底层调用单向 `SendAsync("ClientHeartbeat", ...)`，无 RTT 回执）；
  - `DeviceStatusSignalRClient` 已订阅 `Reconnecting` / `Reconnected` / `Closed` 连接生命周期事件；
  - `MaterialClientUrbanModule` 统一为 `IUrbanManagementApi`、`UrbanTusAttachmentClient`、`IUrbanAuthApi` 注册指向 `UrbanManagement:BaseUrl` 的 `HttpClient`；
  - `UrbanManagement.Core` 的 `DeviceStatusHub.ClientHeartbeat` → `DeviceStatusService.HandleHeartbeatAsync` 将在线态与心跳元数据写入 Redis `ClientConnectionCacheItem`（保留 `OfflineRetentionDays`，动态评估存活窗口，零 SQL Server 热路径写入）；
  - `ProjectIpcStatusAggregator.Aggregate` 聚合产出 `ProjectStatusSummaryDto` / `ProjectIpcSummaryDto`，由 Admin BFF `/api/admin/projects/status-summary` 返回给 Vue `ProjectListView.vue` 展示。
- **调研决策来源**：[`docs/2026-12-04-ipc-network-status-quality/00-调研总览.md`](../../../docs/2026-12-04-ipc-network-status-quality/00-调研总览.md)（决策 D1–D4 已由人工确认）。

## Goals / Non-Goals

**Goals:**

- 100% 锚定客户端已配置的业务中心专线目标（不探测公网、不硬编码 IP），以近零带宽占用实现常态网络质量采集；
- 综合三类信号识别专线真实劣化：SignalR 业务通道无载荷 `Ping` RTT/抖动/超时率、近 15 分钟重连频次、业务 HTTP 上传被动网络失败率与大包上行速率估算；
- 采用纯内存有界滑动窗口与可配置专线滞回状态机输出 3 档在线质量（`Good` / `Degraded` / `Poor`）及 `Unknown` / `Offline` / `Unsupported`，零 SQLite 写入、不污染 `ConfigHash`、零 SQL Server 表结构变更；
- 服务端仅通过 Redis 缓存和 `ProjectIpcStatusAggregator` 纯静态聚合输出项目级与单机级网络状态，完全兼容 `V1`、`Legacy` 老客户端及旧 Redis 缓存条目；
- Admin Vue 项目管理页在**项目主列表**与**展开的「项目下工控机明细」**均新增独立「网络」/「网络状态」列，统一展示 3 档信号格图标（📶）与悬停诊断详情，**不触发告警与异常筛选**。

**Non-Goals:**

- 不包含二期「按需点击远程深度网络诊断」（如 10 包 ICMP 丢包测试、局域网抓拍机延迟对照、128KB 上行微测速、公网可达性探测）；
- 不把 ICMP `Ping` 或大包带宽测速作为常态采集手段；
- 不改变项目主列表的异常行高亮（`row-warn` / `row-err`）与「仅看异常」筛选判定逻辑；
- 不落盘历史网络质量时序曲线到 SQLite 或 SQL Server；
- 本单不改造 `MaterialClient.Recycle`（5020）接入心跳，但客户端核心采集与评级模块放在 `MaterialClient.Common`，确保未来可直接复用。

## Decisions

### Decision 1：采用 Hub 极简无载荷 `Ping` 采样 RTT，而非直接给 `ClientHeartbeat` 计时

- **方案**：在 `DeviceStatusHub` 新增无状态端点 `Task<long> Ping(long clientTimestampMs)`，直接返回 `DateTimeOffset.UtcNow.ToUnixTimeMilliseconds()`（不访问 Redis/DB，应用层开销 <1ms）。`IDeviceStatusSignalRClient` 新增 `Task<NetworkPingResult> PingAsync(CancellationToken cancellationToken = default)`（内部通过 `InvokeAsync<long>("Ping", ...)` 配合 5s 超时与 `Stopwatch.GetTimestamp()` 单调时钟计时）。
- **为什么不直接把 `ClientHeartbeat` 改成 `InvokeAsync` 计时**：`ClientHeartbeatPayload` 在重连或配置变更时会携带大体积 `ConfigSnapshot` 与外设快照，且服务端要写 Redis，容易把序列化与缓存写入抖动误算为专线延迟。
- **降级兼容**：若客户端连上尚未升级 `Ping` 的旧服务端，`PingAsync` 捕获 `HubException`（方法不存在）后返回 `NetworkPingResult(Succeeded: false, RttMs: null, ClockSkewMs: null, MethodUnsupported: true)` 并由追踪器在当前连接周期静默停用 `Ping` 探测（断连重连后自动重置再探一次），避免每 30 秒刷错误日志。

### Decision 2：客户端三类信号融合与内存态架构（严格遵循 `minimal-di` 与 `type-owned-methods`）

- **共享内存态（满足 `minimal-di` 条件 4：跨组件共享运行时状态）**：
  - 在 `MaterialClient.Common` 新增 `IClientNetworkQualityTracker` / `ClientNetworkQualityTracker`（`ISingletonDependency`），内部使用线程安全有界环形缓冲（固定上限：最近 10 次 `Ping` 样本、最近 64 次重连 UTC 时间戳、最近 20 次业务 HTTP 样本），零外部 I/O、零 SQLite 写入。
  - `DeviceStatusSignalRClient` 在 `Reconnecting` / `Reconnected` / `Closed` 回调中调用 `tracker.RecordReconnect(DateTime.UtcNow)`（去重同一次重连过程避免重复计数：以成功 `Reconnected` 或持久重连恢复为一次完整重连事件，或记录断连事件并在窗口内统计）。
  - 新增 `NetworkQualityHttpObserverHandler : DelegatingHandler`（瞬态注册到 `MaterialClientUrbanModule` 的 `IUrbanManagementApi`、`UrbanTusAttachmentClient`、`IUrbanAuthApi` 的 `HttpClient` 管道，满足 `minimal-di` 条件 2：外部 HTTP I/O 管道）。
    - 仅统计**网络层/网关层失败**（`HttpRequestException`、超时 `TaskCanceledException` 且非调用方主动取消、HTTP `502`/`503`/`504`）；**明确排除 `4xx` 业务校验错误**，避免业务报错污染网络质量。
    - 当请求体长度 `>= 50 * 1024` 字节且响应成功时，按 `bytes * 8 / durationMs` 估算最近有效上行吞吐 `LastUploadKbps`。
    - Handler 任何内部观测异常均静默吞掉，**绝不阻塞或干扰业务请求**。
- **纯计算逻辑不进 DI（`minimal-di` + `type-owned-methods`）**：
  - 专线阈值配置：`NetworkQualityOptions`（绑定配置节 `NetworkQuality`，全量提供专线保守默认值，未配置即可生效）。
  - 纯评级与滞回计算：实现为 `ClientNetworkQualitySnapshot.Evaluate(...)` 静态方法（输入当前窗口只读样本、上一周期滞回状态 `NetworkQualityHysteresisState`、`NetworkQualityOptions`、`nowUtc`，返回命名 `record NetworkQualityEvaluationResult(ClientNetworkDiagnosticsPayload Payload, NetworkQualityHysteresisState NextState)`）。不创建 `INetworkQualityEvaluatorService` 等纯逻辑 DI 服务，禁止使用 C# tuple。

### Decision 3：专线 3 档滞回评级算法（可配置保守初值）

- **在线 3 档状态**：`Good`（良好，3/3 格）、`Degraded`（一般，2/3 格）、`Poor`（较差，1/3 格）；采样不足（< 2 次有效 Ping 且无足够异常样本）为 `Unknown`（检测中）。
- **默认专线阈值（可通过 `NetworkQuality` 配置节按 191 现网实测分布覆盖）**：
  - 触发降级（连续 `DegradeConsecutivePeriods = 2` 个心跳周期满足任一条件）：
    - 进入 `Poor`：窗口 P50 RTT `>= 200ms`，或 P95 RTT `>= 500ms`，或近窗口 Ping 失败率 `>= 15%`（或连续超时 `>= 2` 次），或近 15 分钟重连 `>= 3` 次，或近窗口业务 HTTP 网络失败率 `>= 30%`（样本 `>= 3`）或连续上传网络失败 `>= 2` 次；
    - 进入 `Degraded`：窗口 P50 RTT `>= 80ms`，或抖动（相邻成功样本差值均值或 IQR）`>= 30ms`，或近 15 分钟重连 `1~2` 次，或近窗口 Ping 失败率 `> 0%`。
  - 恢复升级（连续 `RecoverConsecutivePeriods = 3` 个心跳周期全部满足恢复门槛，高低双阈值滞回防止临界闪烁）：
    - 离开 `Poor`：P50 RTT `<= 120ms` 且 P95 `<= 300ms` 且 Ping 失败率 `<= 5%` 且 15 分钟重连 `<= 1` 次且无连续上传网络失败；
    - 恢复 `Good`：P50 RTT `<= 50ms` 且抖动 `<= 20ms` 且 15 分钟重连 `== 0` 且 Ping 失败率 `== 0%` 且无业务上传网络失败告警。
- **诊断原因编码优先级**（纯静态生成，C# 代码严格使用英文编码常量以遵守子仓零中文字符约定，由 Vue 界面层映射为去技术化中文说明）：
  1. `UploadTimeout` / `UploadFailure`（业务上传连续超时或失败率超标 → Vue 展示「业务上传连续超时」/「业务上传网络失败率 XX%」）
  2. `FrequentReconnect`（近期频繁重连 → Vue 展示「近15分钟重连 X 次」）
  3. `ProbeTimeout`（链路探测超时率超标 → Vue 展示「通讯探测超时率 XX%」）
  4. `HighLatency` / `HighJitter`（高延迟或波动 → Vue 展示「延迟偏高 XXms」/「网络延迟波动较大」）
  5. `Healthy`（正常 → Vue 展示「专线通讯正常」）；采样不足为 `Sampling`（Vue 展示「等待首批采样」）

### Decision 4：服务端 Redis 缓存、离线收敛与多机聚合（`type-owned-methods`）

- **传输与缓存**：
  - `ClientHeartbeatPayload`（客户端）与 `ClientHeartbeatDto`（服务端）新增可空 `NetworkDiagnostics`（`ClientNetworkDiagnosticsPayload?` / `ClientNetworkDiagnosticsDto?`）。
  - `ClientConnectionCacheItem` 新增可空 `ClientNetworkDiagnosticsCacheItem? NetworkDiagnostics`，通过类型归属方法 `ApplyNetworkDiagnostics(ClientNetworkDiagnosticsDto? diagnostics)` 更新，保留旧缓存条目反序列化兼容性；零 SQL Server 变更。
  - `ClientConnectionDto` 新增可空 `NetworkDiagnostics`，通过 `ClientConnectionDto.FromCacheItem(...)`（遵循 `type-owned-methods` `From*` 投影）透传。
- **离线与代际语义收敛（纯静态规则位于 `ProjectIpcStatusAggregator`）**：
  - 当 `clientType` 为 `Legacy` 或 `V1` 时：`networkStatus = "Unsupported"`，`networkDiagnostics = null`；
  - 当 `clientType == "V2"` 且 `!connection.IsConnected`（含主动断连与动态存活窗口超时）时：`networkStatus = "Offline"`，仍可保留缓存中离线前最后一条 `networkDiagnostics` 供悬停查看「离线前最后记录」，主状态绝不显示 `Good`；
  - 当 `clientType == "V2"` 且 `connection.IsConnected` 时：若无诊断数据或状态非法则回落 `"Unknown"`，否则归一化输出 `"Good"` / `"Degraded"` / `"Poor"` / `"Unknown"`。
- **项目级 `networkStatus` 聚合规则（`ProjectStatusSummaryDto`）**：
  1. 从 `ipcs` 中筛选 `isConnected && networkStatus in { Good, Degraded, Poor }`，取最差档位（`Poor` > `Degraded` > `Good`）；
  2. 否则若存在 `isConnected && networkStatus == "Unknown"` → `"Unknown"`；
  3. 否则若存在任意工控机且全部离线 → `"Offline"`；
  4. 否则（未注册或全部为 `V1` / `Legacy`）→ `"Unsupported"`。

### Decision 5：Admin Vue 3 展示与「零告警」边界

- **组件抽象**：在 `UrbanManagement.Admin/client/src/components/` 新增轻量纯展示组件 `NetworkSignalBadge.vue`，使用内联 SVG 渲染 3 档信号竖条（3/3 绿、2/3 琥珀、1/3 红、0/3 灰/离线灰 `-`），支持紧凑模式（主表仅图标）与带文字模式（工控机明细：图标 + `良好`/`一般`/`较差`/`检测中`/`离线`/`-`）。
- **列位置与列宽**：
  - 项目主列表 `ProjectListView.vue`：在「工控机」列与「抓拍机」列之间新增 `column-key="network"`（标签 `网络`，默认宽 `82px`，可拖拽调宽并持久化），悬停 Tooltip 仿照「抓拍机」列按工控机分组列出每台机子的档位、延迟、重连次数与原因；
  - 展开表「项目下工控机明细」：在「工控机状态」右侧新增 `网络状态` 列（宽 `112px`），显示信号格 + 文案，悬停显示延迟、近 15 分钟重连、原因与本地采样时间。
- **零告警红线**：明确**不修改** `ProjectListView.vue` 中的 `isAbnormal` 计算、`rowClassName` 行高亮、`abnormalOnly` 筛选逻辑。

## Risks / Trade-offs

- **[Risk] 专线默认阈值（80ms / 200ms）与部分工地真实专线基线存在偏差** → Mitigation：全部阈值通过 `NetworkQuality` 配置节可覆盖，且采用连续 2 周期降级 / 3 周期恢复的滞回机制；同时网络状态不触发告警与异常筛选，上线初期零误报干扰，可根据 191 现网观察数据平滑校准。
- **[Risk] 服务端尚未升级时，新版客户端每 30 秒调用 `Ping` 触发 `HubException`** → Mitigation：`DeviceStatusSignalRClient.PingAsync` 识别方法缺失异常后，在当前连接生命周期内静默标记 `Ping` 不可用并跳过后续调用（重连后重试一次），仅靠重连计数和 HTTP 被动观测降级运行。
- **[Risk] `NetworkQualityHttpObserverHandler` 误把业务 4xx（如车牌/参数校验失败）计为网络故障** → Mitigation：严格只统计传输异常（`HttpRequestException`）、非取消令牌触发的超时（`TaskCanceledException`）和网关错误（`502`/`503`/`504`），所有 `2xx`/`3xx`/`4xx` 均视为网络传输成功。
- **[Risk] 客户端断网离线期间缓存了旧的 `Good` 信号，上线后前端误展旧状态** → Mitigation：服务端在 `ProjectIpcStatusAggregator` 对 `!IsConnected` 强制输出 `Offline`；客户端在 `SignalRConnectionRestoredEventData` 重连恢复后重置短暂采样周期并在新 Ping 返回后立即刷新快照。

## Migration Plan

1. **发布顺序（零停机、向前兼容）**：
   - 推荐先发布 `UrbanManagement`（新增 `DeviceStatusHub.Ping`、Redis 可空字段、聚合 DTO 与 Vue 展示），老客户端不受任何影响，Admin 上老客户端均诚实显示 `-`；
   - 再通过 Velopack OTA 或安装包灰度升级 `MaterialClient.Urban` V2 客户端，升级后的工控机自动开始上报专线网络质量并在 Admin 呈现 3 档信号。
   - 若先发客户端后发服务端，因存在 `Ping` 方法缺失自动降级，同样不会导致报错或断连。
2. **回滚策略**：
   - 无数据库迁移、无 SQLite 表结构改动；任意一端回滚均保持 Redis 与协议反序列化兼容。

## Open Questions

- 191 现网各工地专线的真实 P50/P95 RTT 分布目前仍为 `UNKNOWN`；上线观察 1~3 天后，如发现整体基线偏高或偏低，仅需调整 `NetworkQuality` 配置阈值即可，无需改动协议或 UI。
