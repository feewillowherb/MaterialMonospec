# Design: Remote LPR Capture

## Context

`UrbanManagement` 生产部署采用拆容器角色架构（`um-gateway`、`um-admin`、`um-realtime` 等），其中 `um-realtime` 承载 `DeviceStatusHub` 且容器内存上限为 `512m`。工地现场普遍存在 4G 弱网环境，直接同步长连接等待图片 Base64 回传容易被多跳 HTTP 代理截断，且将图片长期放内存会放大 `um-realtime` 内存风险。

本设计复用已验证的 V2 控制面（`um-admin → /internal/* → um-realtime → DeviceStatusHub`）和 2.0 一次性令牌 HTTP 回调模式（同 `LogHttpZip`），实现无业务副作用、弱网友好、落盘单文件原子覆写的远程抓图预览。

## Goals / Non-Goals

**Goals**
- 纯远程抓图（Mode A），绝不触发 `LicensePlateRecognizedEventData`，无过车/称重/道闸副作用。
- 首期覆盖海康（Hikvision）与臻识（Vzvision）抓拍机；华夏智信明确返回不支持。
- 异步派发 + 1s 轮询 + 磁盘按 `(clientId, deviceName)` 单文件原子覆写 + `FileStream` 流式预览（零图片内存驻留、零数据库表变更）。
- 仅在 `ProjectListView.vue` 项目展开表的每台抓拍机条目旁提供操作入口；工控机在线时即使抓拍机探针离线也允许点击以获取实时诊断错误。

**Non-Goals**
- 不支持远程触发车牌识别算法（Mode B）或生成真实过车/称重记录（Mode C）。
- 不做抓拍历史持久化、不写入业务 `Uploads/` 附件库、不新增数据库表。
- 不支持 `Legacy` 或 `V1` 客户端。

## Decisions

### D1. 纯快照抓拍与白名单防 SSRF
- 客户端新增独立抓拍接口 `ILprSnapshotCapturer`（或服务方法 `CaptureSnapshotAsync(LicensePlateRecognitionConfig config, CancellationToken cancellationToken)`），返回命名 `record LprSnapshotCaptureResult(bool Success, byte[]? JpegBytes, string? ErrorCode, string? ErrorMessage)`。
- 绝不调用 `ILprDevice.TriggerCaptureAsync`，也不触发任何 `ILocalEventBus` 事件。
- 客户端收到指令后，必须从 `ISettingsService.GetSettingsAsync()` 读取本地 `LicensePlateRecognitionConfigs` 白名单匹配（优先忽略大小写精确匹配 `Name`，其次匹配 `Ip`），拒绝任何未配置目标。

### D2. 海康与臻识底层 SDK 实现
- **海康（Hikvision）**：在 `HikvisionService` 新增内存抓图方法 `CaptureJpegBytes(HikvisionDeviceConfig config, int channel, out uint lastError, int quality = 90)`，调用 `NET_DVR_CaptureJPEGPicture_NEW` 复用 `IHikvisionLoginSessionStore` 会话，不写入业务路径；端口默认 `8000`、通道默认 `1`。
- **臻识（Vzvision）**：已从随附 `VzLPRSDK.dll` PE 导出表与 x64 函数体核验：
  - `VzLPRClient_GetSnapImageToBuf(int handle, [Out] byte[] pDstBuf, int uBufSize)`（等价跳转 `VzLPRClient_GetSnapImage`，返回值 `> 0` 为实际写入字节数，`<= 0` 为失败）；
  - `VzLPRClient_SaveSnapImageToJpeg(int handle, [MarshalAs(UnmanagedType.LPStr)] string pFullPathName)`（返回值 `0` 为成功，`< 0` 为失败）。
  - 在 `VzvisionSdk.cs` 补齐 `VzLPRClient_GetSnapImageToBuf` 声明（`CallingConvention.StdCall`），在 `VzvisionLprService` 复用 `TryEnsureHandle` 获取连接句柄直接抓图到缓冲区（5MB buffer），无需更改 `bEnableImage = 0` 或触发 `ForceTrigger`。
- **华夏智信（Huaxiazhixin）**：直接返回 `LprSnapshotCaptureResult(false, null, "VENDOR_NOT_SUPPORTED", "华夏智信抓拍机暂不支持远程抓图")`。

### D3. 客户端并发、超时与弱网压缩
- 按抓拍机 `Ip`（规范化大小写）维护 `ConcurrentDictionary<string, SemaphoreSlim>` 单设备互斥锁（`Wait(0)` 立即拒绝同设备并发抓拍），外加客户端级总并发信号量 `SemaphoreSlim(2, 2)`。
- 所有非托管 SDK 调用包在 `Task.Run` 中配合 `Task.WhenAny(..., Task.Delay(8000))` 执行 8 秒超时保护，绝不阻塞 UI 线程。
- 抓图成功后经 `JpegCompressionUtil.CompressForRemotePreview(bytes, maxDimension: 1920, quality: 75)` 压缩（保持 80–250KB，失败回退原图，超过 5MB 返回错误），通过 `IHttpClientFactory` 提交 `POST {uploadPath}`（`multipart/form-data`）。失败时同样回调上传 `errorCode` / `errorMessage`。

### D4. 服务端异步派发、流式原子落盘与流式拉图
- **能力传递**：
  - `ClientConnectionCacheItem` / `ClientConnectionDto` 增加 `bool SupportsLprCapture`（Redis JSON 向后兼容），`DeviceStatusHub.RegisterSession` 检测到 `Capabilities` 含 `"LprCapture"` 时写入 Redis 并在 Hub 内存登记 `_lprCaptureRegistry[clientId] = connectionId`（断连清理），`HandleHeartbeatAsync` 续期时保留该标记。
  - `ProjectIpcSummaryDto` 新增 `SupportsLprCapture`；`ProjectLprItemDto` 新增 `DeviceType`（从 `ClientLprConfigSnapshotDto.DeviceType` 映射）。
- **核心契约（`UrbanManagement.Core`）**：
  - 全部使用命名 `record`（无 tuple）：
    - `DispatchLprCaptureInputDto(string ClientId, string DeviceName, string? DeviceIp = null)`
    - `DispatchLprCaptureResultDto(string RequestId, string Status)`
    - `ClientLprCaptureStatusDto(string RequestId, string ClientId, string DeviceName, string? DeviceIp, string? DeviceType, string Status, DateTime CreatedAtUtc, DateTime? CompletedAtUtc, long? DurationMs, long? SizeBytes, string? ErrorCode, string? ErrorMessage, string? ImageUrl)`
    - `ClientLprCaptureUploadResult(bool Accepted, int StatusCode, string Message)`
    - `ClientLprCaptureImageFileResult(string FilePath, string ContentType, string FileName)`
- **磁盘存储与原子覆写（`ClientCaptureAppService`）**：
  - 配置项 `ClientCapture:StoragePath`，默认 `Path.Combine(Path.GetTempPath(), "urban-client-captures")`（容器内 Linux 本地文件系统，不写业务 `Uploads/` CIFS 共享盘）。
  - 槽位文件名按 `(clientId, deviceName)` 生成：`{Sanitize(clientId)}_{Sha256Hex12(deviceName)}.jpg`。
  - 上传时流式写入 `{slotFile}.{requestId}.tmp`（不将整图加载到托管 `byte[]` 缓存），校验完成后执行 `File.Move(tmpPath, slotFile, overwrite: true)` 原子替换；同槽位若有旧请求处于 `Pending`，旧 `requestId` 标记为 `Superseded`。
  - 内存中仅维护 `ConcurrentDictionary<string, CaptureJobState>` 轻量元数据（不含图片字节），按 5 分钟 TTL 惰性清理；超过 30 秒仍为 `Pending` 时查询自动转为 `Timeout`。
  - 拉图接口通过 `FileStream`（`FileShare.Read`）流式返回 `image/jpeg` 并附 `Cache-Control: no-store`。

### D5. 跨服务路由与安全边界
- `um-gateway`（`appsettings.json`）：新增路由 `client-capture-api` 匹配 `/api/client-capture/{**rest}` → `realtime`。
- `um-realtime`：
  - `ClientCaptureController`（`/api/client-capture/upload`，公网经网关可达）：10MB 请求上限，固定时间比对一次性 `uploadToken` + `requestId` + `clientId` + 60s TTL，使用即作废。
  - `ClientCaptureInternalController`（`/internal/client-capture/*`，仅容器内网可达）：`POST dispatch`、`GET status/{requestId}`、`GET image/{requestId}`。
- `um-admin`：
  - `RemoteClientCaptureAppService` 经 `Hosting:RealtimeBaseUrl` 调用 `um-realtime` 内部接口（图片拉取直接流式透传 `HttpCompletionOption.ResponseHeadersRead`）。
  - `AdminBffEndpoints` 暴露受 Admin SSO 保护的：
    - `POST /api/admin/client-captures`
    - `GET /api/admin/client-captures/{requestId}`
    - `GET /api/admin/client-captures/{requestId}/image`

### D6. Admin Vue 交互（`ProjectListView.vue`）
- 仅在项目展开明细表的「抓拍机状态」列中，每个 `ipc.lprItems` 项旁放置「抓拍」链接按钮。
- 禁用条件：`!ipc.isConnected || ipc.clientType !== 'V2' || !ipc.supportsLprCapture || isUnsupportedVendor(item.deviceType)`，附明确 tooltip 原因；工控机在线且抓拍机探针离线时仍允许点击。
- 点击弹出临时预览对话框：展示抓拍中计时（1s 轮询，30s 超时）、成功后展示大图（支持 `el-image` 缩放预览）+ 设备名/IP/厂商/抓拍时间/耗时/大小 +「重新抓拍」「下载图片」「关闭」；失败展示错误码与原因并支持一键重试；弹窗关闭时停止轮询。

## Risks / Trade-offs

- **臻识真机固件差异**：已通过 DLL 二进制导出与指令确认 `VzLPRClient_GetSnapImageToBuf` 签名，但不同现场硬件固件仍需在上线前真机抽测一次。
- **单实例 Realtime 假设**：与 `ClientLogAppService` / `ClientOtaAppService` 一致，当前 `um-realtime` 为单实例；若未来扩多实例，可将元数据迁入 Redis 并挂共享卷。
- **并发覆盖语义**：同一抓拍机短时间内连续点击两次抓拍时，后者会标记前者 `Superseded` 并覆写同一磁盘文件，符合「临时预览、可立即覆盖」的产品决策。
