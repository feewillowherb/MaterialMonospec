## Context

`ClientConfigSnapshot.lprDevices` 已含 `SiteType` / `UrbanSiteType`，ClientConfigDialog 直接展示。项目状态汇总此前尝试从 DeviceHealth `AdditionalData` 取字段，与查看配置不同源且受客户端版本制约。

## Goals / Non-Goals

**Goals:**

- status-summary 聚合时按 `clientId` 读取配置快照，把 LPR 场地/站点填入 `ProjectLprItemDto`
- 有配置时以配置列表为主展示名/站点/场地；在线状态与健康 item 按 Name 或 IP 匹配
- 无快照时保持原健康明细展示，场地/站点可空

**Non-Goals:**

- 不改 ClientConfigDialog
- 不强制移除客户端健康里已加的 site 字段（可闲置）

## Decisions

1. BFF `status-summary` 批量从 `_clientConfigSnapshotCache` 取各 IPC 快照后传入 Aggregator。  
2. 匹配：Name 忽略大小写优先；否则 Endpoint 与 `Ip` 相等。  
3. 有配置列表时用配置驱动 items；健康仅贡献 online/detail/lastError。

## Risks / Trade-offs

- [客户端未上报过配置快照] → 无场地/站点，与「查看配置」同样无数据  
- [配置与健康名称不一致] → 可能匹配失败导致显示离线；优先保证场地/站点正确

## Open Questions

（无）
