# Change: 将 Velopack 运行时数据根目录迁至 `%ProgramData%\<AppName>\`

## Why

当前 `PathManager.ResolveDefaultDataRoot` 在 Velopack 安装布局（`<InstallRoot>\current` 且父目录存在 `Update.exe`）下将数据根目录解析为 `<InstallRoot>\data\`（如 `D:\MaterialClient.Urban\data\`）。由于 `<InstallRoot>\data\` 仍位于 Velopack 管理的安装根目录内，虽然 OTA 增量更新时会被保留，但**执行完整卸载（`Update.exe --uninstall`）时 Velopack 会清空整个 `<InstallRoot>` 目录，导致 `MaterialClient.db`、照片、日志与授权文件被一并删除**。

用户已确认采用 **方案 B（`%ProgramData%\MaterialClient.Urban\`）**，且**无历史数据迁移负担**，因此直接将 Velopack 运行时数据目录外置到 `%ProgramData%\<AppName>\`（对 `MaterialClient.Urban` 即 `%ProgramData%\MaterialClient.Urban\`），确保完整卸载后数据库和运行数据永久保留。

## What Changes

- 修改 `repos/MaterialClient/src/MaterialClient.Common/Utils/PathManager.cs`：
  - 在 Velopack 布局下，`PathManager.ResolveDefaultDataRoot` 不再返回 `<InstallRoot>\data`，改为返回 `%ProgramData%\<AppFolderName>`（通过 `Environment.SpecialFolder.CommonApplicationData` 解析；`MaterialClient.Urban` 解析为 `%ProgramData%\MaterialClient.Urban`）。
  - 非 Velopack 布局（本地开发、便携运行）保持返回 `AppContext.BaseDirectory` 不变。
  - 不做旧 `<InstallRoot>\data\` 的自动迁移逻辑。
- 修改 `repos/MaterialClient/scripts/urban-watchdog-tick.ps1`：
  - 优先检查 `%ProgramData%\MaterialClient.Urban\.updating.lock` 作为 OTA 更新锁文件（保留旧路径作为兼容回退）。
- 更新 `repos/MaterialClient/scripts/urban-installer.iss` 注释，准确反映运行时数据位于 `%ProgramData%\MaterialClient.Urban\`。
- 更新 `repos/MaterialClient/tests/MaterialClient.Common.Tests/Configuration/MaterialClientConfigurationDefaultsTests.cs` 单元测试，覆盖 Velopack `%ProgramData%\<AppFolderName>` 解析及非 Velopack 回退行为。

## Capabilities

### Modified Capabilities
- `client-configuration-defaults`: 更新 `PathManager` 在 Velopack 布局下的默认运行时数据根目录规范，由 `<InstallRoot>\data` 改为 `%ProgramData%\<AppFolderName>`（如 `%ProgramData%\MaterialClient.Urban`）。
- `urban-velopack-ota`: 更新 `urban-watchdog-tick.ps1` 的 OTA 更新锁文件检测路径，优先识别 `%ProgramData%\MaterialClient.Urban\.updating.lock`。

## Impact

- **受影响子仓库**：仅 `repos/MaterialClient`（`MaterialClient.Common`、`scripts/`、`MaterialClient.Common.Tests`）。
- **分支模式**：Mode A（单仓小变更，自 `main` 切出 `update-velopack-data-root-programdata`，验证后 squash 合入 `main`）。
- **破坏性/迁移说明**：已安装的旧版 `<InstallRoot>\data\` 数据不会自动迁移（已与用户确认无迁移负担）。
