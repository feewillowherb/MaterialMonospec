# Design: add-hikvision-listen-upload-self-heal

## Context

- `HikvisionLprService.TriggerCaptureAsync` 在 `NET_DVR_ContinuousShoot` 成功后会通过 `ScheduleShootCallbackWarning` 启动 5 秒超时定时器；若窗口内未收到 `COMM_UPLOAD_PLATE_RESULT` 或 `COMM_ITS_PLATE_RESULT`，记录一条 Warning 日志。
- `HikvisionLprService` 已通过 `IHikvisionLoginSessionStore` 管理单设备长会话，并已注入 ABP `ILocalEventBus`。
- 本设计基于调研文档 `docs/2026-12-10-hikvision-auto-listen-upload-cfg/` 及实机探针 Run `2026-12-10T132832`、`2026-12-10T132847`。

## Goals / Non-Goals

### Goals

- 当海康 LPR 触发 `no plate/ITS callback within 5s` 时，异步检查并对齐设备的监听上传主机（`NET_DVR_NETCFG_V30` 报警主机，及设备支持时的 `NET_ITS_UPLOAD_CFG` host1）。
- 通过 `ILocalEventBus` 解耦 `HikvisionLprService` 与自愈实现，不给 `HikvisionLprService` 增加新的构造依赖，也避免反向依赖。
- 严格遵守 `hikvision-session-lifecycle` 单设备单会话规范（复用 `IHikvisionLoginSessionStore`）及 `NET_DVR_NETCFG_V30` 原始字节局部覆写安全边界。
- 通过单设备 10 分钟冷却与互斥锁防止写放大；不补拍，避免延迟回调串车。

### Non-Goals

- 不修改任何 UI / 设置页面。
- 不为臻识（`Vzvision`）或华夏智信（`Huaxiazhixin`）实现设备配置写入（统一返回 `SkippedUnsupported`）。
- 不修改 `ContinuousShoot` 成功判定或防火墙规则。

## Decisions

### 1. 事件解耦（ABP `ILocalEventBus` + ETO 约定）

遵循 `repos/MaterialClient/AGENTS.md` 的 ABP LocalEventBus 事件约定：

- **ETO**：`MaterialClient.Common/Events/HikvisionListenUploadSelfHealRequestedEto.cs`
  ```csharp
  public class HikvisionListenUploadSelfHealRequestedEto(
      LicensePlateRecognitionConfig config,
      string? listenLocalIp,
      int listenLocalPort,
      string triggerReason)
  {
      public LicensePlateRecognitionConfig Config { get; } = config;
      public string? ListenLocalIp { get; } = listenLocalIp;
      public int ListenLocalPort { get; } = listenLocalPort;
      public string TriggerReason { get; } = triggerReason;
  }
  ```
- **发布方 1（5 秒无回调）**：`HikvisionLprService.ScheduleShootCallbackWarning` 5 秒超时分支在写完 Warning 后，从 `_deviceConfigs` 取出对应 `LicensePlateRecognitionConfig`，若有效则 fire-and-forget 发布 `HikvisionListenUploadSelfHealRequestedEto`（携带当前 `_listenLocalIp`、`_listenLocalPort` 与 `TriggerReason = "ShootCallbackTimeout"`）。
- **发布方 2（UrbanManagement 远程抓拍）**：`ClientLprCaptureService.HandleCaptureCommandAsync` 在解析出白名单海康配置并完成 `CaptureWithTimeoutAsync` 后，使用共享解析器 `HikvisionListenEndpointParser.ParseUrl(settings.SystemSettings.Urls)` 解析监听端点，fire-and-forget 发布 `HikvisionListenUploadSelfHealRequestedEto`（`TriggerReason = "RemoteCaptureCommand"`）。不新增构造依赖、不阻塞远程预览图上传。
- **订阅方**：`MaterialClient.Common/Services/Hikvision/HikvisionListenUploadSelfHealEventHandler.cs`
  - 实现 `ILocalEventHandler<HikvisionListenUploadSelfHealRequestedEto>`，标注 `[AutoConstructor]` + `ITransientDependency`。
  - 调用单例 `ILprListenUploadAligner.AlignAsync(...)`，两个入口天然共享同一单设备 10 分钟冷却与防重入；外层 try-catch 兜底，绝不向总线或调用方抛未处理异常。

### 2. 对齐服务抽象与结果模型（`record` 替代 `tuple`）

文件：`MaterialClient.Common/Services/Hikvision/HikvisionListenUploadAligner.cs`（遵循同文件组织约定，Interface 在前，Impl 在后）：

```csharp
public enum ListenUploadAlignStatus
{
    AlreadyAligned,
    Updated,
    PartialUpdated,
    SkippedUnsupported,
    SkippedCooldown,
    SkippedNoListenTarget,
    Failed
}

public sealed record ListenUploadTargetOutcome(
    bool Supported,
    bool Updated,
    string? BeforeHost,
    string? AfterHost,
    uint? SdkErrorCode,
    string? Message);

public sealed record ListenUploadAlignResult(
    ListenUploadAlignStatus Status,
    LprDeviceType DeviceType,
    string? ExpectedHost,
    ListenUploadTargetOutcome? AlarmHost,
    ListenUploadTargetOutcome? ItsUploadHost,
    string? Message);

public interface ILprListenUploadAligner
{
    Task<ListenUploadAlignResult> AlignAsync(
        LicensePlateRecognitionConfig config,
        string? listenLocalIp,
        int listenLocalPort,
        CancellationToken cancellationToken = default);
}
```

- `HikvisionListenUploadAligner` 注册为 `ISingletonDependency`（满足 `minimal-di`：有外部设备 I/O 且维护单设备冷却与并发状态）。
- `ResolvedDeviceType != LprDeviceType.Hikvision` 时立即返回 `SkippedUnsupported`（仅 `Debug` 日志）。

### 3. 目标 `listenHost` 推导策略

1. 端口校验：`listenLocalPort` 必须在 `1..65535`，否则返回 `SkippedNoListenTarget`。
2. IP 推导：
   - 若 `listenLocalIp` 是具体非通配单播 IPv4（非空、非 `0.0.0.0`、非 `localhost`/`127.0.0.1`），**必须直接使用该 IP**（保证与 `StartListen_V30` 实际绑定网卡一致）。
   - 若 `listenLocalIp` 为 `0.0.0.0` 或空，则按通往 `config.Ip` 的系统路由表推导本机出站 IPv4（使用 `UdpClient.Connect(deviceIp, devicePort)` 读取 `LocalEndPoint`，不发网络包）；若失败，回退至按网卡真实 `IPv4Mask` 匹配同子网 IPv4。
   - 若仍无法得到有效非回环 IPv4，返回 `SkippedNoListenTarget`，禁止将 `0.0.0.0` 写入设备。

### 4. 会话复用与原始字节局部覆写

- **会话获取**：通过 `IHikvisionLoginSessionStore.Acquire(config.Ip, port, userName, password)` 获取 `userId`，并在 `finally` 中 `Release(key)`（因 `HikvisionLprService` 已持有 1 个引用，RefCount 仅短暂 +1/-1，不会登出长会话）。禁止直接调用 `NET_DVR_Login_V40` / `NET_DVR_Logout`。
- **NETCFG_V30 局部覆写**：
  - `NET_DVR_GetDVRConfig(userId, NET_DVR_GET_NETCFG_V30, unchecked((int)0xFFFFFFFF), buffer, size, out _)` 读入原始 `byte[]`。
  - 从原始缓冲按 `Marshal.OffsetOf<NET_DVR_NETCFG_V30>(nameof(struAlarmHostIpAddr))` 与 `nameof(wAlarmHostIpPort)` 读取当前值并与目标比较。
  - 若已一致：标记 `AlreadyAligned`，**不执行 `Set`**。
  - 若不一致：直接在原始 `byte[]` 的 `struAlarmHostIpAddr`（写 ASCII IPv4 + 剩余清零）和 `wAlarmHostIpPort` 偏移处覆写后调用 `NET_DVR_SetDVRConfig`，再 `Get` 校验。这样不会触碰网卡 IP、网关、DNS、PPPoE 等其他字节。
- **ITS_UPLOAD_CFG（可选补充）**：
  - 通道号解析自 `config.Channel`（无效或为空时回退 `1`）。
  - `Get` 失败（例如固件不支持命令 `5065`）时记 `Supported = false`，不视为整体失败。
  - `Get` 成功时检查 `struRemoteDataHost1`（`struHostAddr`、`wHostPort`、`dwDataType != 0`、`bySuspendUpload == 0`）；若已一致则跳过 `Set`；否则在原始 `byte[]` 对应偏移覆写（`dwDataType == 0` 时置 `0xFFFFFFFF`，`bySuspendUpload` 置 `0`）后 `Set` + re-`Get` 校验。
- **双路径状态合并**：
  - 两者均不支持/失败 → `Failed`。
  - 至少一条更新成功且另一条失败 → `PartialUpdated`。
  - 至少一条更新成功且无失败 → `Updated`。
  - 无更新且至少一条校验已一致（另一条已一致或不支持） → `AlreadyAligned`。

### 5. 单设备 10 分钟冷却与防重入

- 按 `config.Ip`（`StringComparer.OrdinalIgnoreCase`）维护：
  - `_inFlightDevices`（`ConcurrentDictionary<string, byte>`）：同一设备并发进入时直接返回 `SkippedCooldown`。
  - `_lastAttemptUtcByDeviceIp`（`ConcurrentDictionary<string, DateTimeOffset>`）：距上次尝试不足 `CooldownDuration`（默认 10 分钟）时直接返回 `SkippedCooldown`。
- 只要进入实际海康探测/对齐流程（无论结果是 `AlreadyAligned`、`Updated`、`PartialUpdated` 还是 `Failed`），均刷新冷却时间戳，避免在故障持续期间高频打设备。
- SDK P/Invoke 封装在可替换的内部网关接口 `IHikvisionConfigGateway`（默认调用 `HikvisionSdk`），便于单元测试在不依赖 `HCNetSDK.dll` 的前提下完整验证判等、局部字节覆写、双路径合并、冷却与并发互斥。

## Risks / Trade-offs

- **多端共用相机覆盖风险**：单槽位 `AlarmHost` 假定当前工控机独占该海康相机。通过「仅在 5s 无回调后触发」+「仅不一致时才写」已将影响面降到最低；后续若现场出现多端共用需求，可再扩展配置开关。
- **结构体对齐风险**：通过单元测试断言 `Marshal.SizeOf` 与关键字段 `Marshal.OffsetOf`，并采用原始 `byte[]` 局部覆写，最大限度规避 P/Invoke 往返破坏其他字段。
- **不补拍的取舍**：首次触发超时当次不会补救车牌，换取零串车风险与极简状态机；后续称重自动受益于已对齐的配置。
