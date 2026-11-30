# Tasks: update-velopack-data-root-install-drive-programdata

## 1. PathManager & Installer Scripts (`repos/MaterialClient`)

- [x] 1.1 在 `repos/MaterialClient` 自 `main` 切出同名分支 `update-velopack-data-root-install-drive-programdata`
- [x] 1.2 更新 `src/MaterialClient.Common/Utils/PathManager.cs`，按安装目录所在盘符推导 `<InstallDrive>\ProgramData\<AppFolderName>`
- [x] 1.3 更新 `scripts/urban-watchdog-tick.ps1`，优先检测 `<InstallDrive>\ProgramData\MaterialClient.Urban\.updating.lock`
- [x] 1.4 更新 `scripts/urban-installer.iss` 注释，说明运行时数据位于 `<InstallDrive>\ProgramData\MaterialClient.Urban`

## 2. Verification & Tests (`repos/MaterialClient`)

- [x] 2.1 更新 `tests/MaterialClient.Common.Tests/Configuration/MaterialClientConfigurationDefaultsTests.cs`，覆盖安装盘 `ProgramData` 推导逻辑
- [x] 2.2 运行 `dotnet test tests/MaterialClient.Common.Tests/MaterialClient.Common.Tests.csproj --filter "FullyQualifiedName~MaterialClientConfigurationDefaultsTests"` 确认全部通过

## 3. Merge, Archive & Republish

- [x] 3.1 将 `repos/MaterialClient` 的 `update-velopack-data-root-install-drive-programdata` 分支 squash 合入 `main` 并清理临时分支
- [x] 3.2 运行 `openspec validate update-velopack-data-root-install-drive-programdata --strict` 并归档变更（同步 specs）
- [x] 3.3 清理本机与 138 旧包并重新打包发布全新 `2.0.0` 基线版本
