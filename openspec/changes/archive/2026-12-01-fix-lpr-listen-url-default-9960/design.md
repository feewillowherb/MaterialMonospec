## Context

诊断口统一到 `9933` 后，`SystemSettings.Urls`（海康 LPR `StartListen` 地址，设置页车牌接收地址）默认也被改成 `9933`。Standard/SolidWaste 的 `MinimalWebHostService.ResolveUrls` 在缺少 `MinimalWebHost:Urls` 时还会回落到 `SystemSettings.Urls`，两路监听会争用同一端口。

Urban / Recycle 的 MinimalWebHost 已只读 `MinimalWebHost:Urls`，不回落；问题集中在 LPR 默认值与 Desktop.Hosting 的 fallback。

## Goals / Non-Goals

**Goals:**

- LPR 监听默认 `http://localhost:9960`（`SystemSettings.Urls` + 设置页初始值）
- MinimalWebHost 默认保持 `http://localhost:9933`
- 诊断口解析不得再使用 `SystemSettings.Urls`

**Non-Goals:**

- 不迁移或改写已落库的 `SystemSettings.Urls`
- 不改海康 SDK 监听实现本身
- 不改 pipeline / 启动脚本中的 `MinimalWebHost__Urls=9933`

## Decisions

1. **恢复属性默认值，不新增配置节**  
   `SystemSettings.Urls` 与 `SettingsWindowViewModel` 字段默认改回 `http://localhost:9960`。可选在 `MaterialClientConfigurationDefaults` 增加 `DefaultLprListenUrl` 常量供两边引用；若改动面大则直接改两处字面量，与现状风格一致即可。

2. **Desktop.Hosting `ResolveUrls` 去掉 DB fallback**  
   解析链改为：`MinimalWebHost:Urls` → 默认 `http://localhost:9933`（或 `DefaultMinimalWebHostUrl`）。与 Urban/Recycle 行为对齐。

3. **已存库值优先**  
   运行时仍从 DB 读 `SystemSettings.Urls`；仅「从未写入 / 新建设置对象」走代码默认 `9960`。

## Risks / Trade-offs

- [现场库已存 `9933`] → 需人工在设置页改回 `9960`；本 change 不自动改库  
- [去掉 fallback 后未配 `MinimalWebHost:Urls` 的旧部署] → 诊断口固定落到 `9933`，与当前启动脚本/常量一致，可接受

## Migration Plan

1. 合入后新装/空库：LPR=`9960`，诊断=`9933`  
2. 已把 Urls 存成 `9933` 的站点：设置页手动改回 `9960` 并重启监听  
3. 回滚：还原默认值与 fallback 即可
