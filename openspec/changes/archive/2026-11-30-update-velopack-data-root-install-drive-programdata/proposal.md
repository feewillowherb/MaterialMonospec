# Change: 将 Velopack 运行时数据根目录改为安装盘同磁盘 `<InstallDrive>\ProgramData\<AppFolderName>`

## Why

在归档变更 `update-velopack-data-root-programdata` 中，Velopack 数据根目录使用 `Environment.SpecialFolder.CommonApplicationData`（即 `%ProgramData%`），在 Windows 上固定落盘到系统盘 `C:\ProgramData\MaterialClient.Urban`。然而工控机 C 盘容量通常较小，且称重抓拍照片与滚动日志占用空间大，默认安装程序已将程序安装到 `D:\MaterialClient.Urban`。

将数据根目录调整为**与安装目录同磁盘的 `<InstallDrive>\ProgramData\<AppFolderName>`**（例如装在 `D:\MaterialClient.Urban` 时数据落在 `D:\ProgramData\MaterialClient.Urban`，装在 C 盘时落在 `C:\ProgramData\MaterialClient.Urban`），可同时实现：
1. 脱离 Velopack 安装目录 `<InstallRoot>`，完整卸载不删数据库与照片；
2. 数据与安装盘同盘，避免占满工控机 C 盘。

## What Changes

- 修改 `repos/MaterialClient/src/MaterialClient.Common/Utils/PathManager.cs`：
  - 在 Velopack 布局下，若未显式传入 `programDataRoot`，从 `Path.GetPathRoot(installRoot)` 推导 `<InstallDrive>\ProgramData`（如 `D:\ProgramData`），再拼接 `<AppFolderName>`（如 `D:\ProgramData\MaterialClient.Urban`）；仅当 `Path.GetPathRoot` 为空时才回退 `CommonApplicationData`。
- 修改 `repos/MaterialClient/scripts/urban-watchdog-tick.ps1`：
  - 优先检测 `<InstallDrive>\ProgramData\MaterialClient.Urban\.updating.lock`（保留 `%ProgramData%` 与 `<InstallRoot>` 回退）。
- 更新 `repos/MaterialClient/scripts/urban-installer.iss` 注释，说明运行时数据位于 `<InstallDrive>\ProgramData\MaterialClient.Urban`。
- 更新 `repos/MaterialClient/tests/MaterialClient.Common.Tests/Configuration/MaterialClientConfigurationDefaultsTests.cs`，覆盖基于安装盘根路径自动推导 `<InstallDrive>\ProgramData\<AppFolderName>` 的行为。

## Capabilities

### Modified Capabilities
- `client-configuration-defaults`: 将 Velopack 运行时数据根目录从 `%ProgramData%\<AppFolderName>` 调整为 `<InstallDrive>\ProgramData\<AppFolderName>`。
- `urban-velopack-ota`: 更新 `urban-watchdog-tick.ps1` 的 OTA 更新锁文件检测路径，优先识别 `<InstallDrive>\ProgramData\MaterialClient.Urban\.updating.lock`。

## Impact

- **受影响子仓库**：仅 `repos/MaterialClient`。
- **分支模式**：Mode A（自 `main` 切出 `update-velopack-data-root-install-drive-programdata`，验证后 squash 合入 `main`）。
- **无历史数据迁移负担**：不迁移旧目录，重新清理并打包发布干净的 `2.0.0` 基线版本。
