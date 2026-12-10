# Proposal: add-hikvision-listen-upload-self-heal

## Why

在 MaterialClient（含 MaterialClient.Urban）现场使用海康 LPR（车牌识别）设备时，`ContinuousShoot` 触发成功但 5 秒内未收到 `COMM_UPLOAD_PLATE_RESULT` / `COMM_ITS_PLATE_RESULT` 回调（日志 `ContinuousShoot accepted but no plate/ITS callback within 5s`）的常见根因之一，是设备侧「远程报警主机（`NET_DVR_NETCFG_V30`）」或「ITS 远程数据主机（`NET_ITS_UPLOAD_CFG`）」配置的 IP / 端口与客户端 `NET_DVR_StartListen_V30` 实际监听端点不一致。

经实机探针验证（`pipelines/graphs/materialclient/hikvision-listen-upload-cfg-probe/runs/2026-12-10T132832` 与 `2026-12-10T132847`，详见 `docs/2026-12-10-hikvision-auto-listen-upload-cfg/`），HCNetSDK 的 `NET_DVR_GetDVRConfig` / `NET_DVR_SetDVRConfig` 可读写这两类配置，且用户已确认收敛方案并批准进入 OpenSpec 实现。

## What Changes

1. **事件解耦触发（双入口，共享 10 分钟单设备 CD）**：
   - **入口 1（称重无回调）**：在 `HikvisionLprService.ScheduleShootCallbackWarning` 5 秒超时记录 Warning 后，经由现有 ABP `ILocalEventBus` 发布 `HikvisionListenUploadSelfHealRequestedEto`（携带设备配置、当前 `StartListen` 实际监听 IP/端口与触发来源 `ShootCallbackTimeout`）。
   - **入口 2（UrbanManagement 远程抓拍）**：在 `ClientLprCaptureService.HandleCaptureCommandAsync` 收到 UrbanManagement 远程抓拍指令并完成本次抓拍后，若目标为海康设备，经由现有 `ILocalEventBus` 异步发布 `HikvisionListenUploadSelfHealRequestedEto`（携带配置、由 `SystemSettings.Urls` 解析出的监听 IP/端口与触发来源 `RemoteCaptureCommand`），不阻塞预览图上传，且**无需改动 UrbanManagement**。
2. **仅海康自愈对齐服务**：新增 `ILprListenUploadAligner` / `HikvisionListenUploadAligner` 与 `HikvisionListenUploadSelfHealEventHandler`：
   - 仅处理 `LprDeviceType.Hikvision`；臻识（`Vzvision`）及华夏智信（`Huaxiazhixin`）直接返回 `SkippedUnsupported`，不报错、不阻断。
   - 单例按设备 IP（`deviceIp`）独立维护 **10 分钟冷却**与单设备并发防重入，**两个入口天然共享同一冷却窗口**，避免空秤/无牌车、连续远程抓拍或防火墙阻断导致反复读写设备。
   - 复用 `IHikvisionLoginSessionStore` 长会话（遵守 `hikvision-session-lifecycle` 单设备单会话约束，不单独 `Login_V40` / `Logout`）。
   - 目标 `listenHost` 以 `StartListen` 实际绑定为准：绑定具体单播 IPv4 时直接使用；仅当绑定 `0.0.0.0` 时按系统路由表 / 真实子网掩码推导通往设备的本机出站 IPv4。
   - **先 Get 判等、仅不一致时 Set**：对 `NET_DVR_NETCFG_V30` 保留原始 `byte[]` 缓冲并按字段偏移局部覆写报警主机 IP/端口后再 `Set` + re-`Get` 校验；对 `NET_ITS_UPLOAD_CFG`（通道取 `config.Channel`，缺省 `1`）仅在 Get 成功且 host1 槽位不一致时 `Set` + re-`Get` 校验。
   - **自愈后不补拍**：不重发 `ContinuousShoot`，避免延迟回调串车，由后续称重自然生效。
3. **非目标**：
   - 不在设置页增加手动对齐按钮或设备报警主机展示 UI。
   - 不在启动或保存配置时无条件刷写设备配置。
   - 不替代 Windows 防火墙入站放行，不修改 `ContinuousShoot` 语义。

## Capabilities

### New Capabilities

- `hikvision-listen-upload-align`: 海康 LPR 5 秒无回调后基于事件解耦的监听上传主机（报警主机 + 可选 ITS 上传主机）自动对齐与冷却防抖能力。

### Modified Capabilities

- 无（复用既有 `hikvision-session-lifecycle` 长会话与 5 秒无回调超时检测机制，不改变其现有需求语义）。

## Impact

- **受影响仓库**：仅 `repos/MaterialClient`（`MaterialClient.Common` 与对应单元测试项目）。
- **分支策略**：Mode A（Trunk-direct），在 `repos/MaterialClient` 与主仓使用同名分支 `add-hikvision-listen-upload-self-heal`。
- **对其他子仓**：不涉及 `UrbanManagement`、`FdSoft.BasePlatform`。
- **对现有流程**：称重稳定与 `ContinuousShoot` 热路径零阻塞；配置已一致时仅只读 `Get` 零写入；非海康设备静默跳过。
