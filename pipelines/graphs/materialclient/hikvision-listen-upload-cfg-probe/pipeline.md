# hikvision-listen-upload-cfg-probe

## 目的 / Goal

`hikvision-listen-upload-cfg-probe`

Status: **active** · Runtime: **experimental .NET 10**

验证海康 HCNetSDK 是否能对目标机读写「监听上传 / 报警主机」配置（`NET_DVR_NETCFG_V30` 的 `struAlarmHostIpAddr`/`wAlarmHostIpPort`，以及 `NET_ITS_UPLOAD_CFG` 远程数据主机），从而评估客户端能否用 SDK 自愈 `no plate/ITS callback` 中「设备上传主机指错」一类问题。

## 边界与安全

- **默认只读 Get**；写配置必须显式 `-Apply`，并二次确认。
- 不 `ProjectReference` 产品工程；原生 DLL 仅通过 PATH 指向 `repos/MaterialClient/.../HCNetSDK`。
- 不改产品代码、不写业务库、不启动 Urban 客户端。
- 密钥只在 `secrets.local.yaml`；报告与 summary **不得**写入密码。
- `-Apply` 会改设备网络/上传配置；仅在实验机上使用。

## 流程

1. 读 secrets；解析 `listenHost`（空则自动选与 `deviceHost` 同 /24 的本机 IPv4）。
2. `NET_DVR_Init` → `Login_V40`。
3. `GetDVRConfig(NET_DVR_GET_NETCFG_V30)` 与 `GetDVRConfig(NET_ITS_GET_UPLOAD_CFG)`，落 `before.json`。
4. 若 `-Apply`：在 Get 缓冲上改报警主机（及 ITS host 槽）为 `listenHost:listenPort`，`SetDVRConfig`，再 Get 落 `after.json`。
5. Logout / Cleanup；写 `summary.json` / `report.md`。

## 判别

| 结果 | 含义 |
|------|------|
| `pass` | Login 成功；至少一条 Get 成功；若 Apply 则 Set 成功且 re-Get 与目标一致 |
| `fail` | Login 成功但两条 Get 均失败，或 Apply 后 Set/校验失败 |
| `blocked` | 缺密钥、SDK DLL 不可用、设备不可达、login 失败 |

P3 仅由用户判定。Agent 不得把 cook pass 宣布为产品自愈能力交付。

## Invoke

```powershell
# 只读
powershell -ExecutionPolicy Bypass -File pipelines/graphs/materialclient/hikvision-listen-upload-cfg-probe/scripts/Invoke-HikvisionListenUploadCfgProbe.ps1

# 写入设备（人闸）
powershell -ExecutionPolicy Bypass -File pipelines/graphs/materialclient/hikvision-listen-upload-cfg-probe/scripts/Invoke-HikvisionListenUploadCfgProbe.ps1 -Apply
```

## Evidence

`runs/<yyyy-MM-ddTHHmmss>/`：`summary.json`、`report.md`、`before.json`、可选 `after.json`。
