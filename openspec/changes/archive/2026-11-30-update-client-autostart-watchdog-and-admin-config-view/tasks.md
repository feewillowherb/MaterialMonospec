# Tasks: 统一全产品「开机自启（含自动拉起保活）」与 Admin 客户端配置只读查看

## 1. MaterialClient（`repos/MaterialClient`）

### 1.1 全产品身份与内置无窗看门狗
- [x] 1.1.1 扩展 `src/MaterialClient.Common/Hosting/HostProductIdentity.cs`，支持 `Standard`、`SolidWaste`、`Urban`、`Recycle` 四个产品枚举及对应的 `AutoStartTaskName`、`SingleInstanceMutexName`、`LegacyRegistryValueName`、`ProductDataFolderName`
- [x] 1.1.2 在 `src/MaterialClient.Common/Hosting/` 新增纯静态无 DI 的 `ProcessWatchdogRunner`（含命名 `record` `WatchdogHostOptions`、`WatchdogTickResult`），实现 `--watchdog-tick`（`.updating.lock` 10 分钟互斥检测、单实例 `Mutex` 存活检测、拉起主进程）与 `--cleanup-autostart`
- [x] 1.1.3 在 `src/MaterialClient.Common/Hosting/` 新增纯静态 `WindowsAutoStartCleaner.CleanupForCurrentProduct()`，实现删除本产品计划任务及清理本产品 `HKCU\...\Run` 残留
- [x] 1.1.4 更新 4 个宿主 `Program.cs`（`MaterialClient`、`MaterialClient.SolidWaste`、`MaterialClient.Urban`、`MaterialClient.Recycle`）：早期声明 `HostProductIdentity.Use(...)`，接入 `--watchdog-tick` / `--cleanup-autostart`；在 `MaterialClient.Urban/Program.cs` 的 `VelopackApp.Build()` 中接入 `OnBeforeUninstallFastCallback` 调用 `WindowsAutoStartCleaner.CleanupForCurrentProduct()`

### 1.2 升级「开机自启」服务与默认开启对账
- [x] 1.2.1 将 `SystemSettings.EnableAutoStart` 默认值改为 `true`
- [x] 1.2.2 升级 `IWindowsAutoStartService` / `WindowsAutoStartService`：新增命名 `record` `AutoStartStatus` 与 `GetAutoStartStatusAsync()`，改用 `schtasks.exe` XML 注册/查询/删除当前用户交互式计划任务（`AtLogOn` + 每 2 分钟重复，执行 `<ExePath> --watchdog-tick`），开启/关闭时同步清理历史 `HKCU\...\Run` 残留
- [x] 1.2.3 在全部 4 个宿主的启动流程（`StartupService`、`RecycleStartupService`、`MaterialClientUrbanModule`）统一接入启动一次性对账逻辑（不新建后台轮询 Worker）
- [x] 1.2.4 更新 `SettingsService` 与 `SettingsWindowViewModel`：打开设置时通过 Service 查询真实计划任务状态回显，保存时同步增删计划任务并刷新内存配置快照缓存
- [x] 1.2.5 移除或清理不再依赖的外部看门狗脚本 `scripts/install-urban-watchdog.ps1`、`scripts/urban-watchdog-tick.ps1` 并确认 `scripts/pack-urban-ota.ps1` 与测试同步更新

### 1.3 客户端脱敏配置快照与心跳上报
- [x] 1.3.1 在 `src/MaterialClient.Common/Models/` 新增命名 `record` `ClientConfigSnapshotPayload` 及静态白名单脱敏投影 `FromSettings(SettingsEntity, AutoStartStatus)`（过滤所有密码/密钥，仅暴露 `HasPassword`）与 `ConfigHash` 计算
- [x] 1.3.2 新增轻量内存缓存 `ClientConfigSnapshotCache`（仅在启动对账与 `SettingsService.SaveSettingsAsync` 时更新）
- [x] 1.3.3 扩展 `ClientHeartbeatPayload` 增加可空 `ConfigSnapshot` 与 `ConfigHash` 字段，在 `ClientHeartbeatBackgroundWorker` 中于首次心跳或 `ConfigHash` 变化时随心跳上报，不增加 SQLite 热路径读取
- [x] 1.3.4 补充 `MaterialClient` 单元测试：验证 `HostProductIdentity` 四产品隔离、`ProcessWatchdogRunner` `.updating.lock` 互斥与 Mutex 检测、`WindowsAutoStartService` XML 生成/解析、`ClientConfigSnapshotPayload.FromSettings` 脱敏断言（无明文密码泄漏）

## 2. UrbanManagement（`repos/UrbanManagement`）

### 2.1 服务端心跳接收与 Redis 缓存
- [x] 2.1.1 扩展 `UrbanManagement.Core/Models/ClientSessionDtos.cs` 中的 `ClientHeartbeatDto`（可空向后兼容字段 `ConfigHash`、`ConfigSnapshot` 及嵌套命名 `record`）
- [x] 2.1.2 更新 `DeviceStatusService.HandleHeartbeatAsync`：收到非空 `ConfigSnapshot` 时持久化至 Redis 独立键 `client:config:{ProductCode}:{ClientId}`，并在客户端在线摘要中更新 `EnableAutoStart` / `IsWatchdogTaskActive` / `ConfigUpdatedAtUtc`
- [x] 2.1.3 在 `UrbanManagement.Core` 新增只读查询方法 `GetClientConfigSnapshotAsync(int productCode, string clientId)`

### 2.2 Admin 后端 API 与 Vue 只读配置抽屉
- [x] 2.2.1 在 `UrbanManagement.Admin` 新增只读接口 `GET /api/admin/clients/{productCode}/{clientId}/config`（仅提供 GET，无任何修改接口）
- [x] 2.2.2 在 `UrbanManagement.Admin/client/src/api/` 封装 `fetchClientConfigSnapshot(productCode, clientId)`
- [x] 2.2.3 在 `UrbanManagement.Admin/client/src/components/` 新增只读抽屉组件 `ClientConfigDrawer.vue`，分组展示开机自启与保活状态、系统与称重、地磅串口、摄像头、车牌识别、语音与扫描外设及只读 JSON 视图
- [x] 2.2.4 在 Admin 客户端运维列表（如 `ClientUpdatesView.vue`）展示开机自启/保活状态标签并增加「查看配置」入口按钮
- [x] 2.2.5 补充 `UrbanManagement` 后端单元测试（心跳配置缓存与只读查询、老客户端缺省配置兼容）并完成 Admin Vue 构建验证（`npm run build`）
