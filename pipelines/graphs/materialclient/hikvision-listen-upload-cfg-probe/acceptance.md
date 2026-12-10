# Acceptance — hikvision-listen-upload-cfg-probe

| Level | Criterion | Owner |
|-------|-----------|-------|
| P0 | secrets 齐全；HCNetSDK 原生库可加载；设备 Login 成功 | Agent |
| P1 | `NETCFG_V30` 与/或 `ITS_UPLOAD_CFG` Get 有明确成功/失败证据（含错误码） | Agent |
| P2 | `-Apply` 时 Set + re-Get 证明报警主机或 ITS 上传主机变为 `listenHost:listenPort` | Agent |
| P3 | 人确认该证据足以支撑「客户端可 SDK 自愈上传主机配错」的产品方向 | Human |

Cook `pass` ≠ 产品 Capability 交付。
