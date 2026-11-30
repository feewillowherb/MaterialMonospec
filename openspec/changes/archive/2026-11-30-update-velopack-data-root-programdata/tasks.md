# Tasks: update-velopack-data-root-programdata

## 1. PathManager & Installer Scripts (`repos/MaterialClient`)

- [x] 1.1 在 `repos/MaterialClient` 自 `main` 切出同名分支 `update-velopack-data-root-programdata`
- [x] 1.2 更新 `src/MaterialClient.Common/Utils/PathManager.cs`，在 Velopack 布局下将默认 `DataRoot` 解析为 `%ProgramData%\<AppFolderName>`（对 `MaterialClient.Urban` 即 `%ProgramData%\MaterialClient.Urban`），不做旧目录迁移
- [x] 1.3 更新 `scripts/urban-watchdog-tick.ps1`，优先检测 `%ProgramData%\MaterialClient.Urban\.updating.lock`
- [x] 1.4 更新 `scripts/urban-installer.iss` 注释，说明运行时数据位于 `%ProgramData%\MaterialClient.Urban`

## 2. Verification & Tests (`repos/MaterialClient`)

- [x] 2.1 更新 `tests/MaterialClient.Common.Tests/Configuration/MaterialClientConfigurationDefaultsTests.cs`，验证 Velopack 布局解析至 `<ProgramData>\<AppFolderName>` 且非 Velopack 布局保持 `AppContext.BaseDirectory`
- [x] 2.2 运行 `dotnet test tests/MaterialClient.Common.Tests/MaterialClient.Common.Tests.csproj --filter "FullyQualifiedName~MaterialClientConfigurationDefaultsTests"` 确认全部通过

## 3. Merge & Archive

- [x] 3.1 将 `repos/MaterialClient` 的 `update-velopack-data-root-programdata` 分支 squash 合入 `main` 并清理临时分支
- [x] 3.2 运行 `openspec validate update-velopack-data-root-programdata --strict` 并归档变更（同步 specs）
