# Design: `<InstallDrive>\ProgramData\<AppFolderName>` 解析规则

## Context

`MaterialClient.Urban-Installer.exe` 默认将客户端安装至 `D:\MaterialClient.Urban`（无 D 盘时回退 `%LocalAppData%\MaterialClient.Urban`）。为了让数据目录既在 Velopack `<InstallRoot>` 外部（卸载不删库），又与安装目录保持同盘（不占满 C 盘），`PathManager` 需基于 `<InstallRoot>` 所在盘符推导 `ProgramData`。

## Key Decisions

1. **安装盘 `ProgramData` 推导（`PathManager.ResolveProgramDataRoot`）**
   - 保持 `PathManager.ResolveDefaultDataRoot(string? executableDirectory = null, string? programDataRoot = null, string? appFolderName = null)` 签名兼容。
   - 当 `programDataRoot` 未显式传入时：
     - 调用 `Path.GetPathRoot(installRoot.FullName)` 获取盘符根路径（如 `D:\`、`C:\`、`E:\`）。
     - 若根路径非空，返回 `Path.Combine(driveRoot, "ProgramData")`（即 `D:\ProgramData`、`C:\ProgramData`、`E:\ProgramData`）。
     - 若根路径为空（极端非标准路径），兜底回退 `Environment.GetFolderPath(Environment.SpecialFolder.CommonApplicationData)`。
   - 最终数据根目录为 `Path.Combine(baseProgramData, resolvedAppFolder)`，例如：
     - `D:\MaterialClient.Urban\current\` → `D:\ProgramData\MaterialClient.Urban`
     - `C:\Users\xxx\AppData\Local\MaterialClient.Urban\current\` → `C:\ProgramData\MaterialClient.Urban`

2. **Watchdog 锁路径对齐**
   - `urban-watchdog-tick.ps1` 根据 `$InstallRoot` 计算 `$installDrive = [System.IO.Path]::GetPathRoot($InstallRoot)`，优先检查 `Join-Path $installDrive "ProgramData\MaterialClient.Urban\.updating.lock"`，并保留 `$env:ProgramData` 与 `$InstallRoot` 路径作为兼容回退。
