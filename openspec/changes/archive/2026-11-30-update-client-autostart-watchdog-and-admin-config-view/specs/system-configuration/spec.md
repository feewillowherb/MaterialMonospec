## ADDED Requirements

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
