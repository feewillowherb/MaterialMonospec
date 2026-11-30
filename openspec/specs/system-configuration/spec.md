# 系统配置 规范

## Purpose
待定 - 由变更 implement-windows-auto-start 归档后创建。归档后更新目的。
## Requirements

### 需求：LPR 主动抓拍启用配置

系统 MUST 在 `SystemSettings` 类中提供 `EnableTriggerLprCapture` 布尔属性，用于控制是否启用通用 LPR 主动抓拍功能。该属性 MUST 通过 JSON 序列化持久化到配置存储中，MUST 在设置窗口的"车牌识别设置"区域提供对应的 UI 控件供用户修改。

#### 场景：属性默认值

- **当** 创建新的 `SystemSettings` 实例且未显式设置 `EnableTriggerLprCapture`
- **则** `EnableTriggerLprCapture` MUST 为 `false`

#### 场景：通过设置窗口修改

- **当** 用户在设置窗口的"车牌识别设置"区域勾选"启用 LPR 主动抓拍"复选框
- **且** 用户点击"保存"
- **则** 系统 MUST 将 `EnableTriggerLprCapture = true` 持久化到配置存储

#### 场景：通过设置窗口禁用

- **当** 用户在设置窗口的"车牌识别设置"区域取消"启用 LPR 主动抓拍"复选框
- **且** 用户点击"保存"
- **则** 系统 MUST 将 `EnableTriggerLprCapture = false` 持久化到配置存储

### Requirement: LPR 主动抓拍延迟配置

系统 MUST 在 `SystemSettings` 中提供 `TriggerLprCaptureDelayMs` 整型属性，表示启用 LPR 主动抓拍时，在调用设备 `TriggerCaptureAsync` 之前等待的毫秒数。该属性 MUST 通过 JSON 序列化持久化；MUST 在设置窗口「车牌识别设置」区域、「启用 LPR 主动抓拍」控件附近提供可编辑控件。保存时 MUST 将负值规范为 `0`。当 `EnableTriggerLprCapture` 为 `false` 时，延迟配置 MUST NOT 触发任何抓拍。

#### Scenario: 属性默认值

- **WHEN** 创建新的 `SystemSettings` 实例且未显式设置 `TriggerLprCaptureDelayMs`
- **THEN** `TriggerLprCaptureDelayMs` MUST 为 `0`

#### Scenario: 通过设置窗口修改并持久化

- **WHEN** 用户将「主动抓拍延迟(ms)」设为大于 0 的值并保存
- **THEN** 系统 MUST 将 `TriggerLprCaptureDelayMs` 持久化到配置存储

#### Scenario: 旧配置缺字段

- **WHEN** 加载的历史设置 JSON 不含 `TriggerLprCaptureDelayMs`
- **THEN** 反序列化后该属性 MUST 为 `0`

#### Scenario: 抓拍前应用延迟

- **GIVEN** `EnableTriggerLprCapture == true` 且 `TriggerLprCaptureDelayMs == 500`
- **WHEN** 系统在 WeightStabilized 阶段准备触发 LPR 主动抓拍
- **THEN** 系统 MUST 在调用 `TriggerCaptureAsync` 之前等待约 500 毫秒

#### Scenario: 零延迟不额外等待

- **GIVEN** `EnableTriggerLprCapture == true` 且 `TriggerLprCaptureDelayMs == 0`
- **WHEN** 系统触发 LPR 主动抓拍
- **THEN** 系统 MUST NOT 因延迟配置而插入额外等待

### 需求：Windows 开机自启配置

系统应提供在 Windows 启动时启用或禁用应用程序自动启动的功能，并保持数据库设置与 Windows 注册表同步。

#### 场景：在设置中启用自启
- **当** 用户在设置窗口中勾选“开机自动启动”
- **且** 用户点击“保存”按钮
- **则** 系统应：
  - 将 `EnableAutoStart = true` 保存到数据库
  - 在 `HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Run` 下创建注册表项
  - 注册表值名称：应用程序名称（如 "MaterialClient"）
  - 注册表值数据：可执行文件完整路径
  - 记录注册表操作成功日志

#### 场景：在设置中禁用自启
- **当** 用户在设置窗口中取消“开机自动启动”
- **且** 用户点击“保存”按钮
- **则** 系统应：
  - 将 `EnableAutoStart = false` 保存到数据库
  - 从 `HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Run` 删除对应注册表项
  - 记录注册表操作成功日志

#### 场景：检查自启状态
- **当** 系统需要确认当前自启状态
- **则** 系统应：
  - 从 `HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Run` 读取注册表项
  - 若项存在且与可执行路径一致则返回 `true`
  - 若项不存在或路径不匹配则返回 `false`

### 需求：设置与注册表同步

系统应保持数据库设置与 Windows 注册表状态一致，在检测到不一致时自动修复。

#### 场景：保存设置时同步
- **当** 通过 `SettingsService.SaveSettingsAsync()` 保存设置
- **则** 系统应：
  - 先将设置写入数据库
  - 若 `EnableAutoStart = true`，调用 `WindowsAutoStartService.EnableAutoStartAsync()`
  - 若 `EnableAutoStart = false`，调用 `WindowsAutoStartService.DisableAutoStartAsync()`
  - 确保保存后数据库与注册表状态一致

#### 场景：启动时修复不一致
- **当** 应用程序启动
- **且** 数据库中的 `EnableAutoStart` 与注册表状态不一致
- **则** 系统应：
  - 通过对比数据库设置与注册表状态检测不一致
  - 将数据库设置应用到注册表（修复不一致）
  - 记录修复操作以便排查
  - 正常继续启动（不同步失败时不阻塞启动）

#### 场景：启动时状态一致
- **当** 应用程序启动
- **且** 数据库中的 `EnableAutoStart` 与注册表状态一致
- **则** 系统应：
  - 记录状态一致
  - 不修改注册表继续启动

### 需求：注册表操作的错误处理

系统应妥善处理注册表操作失败，不阻塞应用程序功能。

#### 场景：注册表权限不足
- **当** 因权限不足导致注册表写入失败
- **则** 系统应：
  - 捕获 `UnauthorizedAccessException` 或 `SecurityException`
  - 记录包含异常详情的警告日志
  - 不抛出异常，继续应用流程
  - 允许设置保存完成（即使注册表失败，数据库更新仍可成功）

#### 场景：注册表不可用
- **当** 注册表不可用或损坏
- **则** 系统应：
  - 捕获与注册表相关的异常（`IOException`、`ArgumentException` 等）
  - 记录包含异常详情的错误日志
  - 不抛出异常，继续应用流程
  - 允许应用程序正常启动和运行

#### 场景：注册表读取失败
- **当** 状态检查时读取注册表项失败
- **则** 系统应：
  - 捕获异常并记录警告
  - 以保守默认值返回 `false`（假定自启已禁用）
  - 不抛出异常，继续应用流程

### 需求：JPEG 质量配置属性

系统 MUST 在 `SystemSettings` 类中提供 `JpegQuality` 整数属性，默认值为 75。该属性用于控制 Hikvision 相机抓拍的 JPEG 压缩质量。

#### 场景：默认值

- **当** 创建新的 `SystemSettings` 实例且未显式设置 `JpegQuality`
- **则** `JpegQuality` MUST 为 75

#### 场景：持久化值

- **当** 用户将 `JpegQuality` 设置为 1 到 100 之间的值并保存设置
- **则** 系统 MUST 通过 `ISettingsService` 持久化该值，并在下次应用程序启动时恢复

### 需求：设置窗口中的 JPEG 质量控件

系统 MUST 在设置窗口的相机设置区域（流类型选择器下方）显示一个 Slider 控件，允许用户调整 JPEG 压缩质量。

#### 场景：滑块范围和步长

- **当** 设置窗口显示
- **则** JPEG 质量 Slider MUST 最小值为 1，最大值为 100，步长为 5

#### 场景：滑块绑定到视图模型

- **当** 用户调整 JPEG 质量 Slider
- **则** `SettingsWindowViewModel` 中的 `JpegQuality` 响应式属性 MUST 通过 ReactiveUI 绑定立即更新

#### 场景：当前值显示

- **当** 设置窗口显示
- **则** 一个 TextBlock MUST 在 Slider 旁边显示当前 `JpegQuality` 值

#### 场景：保存和加载

- **当** 用户在设置窗口中点击保存
- **则** `systemSettings.JpegQuality` MUST 从 ViewModel 的 `JpegQuality` 属性设置
- **当** 设置加载时
- **则** ViewModel 的 `JpegQuality` MUST 从 `settings.SystemSettings.JpegQuality` 设置

### 需求：Windows 自启服务接口

系统应提供 `IWindowsAutoStartService` 接口，用于管理 Windows 自启功能。

#### 场景：服务注册
- **当** 应用程序初始化依赖注入容器
- **则** 系统应：
  - 将 `WindowsAutoStartService` 注册为 `IWindowsAutoStartService` 的实现
  - 使该服务可被注入到其他服务

#### 场景：服务方法
- **当** 使用 `IWindowsAutoStartService` 时
- **则** 系统应提供：
  - `Task EnableAutoStartAsync()`：在注册表中启用自启
  - `Task DisableAutoStartAsync()`：在注册表中禁用自启
  - `Task<bool> IsAutoStartEnabledAsync()`：检查当前注册表状态
  - 所有方法应为异步并返回相应类型
  - 所有方法应在内部处理异常（不向调用方抛出）

### 需求：ProductCode query interface

`ISettingsService` SHALL provide a method to query the current `ProductCode` derived from the stored `WeighingMode`.

#### Scenario: Get ProductCode from settings
- **WHEN** `GetProductCodeAsync()` is called
- **THEN** the system SHALL read the current `WeighingMode` from settings
- **AND** SHALL return `ProductCode.Standard` for `WeighingMode.Standard`
- **AND** SHALL return `ProductCode.SolidWaste` for `WeighingMode.SolidWaste`
- **AND** SHALL return `ProductCode.Urban` for `WeighingMode.UrbanMode`
- **AND** SHALL return `ProductCode.Recycle` for `WeighingMode.Recycle`

#### Scenario: Default ProductCode when no settings exist
- **WHEN** `GetProductCodeAsync()` is called and no settings record exists
- **THEN** the system SHALL create default settings
- **AND** SHALL return `ProductCode.Standard`

### 需求：SaveDefaultWeighingModeAsync supports UrbanMode

`ISettingsService.SaveDefaultWeighingModeAsync` SHALL correctly map `ProductCode.Urban` to `WeighingMode.UrbanMode`.

#### Scenario: Save Urban ProductCode
- **WHEN** `SaveDefaultWeighingModeAsync(ProductCode.Urban)` is called
- **THEN** the system SHALL set `DefaultWeighingMode = WeighingMode.UrbanMode`
- **AND** SHALL persist the settings

#### Scenario: Save Standard ProductCode
- **WHEN** `SaveDefaultWeighingModeAsync(ProductCode.Standard)` is called
- **THEN** the system SHALL set `DefaultWeighingMode = WeighingMode.Standard`

#### Scenario: Save SolidWaste ProductCode
- **WHEN** `SaveDefaultWeighingModeAsync(ProductCode.SolidWaste)` is called
- **THEN** the system SHALL set `DefaultWeighingMode = WeighingMode.SolidWaste`

#### Scenario: Save Recycle ProductCode
- **WHEN** `SaveDefaultWeighingModeAsync(ProductCode.Recycle)` is called
- **THEN** the system SHALL set `DefaultWeighingMode = WeighingMode.Recycle`
- **AND** SHALL persist the settings

### 需求：高拍仪启用配置（DocumentCameraEnabled）

系统 MUST 在 `SystemSettings` 中提供 `DocumentCameraEnabled` 布尔属性，控制高拍仪（USB 文档摄像头）是否参与应用启动与设备状态栏显示。

#### 场景：属性默认值

- **当** 创建新的 `SystemSettings` 实例且未显式设置 `DocumentCameraEnabled`
- **则** `DocumentCameraEnabled` MUST 为 `false`

#### 场景：持久化启用标志

- **当** 用户在设置中启用或禁用高拍仪并保存
- **则** 系统 MUST 通过 `ISettingsService` 持久化 `DocumentCameraEnabled`
- **且** MUST 在下次应用启动时恢复该值

#### 场景：未启用时不启动高拍仪

- **当** 应用启动且 `DocumentCameraEnabled` 为 `false`
- **则** 设备管理器 MUST NOT 将 USB/文档摄像头作为活动外设启动
- **且** 设备状态栏 MUST NOT 显示高拍仪指示项

#### 场景：启用时启动高拍仪

- **当** 应用启动且 `DocumentCameraEnabled` 为 `true`
- **则** 系统 MUST 按既有 USB 摄像头启动规则尝试启动文档摄像头服务
- **且** 设备状态栏 MUST 显示高拍仪指示项（在线状态取决于连接）

### Requirement: 全产品统一开机自启与自动拉起保活

系统 SHALL 为全部桌面产品（`MaterialClient.Standard`、`MaterialClient.SolidWaste`、`MaterialClient.Urban`、`MaterialClient.Recycle`）提供统一的「开机自启」功能，将登录自动启动与异常退出自动拉起保活合并为单一开关，默认开启，不依赖外部 PowerShell 脚本文件，并在卸载时彻底清理计划任务与历史注册表残留。

#### Scenario: 首次初始化默认开启开机自启
- **WHEN** 客户端在全新环境中初始化 `SystemSettings`
- **THEN** `SystemSettings.EnableAutoStart` 的默认值 SHALL 为 `true`
- **AND** 首次启动对账 SHALL 自动注册当前产品对应的交互式 Windows 计划任务

#### Scenario: 在设置中启用开机自启（含自动拉起保活）
- **WHEN** 用户在设置窗口中勾选「开机自启」并点击「保存」
- **THEN** 系统 SHALL 将 `EnableAutoStart = true` 保存到数据库
- **AND** 在当前登录用户交互会话下注册产品专属的 Windows 计划任务（任务名按 `HostProductIdentity` 区分，触发器包含用户登录时 `AtLogOn` 与每 2 分钟重复巡检，执行当前可执行文件并传入 `--watchdog-tick`，免 UAC 且无控制台黑框）
- **AND** 清理 `HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Run` 下当前产品对应的历史注册表值，避免双启动
- **AND** 刷新内存中的客户端配置快照缓存

#### Scenario: 在设置中禁用开机自启
- **WHEN** 用户在设置窗口中取消勾选「开机自启」并点击「保存」
- **THEN** 系统 SHALL 将 `EnableAutoStart = false` 保存到数据库
- **AND** 删除当前产品对应的 Windows 计划任务
- **AND** 清理 `HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Run` 下当前产品对应的历史注册表值
- **AND** 刷新内存中的客户端配置快照缓存

#### Scenario: 内置无窗看门狗巡检（--watchdog-tick）
- **WHEN** 计划任务以 `--watchdog-tick` 参数启动任意产品宿主 exe
- **THEN** 系统 SHALL 不启动 Avalonia UI、不显示任何控制台窗口且不依赖外部 `.ps1` 脚本
- **AND** 若检测到有效期（10 分钟）内的 `.updating.lock` 文件，立即退出且不拉起主进程
- **AND** 若检测到当前产品的单实例 `Mutex` 已存在（主进程运行中），立即退出
- **AND** 若主进程未运行且无有效更新锁，拉起当前产品可执行文件后立即退出

#### Scenario: 卸载时彻底清理计划任务与注册表残留
- **WHEN** 客户端通过 Velopack 卸载钩子（`OnBeforeUninstallFastCallback`）或 `--cleanup-autostart` 参数触发卸载清理
- **THEN** 系统 SHALL 删除当前产品对应的 Windows 计划任务并删除 `HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Run` 下当前产品对应的注册表值
- **AND** 不误删同机安装的其他产品的计划任务或注册表项，且清理失败时不阻塞卸载流程

### Requirement: 按需开机自启状态真源对账

系统 SHALL 保持数据库 `EnableAutoStart` 与 Windows 计划任务真实状态一致，通过启动时、打开设置时和保存设置时按需对账同步，不额外创建后台轮询 Worker。

#### Scenario: 启动时对账修复计划任务状态
- **WHEN** 任意产品客户端启动初始化
- **THEN** 系统 SHALL 对比数据库 `EnableAutoStart` 与当前产品 Windows 计划任务的真实状态（通过 XML 查询校验任务存在性与可执行文件路径）
- **AND** 若 `EnableAutoStart == true` 且计划任务缺失或可执行路径不匹配（例如 OTA 升级后路径变更），自动重新注册计划任务并清理历史 `HKCU\Run` 残留
- **AND** 若 `EnableAutoStart == false` 且计划任务仍存在，自动删除计划任务并清理历史 `HKCU\Run` 残留
- **AND** 若对账操作异常，记录日志且不阻塞应用启动

#### Scenario: 打开设置窗口时查询真实状态
- **WHEN** 用户打开系统设置窗口
- **THEN** 系统 SHALL 通过 Service 查询数据库配置及 Windows 计划任务真实状态并展示给用户，ViewModel 不得直接访问 Repository 或 DbContext

