# Proposal: Add Remote LPR Capture

## Why

运维人员在 `UrbanManagement.Admin` 排查工地抓拍机异常（画面遮挡、角度偏移、镜头模糊、离线诊断）时，目前只能看到在线状态文本，无法直接从后台查看抓拍机实时画面。需要为 V2 工控客户端（`MaterialClient.Urban`）与 `UrbanManagement` 补齐「Admin 对指定抓拍机远程下发纯抓图并弹窗预览」的能力，且必须零业务副作用、弱网友好、不占用过多服务端内存且不做历史持久化。

## What Changes

- **MaterialClient（V2 客户端）**：
  - `ClientHeartbeatBackgroundWorker` 的 `Capabilities` 新增 `"LprCapture"`。
  - 新增纯快照抓拍路径（与 `ILprDevice.TriggerCaptureAsync` 解耦，绝不发布 `LicensePlateRecognizedEventData`，零过车/称重/道闸副作用），覆盖 **海康（Hikvision）** 与 **臻识（Vzvision）**；华夏智信返回明确不支持错误。
  - 新增 `ClientLprCaptureService` 监听 SignalR `ReceiveLprCaptureCommand` 指令：在本地 `LicensePlateRecognitionConfigs` 白名单内匹配目标设备，按单机/单设备并发互斥与 8s SDK 超时保护执行抓图并压缩（最长边 ≤ 1920px、质量 75），经 HTTP `POST /api/client-capture/upload` 回传 JPEG 或失败原因，并立即清理任何本地临时文件。
- **UrbanManagement（Gateway + Realtime + Core + Admin）**：
  - `ClientConnectionCacheItem` / `ProjectIpcSummaryDto` 新增 `SupportsLprCapture`，`ProjectLprItemDto` 新增 `DeviceType`（零数据库变更）。
  - `DeviceStatusHub` 维护 V2 `"LprCapture"` 连接注册表；新增 `ClientCaptureAppService`（异步派发 < 200ms 返回 `requestId`、状态轮询 30s 超时、一次性 `uploadToken` 校验、流式写盘并按 `(clientId, deviceName)` 单文件原子覆写、流式返回 `image/jpeg`，不驻留图片 `byte[]` 于内存）。
  - `um-gateway` 新增 `/api/client-capture/{**rest}` → `realtime` 路由；`um-realtime` 新增公网上传 Controller 与 `/internal/client-capture/*` 内部接口；`um-admin` 新增 `RemoteClientCaptureAppService` 与受 Admin SSO 保护的 BFF 路由 `/api/admin/client-captures/*`。
  - `ProjectListView.vue` 仅在项目展开工控机明细表的每台抓拍机条目旁提供「抓拍」按钮（工控机在线且抓拍机探针离线时仍允许点击以获取实时报错；`Legacy`/`V1`/未报能力/华夏智信禁用并提示），点击弹出临时预览弹窗支持查看、重新抓拍（立即覆盖）、下载与失败重试。

## Capabilities

### New Capabilities

- `remote-lpr-capture`: Admin-initiated remote snapshot capture for Hikvision and Vzvision LPR cameras on V2 IPC clients, with zero business side effects, asynchronous dispatch and polling, single-file atomic disk overwrite, and streaming preview.

### Modified Capabilities

- None（仅对 `ProjectIpcSummaryDto` / `ProjectLprItemDto` / `ClientConnectionCacheItem` 做向后兼容的字段扩展）。

## Impact

- **仓库范围**：`repos/MaterialClient`、`repos/UrbanManagement`、`MaterialMonospec`（OpenSpec）。
- **分支模式**：Mode A（Trunk-direct），各改动仓自 `main` 切出同名分支 `add-remote-lpr-capture`。
- **数据库**：无 schema 变更、无迁移。
- **部署与网关**：`um-gateway` 新增 `/api/client-capture/{**rest}` 路由；`um-realtime` 使用可配置本地临时目录（默认 `/tmp/client-captures`），不写入业务 `Uploads/` CIFS 共享盘。
- **向后兼容**：老客户端（`Legacy`）、V1 客户端及未升级的 V2 客户端通过 `supportsLprCapture` 平滑禁用并提示，不影响现有心跳、日志拉取与 OTA 功能。
