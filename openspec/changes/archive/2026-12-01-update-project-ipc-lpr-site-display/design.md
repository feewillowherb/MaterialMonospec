## Context

LPR 配置已有 `LprSiteType`（站点：地磅/卡口/成品）与 `UrbanSiteType`（场地：工地/消纳），客户端配置快照对话框已展示，但周期健康巡检的 `AdditionalData.items` 与项目状态汇总未携带，故工控机明细无法显示。

## Goals / Non-Goals

**Goals:**

- LPR 健康 item 上报 `siteType`、`urbanSiteType`（枚举 `ToString()`）
- 项目状态汇总透传到 Admin；明细与 tooltip 用既有 `formatLprSiteType` / `formatUrbanSiteType` 显示
- 旧客户端无字段时降级为仅名称+状态

**Non-Goals:**

- 不改 Camera / GateIo item 语义（字段可为空）
- 不恢复已移除的设备详情弹窗

## Decisions

1. **字段挂在健康 item 上**，而非 Admin 再拉配置快照拼接（列表页无每台 IPC 配置）。
2. **文案格式**：`{场地}/{站点} {名称}:{状态…}`；缺字段则省略对应段。
3. **record 可选尾部参数**，Camera/GateIo 调用点无需改签名行为。

## Risks / Trade-offs

- [旧客户端未上报] → Admin 降级不显示场地/站点，不报错  
- [配置改后需下一轮巡检] → 与现有健康上报刷新周期一致

## Migration Plan

发布 MaterialClient.Urban 与 UrbanManagement Admin；无库表迁移。

## Open Questions

（无）
