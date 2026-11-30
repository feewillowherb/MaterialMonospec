# Change: 统一全产品「开机自启（含自动拉起保活）」与 Admin 平台客户端配置只读查看

## Why

1. **现有「开机自启」与后台保活割裂且依赖外部 `.ps1` 脚本**：
   - `SettingsWindow` 中已有的「开机自启」（`EnableAutoStart`）仅写 `HKCU\...\Run` 注册表、默认关闭，只负责登录时启动一次，崩溃或被关闭后不会自动拉起。
   - 此前为 `MaterialClient.Urban` 落地的计划任务看门狗依赖外部 `urban-watchdog-tick.ps1` 与手工执行 `install-urban-watchdog.ps1`，既未集成进客户端设置，也未覆盖 `MaterialClient.Recycle`、`MaterialClient.Standard`、`MaterialClient.SolidWaste`，且卸载时不会自动清理计划任务与历史注册表残留，定时拉起 PowerShell 还存在偶发黑框闪烁问题。
2. **Admin 平台无法查看现场客户端实际配置**：
   - 运维人员在 Admin 平台可以看到客户端在线状态、版本与外设状态，但无法远程核对某台工控机当前的「开机自启/保活是否生效」以及完整的地磅、摄像头、车牌识别、称重与系统配置，排障仍需远程桌面登录工控机。

## What Changes

- **全产品合并「开机自启」与「自动拉起保活」为单一开关（仍命名「开机自启」，默认开启）**：
  - 适用全部 4 个桌面宿主：`MaterialClient.Standard`、`MaterialClient.SolidWaste`、`MaterialClient.Urban`、`MaterialClient.Recycle`。
  - 扩展 `HostProductIdentity` 覆盖全部 4 个产品，统一管理各产品独立的计划任务名（如 `MaterialClient.Urban.Watchdog`）、单实例 `Mutex` 名和历史 `HKCU\Run` 键名。
  - 将 `SystemSettings.EnableAutoStart` 默认值调整为 `true`（首次安装/首次启动默认启用）。
  - 升级 `WindowsAutoStartService`：开启「开机自启」时注册当前交互用户会话的 Windows 计划任务（`AtLogOn` + 每 2 分钟重复，免 UAC），并清理同产品历史 `HKCU\...\Run` 残留；关闭时删除计划任务并确保清理历史注册表项。
  - 状态真源按需对账（不新建专门后台轮询 Worker）：应用启动时一次性对账修复、打开设置窗口时查询真实计划任务状态、保存设置时同步增删计划任务并刷新内存状态缓存。
- **彻底去除外部 `.ps1` 依赖，并确保卸载零残留**：
  - 为全部 4 个宿主 `Program.Main` 统一增加 `--watchdog-tick` 轻量无窗入口（复用共享 `ProcessWatchdogTick`）：检测 `.updating.lock`（10 分钟内有效则跳过，避免与 Velopack OTA 冲突）与目标进程/单实例 `Mutex` 存活状态，未运行时拉起当前宿主 exe 后立即退出，零黑框、不依赖 `.ps1` 文件。
  - 在 `VelopackApp.Build()` 中接入 `OnBeforeUninstallFastCallback`（以及提供 `--cleanup-autostart` 卸载清理参数供非 Velopack 安装器调用），卸载时自动删除本产品的 Windows 计划任务并清理 `HKCU\...\Run` 下对应注册表值，确保注册表与计划任务零残留。
- **Admin 平台提供客户端完整配置只读查看（当前不做远程修改）**：
  - 客户端在 `MaterialClient.Common` 新增脱敏后的完整配置快照模型 `ClientConfigSnapshotPayload`（通过静态投影方法 `FromSettings(...)` 构建，包含：开机自启配置与计划任务实际生效状态、系统设置、地磅串口设置、摄像头列表、车牌识别列表、称重配置、语音播报、单据扫描仪及 Urban 扩展配置；显式过滤所有密码/密钥等敏感字段）。
  - 复用现有 30s 心跳链路（`ClientHeartbeatBackgroundWorker` → `DeviceStatusHub.ClientHeartbeat` → Redis），从内存缓存中附带配置快照（或携带配置哈希按变更/会话注册上报，避免热路径读 SQLite）。
  - `UrbanManagement.Core` / `UrbanManagement.Admin` 缓存客户端最新配置快照并提供只读查询 API；Admin Vue 端在客户端运维列表/详情中新增「查看配置」只读抽屉，分模块展示客户端完整脱敏配置，不提供任何远程修改入口。

## Capabilities

### New Capabilities
- `admin-client-config-readonly`: 客户端完整脱敏配置快照上报、服务端 Redis 缓存及 Admin 平台只读配置查看面板（不含远程修改）。

### Modified Capabilities
- `system-configuration`: 将「Windows 开机自启配置」与「设置与注册表同步」升级为全产品（Standard / SolidWaste / Urban / Recycle）统一的交互式 Windows 计划任务（登录自启 + 2 分钟自动拉起保活），默认开启、零 `.ps1` 依赖、按需状态对账、卸载时彻底清理计划任务与注册表残留。
- `urban-velopack-ota`: 用内置 `--watchdog-tick` 与 Velopack `OnBeforeUninstallFastCallback` 替代外部 `urban-watchdog-tick.ps1` / `install-urban-watchdog.ps1` 依赖，同时保持 `.updating.lock` 互斥语义。

## Impact

- **受影响仓库**：
  - `repos/MaterialClient`（Mode A：分支 `update-client-autostart-watchdog-and-admin-config-view`）：`MaterialClient.Common`、`MaterialClient.UI`、`MaterialClient.Desktop.Hosting`、`MaterialClient`、`MaterialClient.SolidWaste`、`MaterialClient.Urban`、`MaterialClient.Recycle` 及对应单元测试。
  - `repos/UrbanManagement`（Mode A：分支 `update-client-autostart-watchdog-and-admin-config-view`）：`UrbanManagement.Core`、`UrbanManagement.Realtime`、`UrbanManagement.Admin`（后端 API + Vue 前端 `client/src`）及对应单元测试。
- **向后兼容性**：
  - `ClientHeartbeatDto` 新增可选可空字段（`ConfigSnapshot` / `AutoStartStatus`），1.0 与旧 2.0 客户端无感兼容。
  - 存量已开启 `HKCU\Run` 的机器在升级启动对账时平滑迁移为计划任务并清理旧注册表项，不出现双实例或残留项。
