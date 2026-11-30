# Design: Velopack 运行时数据目录迁至 `%ProgramData%\<AppName>\`

## Context

`PathManager.DataRoot` 是 `MaterialClient` 全产品线（`MaterialClient.Urban`、`MaterialClient.Recycle`、`MaterialClient.SolidWaste`、`MaterialClient`）统一的数据根目录，覆盖：
- SQLite 数据库（`MaterialClient.db`）
- 抓拍照片与附件目录
- Serilog 日志目录（`Logs/`）与远程日志拉取根目录
- OTA 锁文件（`.updating.lock`）与启动健康记录（`.ota-health.json`）
- 可选的外部配置覆盖文件（`appsettings*.json`）

在 Velopack 安装布局（`<InstallRoot>\current\` + `<InstallRoot>\Update.exe`）下，原先的 `<InstallRoot>\data\` 位于 Velopack 卸载清理范围内。将其迁至 `%ProgramData%\<AppFolderName>`（Windows `Environment.SpecialFolder.CommonApplicationData`）后，数据目录完全脱离 `<InstallRoot>`，卸载与重装均不会删除数据库。

## Key Decisions

1. **目录解析规则（`PathManager.ResolveDefaultDataRoot`）**
   - 保持静态方法与无 DI 注册原则（符合 `minimal-di` trait）。
   - 方法签名扩展为可测试的可选参数：
     ```csharp
     public static string ResolveDefaultDataRoot(
         string? executableDirectory = null,
         string? programDataRoot = null,
         string? appFolderName = null)
     ```
   - 当检测到 Velopack 布局（`dirInfo.Name == "current"` 且父目录存在 `Update.exe`）：
     - 基准根目录取 `programDataRoot`（若非空）或 `Environment.GetFolderPath(Environment.SpecialFolder.CommonApplicationData)`。
     - 应用目录名按优先级解析：
       1. 显式传入的 `appFolderName`；
       2. `Assembly.GetEntryAssembly()?.GetName().Name`（仅当其以 `"MaterialClient"` 开头时使用，确保即使自定义安装目录，`MaterialClient.Urban` 仍固定落到 `%ProgramData%\MaterialClient.Urban`，`MaterialClient.Recycle` 落到 `%ProgramData%\MaterialClient.Recycle`；同时避免单元测试宿主 `testhost` 污染目录名）；
       3. `dirInfo.Parent.Name`（安装目录名，默认亦为 `MaterialClient.Urban`）；
       4. 兜底 `"MaterialClient.Urban"`。
     - 拼接 `Path.Combine(baseProgramData, resolvedAppFolder)`，调用 `Directory.CreateDirectory(dataDir)` 并返回。
   - 非 Velopack 布局保持原行为：返回 `trimmedBase + Path.DirectorySeparatorChar`。

2. **不做旧目录迁移**
   - 按用户要求（无迁移负担），不实现从 `<InstallRoot>\data\` 自动拷贝或移动到 `%ProgramData%\<AppFolderName>` 的代码，避免引入额外的启动 I/O 与异常分支。

3. **Watchdog 锁路径同步**
   - `urban-watchdog-tick.ps1` 将 `Join-Path $env:ProgramData "MaterialClient.Urban\.updating.lock"` 放在 `$lockPaths` 首位，同时保留 `$InstallRoot\data\.updating.lock` 与 `$InstallRoot\.updating.lock` 作为回退兼容。

## Risks & Trade-offs

- **C 盘空间占用**：`%ProgramData%` 位于系统盘（通常为 `C:\ProgramData`），照片与日志也会落入其中；依赖现有的 `LocalImageCleanupService` 与日志滚动保留策略控制磁盘占用。
- **权限**：Windows 默认允许普通用户在 `C:\ProgramData` 下创建新子目录并对其拥有完全读写权限（`CREATOR OWNER`），兼容 `PrivilegesRequired=lowest` 的 Velopack 安装模式。
