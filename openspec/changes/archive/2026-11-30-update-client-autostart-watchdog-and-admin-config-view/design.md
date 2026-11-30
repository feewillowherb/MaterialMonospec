# Design: 统一全产品「开机自启（含自动拉起保活）」与 Admin 客户端配置只读查看

## Context

当前 `MaterialClient` 存在 4 个桌面宿主：`MaterialClient`（Standard）、`MaterialClient.SolidWaste`、`MaterialClient.Urban`、`MaterialClient.Recycle`，共享 `MaterialClient.Common` 与 `MaterialClient.UI`（含 `SettingsWindow`）。
此前：
- `WindowsAutoStartService` 仅写 `HKCU\Software\Microsoft\Windows\CurrentVersion\Run`，且 `HostProductIdentity` 只区分了 `Standard` 与 `SolidWaste`，导致 `Urban` / `Recycle` 无法隔离自启项且无崩溃拉起能力。
- `urban-velopack-ota` 采用了独立的 PowerShell 看门狗脚本（`install-urban-watchdog.ps1` / `urban-watchdog-tick.ps1`），未接入设置页、未在卸载时清理、且每 2 分钟执行 PowerShell 易闪黑框。
- Admin 平台通过 `DeviceStatusHub.ClientHeartbeat`（30s 周期）与 Redis 展示客户端在线状态与外设快照，但缺少客户端配置快照展示。

## Goals / Non-Goals

### Goals
1. **统一「开机自启」语义**：在全部 4 个宿主中，设置页仍保留单一开关名称「开机自启」，开启即同时生效「用户登录自动启动」+「异常退出后 ≤2 分钟自动拉起保活」，默认开启。
2. **零外部 `.ps1` 依赖**：通过宿主自身 WinExe 的 `--watchdog-tick` 参数执行巡检与拉起，避免黑框闪烁和外部脚本丢失问题。
3. **卸载零残留**：通过 Velopack `OnBeforeUninstallFastCallback`（以及通用 `--cleanup-autostart` 命令行入口）在卸载时彻底删除本产品的 Windows 计划任务和历史 `HKCU\Run` 注册表值。
4. **按需状态真源对账**：不新增独立后台轮询 Worker；在启动时、打开设置时、保存设置时按需对账与同步，并维护轻量内存缓存供心跳上报。
5. **Admin 完整配置只读展示**：在 Admin 平台查看客户端脱敏后的完整配置（含开机自启配置与计划任务实际生效状态），当前不做远程修改。

### Non-Goals
- 不做 Admin 远程修改/下发客户端配置（留待后续变更）。
- 不做 Windows Service（避开 Session 0 无法直接拉起 Avalonia 前台窗口的问题）。
- 不在本变更中实现主窗口强制置前或禁用关闭口令（可另开独立变更）。

## Decisions

### 1. 扩展 `HostProductIdentity` 覆盖全部 4 个宿主

在 `MaterialClient.Common/Hosting/HostProductIdentity.cs` 中扩展 `HostProduct` 枚举为：
`Standard`、`SolidWaste`、`Urban`、`Recycle`。

各宿主 `Program.Main` 最早期显式调用 `HostProductIdentity.Use(...)`（在 `--watchdog-tick`、Velopack 钩子与 Mutex 之前）：

| 宿主 | `HostProduct` | 计划任务名 (`AutoStartTaskName`) | 单实例 Mutex 名 | 历史注册表清理键名 (`LegacyRegistryValueNames`) |
|------|---------------|----------------------------------|-----------------|------------------------------------------------|
| `MaterialClient` | `Standard` | `MaterialClient.Standard.Watchdog` | `MaterialClient_SingleInstance_Mutex` | `MaterialClient` |
| `MaterialClient.SolidWaste` | `SolidWaste` | `MaterialClient.SolidWaste.Watchdog` | `MaterialClient_SolidWaste_SingleInstance_Mutex` | `MaterialClient.SolidWaste` |
| `MaterialClient.Urban` | `Urban` | `MaterialClient.Urban.Watchdog` | `MaterialClient_Urban_SingleInstance_Mutex` | `MaterialClient.Urban` |
| `MaterialClient.Recycle` | `Recycle` | `MaterialClient.Recycle.Watchdog` | `MaterialClient_Recycle_SingleInstance_Mutex` | `MaterialClient.Recycle` |

> 清理历史注册表时仅删除本产品对应的值名，避免误删同机安装的其他产品项。

### 2. 无 `.ps1` 的内置看门狗：`--watchdog-tick` + 共享静态逻辑

在 `MaterialClient.Common/Hosting/ProcessWatchdogRunner.cs` 提供无 DI 静态方法（遵循 `minimal-di`）：

```csharp
public sealed record WatchdogTickResult(bool Launched, string Reason);

public static class ProcessWatchdogRunner
{
    public static bool TryHandleCommandLine(string[] args, WatchdogHostOptions options);
    public static WatchdogTickResult ExecuteTick(WatchdogHostOptions options);
}
```

- 全部 4 个宿主的 `Program.Main` 在 `HostProductIdentity.Use(...)` 之后、`VelopackApp.Build().Run()` 之后（或之前均可，注意 Velopack 钩子参数优先）立即调用 `ProcessWatchdogRunner.TryHandleCommandLine(args, ...)`：
  - 若包含 `--watchdog-tick`：
    1. 检查 `.updating.lock`（顺序探测 `<InstallDrive>\ProgramData\<ProductDir>\.updating.lock`、`%ProgramData%\<ProductDir>\.updating.lock`、`<InstallRoot>\data\.updating.lock`、`<InstallRoot>\.updating.lock`），若存在且修改时间距今 `< 10` 分钟，直接返回退出（不拉起，防止与 OTA 切换冲突）。
    2. 尝试以 `Mutex.TryOpenExisting(SingleInstanceMutexName, out _)` 检测主实例是否已在运行；若已运行直接退出。
    3. 定位主程序路径（优先 `<InstallRoot>\current\<ExeName>`，回退当前 `Environment.ProcessPath`），使用 `ProcessStartInfo`（`WorkingDirectory = exeDir`）拉起主进程后立即退出。
  - 若包含 `--cleanup-autostart`：执行计划任务删除 + 本产品历史 `HKCU\Run` 清理后立即退出（供非 Velopack 安装器卸载阶段调用）。

### 3. 升级 `IWindowsAutoStartService` / `WindowsAutoStartService`

保持现有 DI 边界（涉及外部系统 I/O，符合 `minimal-di`），扩展查询返回值使用命名 `record`（禁止 tuple）：

```csharp
public sealed record AutoStartStatus(
    bool IsTaskRegistered,
    bool IsTargetPathMatched,
    bool HasLegacyRegistryEntry,
    string TaskName,
    string? RegisteredCommand);
```

- `EnableAutoStartAsync()`：
  - 通过 `schtasks.exe /Create /F /TN "<TaskName>" /XML "<TempXmlPath>"`（使用标准 Task Scheduler 1.2 XML）在当前登录用户交互会话下注册任务：
    - `<LogonTrigger><Enabled>true</Enabled></LogonTrigger>`（开机登录自动启动）
    - `<TimeTrigger>` 或在 `<LogonTrigger>` 上附加 `<Repetition><Interval>PT2M</Interval><StopAtDurationEnd>false</StopAtDurationEnd></Repetition>`（每 2 分钟重复巡检，且支持 `StartWhenAvailable`、`AllowStartIfOnBatteries`、`DontStopIfGoingOnBatteries`、`MultipleInstancesPolicy=IgnoreNew`）
    - `<Exec><Command>"<ExecutablePath>"</Command><Arguments>--watchdog-tick</Arguments><WorkingDirectory><ExeDir></WorkingDirectory></Exec>`
    - `<Principal><LogonType>InteractiveToken</LogonType><RunLevel>LeastPrivilege</RunLevel></Principal>`（免 UAC）
  - 注册成功后，立即清理 `HKCU\Software\Microsoft\Windows\CurrentVersion\Run` 下本产品的历史注册表值。
- `DisableAutoStartAsync()`：
  - 执行 `schtasks.exe /Delete /F /TN "<TaskName>"`（任务不存在时视为成功，不抛异常）。
  - 同时删除 `HKCU\Software\Microsoft\Windows\CurrentVersion\Run` 下本产品的历史注册表值。
- `GetAutoStartStatusAsync()` / `IsAutoStartEnabledAsync()`：
  - 通过 `schtasks.exe /Query /TN "<TaskName>" /XML` 解析计划任务是否存在、执行命令是否包含当前 exe 路径及 `--watchdog-tick`。
- **所有外部命令调用均隐藏窗口（`CreateNoWindow = true`、`UseShellExecute = false`）并具备超时与容错日志**，任何失败均不阻塞应用主流程。

### 4. 默认开启与按需状态真源对账（不新建后台轮询 Worker）

- `SystemSettings.EnableAutoStart` 默认值改为 `true`。
- 三个同步时机：
  1. **应用启动时（一次性）**：4 个宿主的启动服务（`StartupService`、`RecycleStartupService`、`MaterialClientUrbanModule`）读取 DB 的 `EnableAutoStart` 并调用 `GetAutoStartStatusAsync()` 对账：
     - `EnableAutoStart == true` 且计划任务未注册或路径不匹配 → 自动调用 `EnableAutoStartAsync()` 补建/修复（包含 OTA 升级后路径校验）；
     - `EnableAutoStart == false` 且计划任务仍存在 → 调用 `DisableAutoStartAsync()` 清理；
     - 将结果写入共享内存缓存 `ClientConfigSnapshotCache`（无 DB 轮询）。
  2. **打开设置窗口时（一次性）**：`SettingsWindowViewModel` 加载时通过 `SettingsService`（符合 `viewmodel-no-repository`，ViewModel 不直接碰 Repository）获取 DB 配置和真实计划任务状态并展示。
  3. **保存设置时（一次性）**：`SettingsService.SaveSettingsAsync()` 先落库，再按 `EnableAutoStart` 同步调用 `EnableAutoStartAsync()` / `DisableAutoStartAsync()`，并刷新 `ClientConfigSnapshotCache` 触发配置快照版本递增。

### 5. 卸载零残留

- `MaterialClient.Urban`（及后续接入 Velopack 的宿主）在 `Program.Main` 中：
  ```csharp
  VelopackApp.Build()
      .OnBeforeUninstallFastCallback(_ => WindowsAutoStartCleaner.CleanupForCurrentProduct())
      .Run();
  ```
- `WindowsAutoStartCleaner.CleanupForCurrentProduct()` 为纯静态无 DI 方法：
  - 删除当前产品对应的 Windows 计划任务（`schtasks.exe /Delete /F /TN "<TaskName>"`）；
  - 删除 `HKCU\Software\Microsoft\Windows\CurrentVersion\Run` 中本产品对应的注册表值；
  - 内部吞掉异常仅记 Trace，确保绝不阻塞 Velopack 卸载流程。
- 同步删除/废弃原先仅用于手工注册的 `repos/MaterialClient/scripts/install-urban-watchdog.ps1` 与 `urban-watchdog-tick.ps1`（或在 `pack-urban-ota.ps1` 中不再依赖它们）。

### 6. Admin 平台完整客户端配置只读展示（脱敏快照）

- **数据结构（命名 `record` + 静态 `FromSettings` 投影，遵循 `type-owned-methods`）**：
  在 `MaterialClient.Common/Models/ClientConfigSnapshotPayload.cs` 定义脱敏配置快照：
  - `CapturedAtUtc`、`ConfigHash`（SHA256，用于服务端/前端快速判断变化）
  - `AutoStart`：`EnableAutoStart`（DB 期望值）、`IsWatchdogTaskActive`（计划任务真实生效状态）、`TaskName`
  - `System`：脱敏后的 `SystemSettings` 字段（如 `DefaultWeighingMode`、`DefaultDeliveryType`、`Urls`、`EnableTriggerLprCapture`、`TriggerLprCaptureDelayMs`、`MinDiffCharCount`、`CaptureStreamType`、`JpegQuality`、`EnableChunkedAttachmentUpload`、`UrbanAnomalyDetection` 等）
  - `Scale`：`ScaleSettings`（串口、波特率、协议类型、单位、稳定判定参数等）
  - `Weighing`：`WeighingConfiguration`（稳定性阈值、超重/偏载等配置）
  - `Cameras`：摄像头列表（名称、IP、端口、通道、用途/方向、启用状态；**脱敏过滤 `Password`，仅返回 `HasPassword: bool`**）
  - `LprDevices`：车牌识别设备列表（名称、类型、IP、端口、方向、启用状态；**脱敏过滤 `Password` / 密钥，仅返回 `HasPassword: bool`**）
  - `SoundDevice`：语音播报设备配置（串口/音量/启用状态等）
  - `DocumentScanner`：单据扫描仪配置
  - `Urban`：Urban 扩展配置摘要（如上传模式/开关等，过滤任何凭据字段）
- **传输与缓存（不阻塞 30s 热路径）**：
  - `ClientHeartbeatPayload` / `ClientHeartbeatDto` 新增可空属性 `ClientConfigSnapshotPayload? ConfigSnapshot`。
  - 客户端维护轻量内存快照缓存 `ClientConfigSnapshotCache`（仅在启动对账完成、保存设置后更新），`ClientHeartbeatBackgroundWorker` 仅在首次心跳或 `ConfigHash` 发生变化时随心跳携带完整 `ConfigSnapshot`（其余周期仅携带 `ConfigHash` 或轻量摘要），既保证 Admin 始终能看到最新完整配置，又避免每 30s 重复传输大 JSON 与读 SQLite。
  - 服务端 `DeviceStatusService.HandleHeartbeatAsync` 收到非空 `ConfigSnapshot` 时，写入 Redis 独立键（如 `client:config:{ProductCode}:{ClientId}`，保留周期与客户端离线保留周期一致），并在客户端列表摘要中暴露 `EnableAutoStart` / `IsWatchdogTaskActive` / `ConfigUpdatedAtUtc`。
- **Admin 后端 API 与 Vue 前端**：
  - 在 `UrbanManagement.Admin` 新增只读端点：`GET /api/admin/clients/{productCode}/{clientId}/config`（返回脱敏配置快照 JSON 及采集时间；仅读，无 PUT/POST 修改接口）。
  - 在 Admin Vue（`ClientUpdatesView.vue` / 客户端运维表格）每行增加「查看配置」按钮，点击打开只读抽屉 `ClientConfigDrawer.vue`，按分组标签（开机自启与保活 / 系统与称重 / 地磅串口 / 摄像头 / 车牌识别 / 语音与外设 / 原始 JSON 只读视图）清晰展示。

## Risks / Trade-offs

- **风险 1：`schtasks.exe` 在不同 Windows 语言环境下的 `/Query /XML` 解析兼容性**
  - 缓解：使用 `/Query /TN "<TaskName>" /XML`（XML Schema 为微软固定英文节点 `<Task>/<Actions>/<Exec>/<Command>`，不受中文/英文系统区域输出文本影响），彻底避免解析本地化纯文本表格。
- **风险 2：首次升级将 `EnableAutoStart` 默认值改为 `true` 对已有“未显式设置过”的历史库的影响**
  - 缓解：`SystemSettings` 反序列化时，历史已落库的 JSON 中若显式存有 `"EnableAutoStart": false`，不会覆盖用户明确关闭的意图；仅新建默认 `SystemSettings` 实例时默认为 `true`。对于 Urban 首次迁移场景，可在文档/发布说明中明确。
- **风险 3：脱敏遗漏敏感字段**
  - 缓解：采用**显式白名单投影**（`ClientConfigSnapshotPayload.FromSettings(...)` 手工映射字段，绝不直接序列化原始 `SettingsEntity` JSON），并编写单元测试断言快照序列化结果不包含任何测试密码字符串。
