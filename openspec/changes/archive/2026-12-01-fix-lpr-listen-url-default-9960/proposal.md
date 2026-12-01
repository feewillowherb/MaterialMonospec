## Why

`update-client-diagnostic-port-9933` 在统一诊断口到 `9933` 时，顺带把海康车牌接收地址 `SystemSettings.Urls` 的默认值也改成了 `9933`，并让 Standard/SolidWaste 的 `MinimalWebHost` 在缺配置时回落到该字段。诊断 HTTP 与海康 `StartListen` 不能共用同一端口；LPR 监听默认必须回到 `9960`。

## What Changes

- 将 `SystemSettings.Urls`（设置页「车牌接收地址」）代码默认值恢复为 `http://localhost:9960`
- 保持 `MinimalWebHost:Urls` 默认 `http://localhost:9933`
- 移除 Desktop.Hosting `MinimalWebHostService` 对 `SystemSettings.Urls` 的 fallback，诊断口只读 `MinimalWebHost:Urls`（缺省则用 `9933`）
- **非 BREAKING**（已落库的站点设置仍以数据库值为准；仅影响新建/空配置默认值与诊断口解析链）

## Capabilities

### New Capabilities

- （无）

### Modified Capabilities

- `client-configuration-defaults`: 明确 LPR 监听 URL 与 MinimalWebHost 诊断 URL 默认端口分离，并禁止诊断口回落到 `SystemSettings.Urls`

## Impact

- 仓库：`repos/MaterialClient`（`SystemSettings`、设置页 ViewModel、`MaterialClient.Desktop.Hosting` MinimalWebHost）
- 运行时：新库/未保存过 Urls 时海康监听默认 `9960`；诊断 API 仍为 `9933`
- 已写入 SQLite 的 `SystemSettings.Urls` 不受默认值变更覆盖，需现场自行改回 `9960`（若曾被存成 `9933`）
