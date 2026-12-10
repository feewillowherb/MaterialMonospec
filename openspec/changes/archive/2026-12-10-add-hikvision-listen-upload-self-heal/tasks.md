# Tasks: add-hikvision-listen-upload-self-heal

> 分支模式：Mode A（Trunk-direct），改动仓 `repos/MaterialClient` 须在首次改代码前切至同名分支 `add-hikvision-listen-upload-self-heal`。

## 1. Hikvision SDK Config P/Invoke & Struct Layout (`repos/MaterialClient`)

- [x] 1.1 在 `HikvisionSdk` 中新增 `NET_DVR_GetDVRConfig`、`NET_DVR_SetDVRConfig` 声明及命令常量 `NET_DVR_GET_NETCFG_V30` (`1000`)、`NET_DVR_SET_NETCFG_V30` (`1001`)、`NET_ITS_GET_UPLOAD_CFG` (`5065`)、`NET_ITS_SET_UPLOAD_CFG` (`5066`)，以及 `NET_DVR_IPADDR`、`NET_DVR_ETHERNET_V30`、`NET_DVR_PPPOECFG`、`NET_DVR_NETCFG_V30`、`NET_ITS_TRAFFIC_DATA_HOST`、`NET_ITS_UPLOAD_CFG` 结构体定义。
- [x] 1.2 实现原始 `byte[]` 缓冲的局部字段读写辅助（按 `Marshal.OffsetOf` 读写 `NETCFG_V30` 报警主机与 `ITS_UPLOAD_CFG` host1），确保不破坏网卡、网关、DNS、PPPoE 等其他字段。

## 2. Event-Decoupled Self-Heal Service (`repos/MaterialClient`)

- [x] 2.1 统一事件 ETO 为 `MaterialClient.Common/Events/HikvisionListenUploadSelfHealRequestedEto.cs`（`class` + primary constructor，携带 `Config`、`ListenLocalIp`、`ListenLocalPort`、`TriggerReason`）并抽取 `HikvisionListenEndpointParser.ParseUrl` 供多入口复用。
- [x] 2.2 新增 `MaterialClient.Common/Services/Hikvision/HikvisionListenUploadAligner.cs`，包含 `ListenUploadAlignStatus`、`ListenUploadTargetOutcome`、`ListenUploadAlignResult`、`ILprListenUploadAligner`、`IHikvisionConfigGateway` 与 `HikvisionListenUploadAligner`（仅海康处理、非海康 `SkippedUnsupported`、按 `deviceIp` 10 分钟冷却与防重入、复用 `IHikvisionLoginSessionStore`、`StartListen` 绑定 IP 优先 + 路由表推导、先 `Get` 判等、不一致才 `Set` + re-`Get` 校验、脱敏英文日志）。
- [x] 2.3 订阅者 `MaterialClient.Common/Services/Hikvision/HikvisionListenUploadSelfHealEventHandler.cs`（实现 `ILocalEventHandler<HikvisionListenUploadSelfHealRequestedEto>`，`[AutoConstructor]` + `ITransientDependency`，异常兜底不抛出，不补拍）。
- [x] 2.4 更新 `HikvisionLprService.ScheduleShootCallbackWarning` 与 `ClientLprCaptureService.HandleCaptureCommandAsync`：分别在 5 秒无回调超时与 UrbanManagement 远程抓拍完成后，通过已有 `_localEventBus` fire-and-forget 发布 `HikvisionListenUploadSelfHealRequestedEto`（共享 10 分钟单设备冷却、不新增构造依赖、不补拍、不阻塞远程预览图上传）。

## 3. Unit Tests & Build Verification (`repos/MaterialClient`)

- [x] 3.1 单元测试覆盖：结构体 `Marshal.SizeOf` / 偏移量、原始字节局部覆写不破坏相邻字节、非海康返回 `SkippedUnsupported`、配置已一致返回 `AlreadyAligned` 且不调用 `Set`、报警主机/ITS 不一致时 `Set` + re-`Get` 返回 `Updated` / `PartialUpdated`、单设备 10 分钟冷却与跨设备隔离、双入口（5s 超时 + 远程抓拍）共享冷却、具体绑定 IP vs `0.0.0.0` 路由推导、`HikvisionLprService` 与 `ClientLprCaptureService` 发布事件且不阻塞/不补拍、Handler 异常兜底。
- [x] 3.2 运行 `dotnet build` 与 `dotnet test`，确保全部新增与相关既有海康 / `ClientLprCaptureService` 测试通过。
