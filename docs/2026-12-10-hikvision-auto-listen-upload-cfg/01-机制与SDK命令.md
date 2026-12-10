# 01 — 机制与 SDK 命令

## 1. 两条路径不要混

| 路径 | 作用 | 是否依赖报警主机 |
|------|------|------------------|
| 称重稳定 `ContinuousShoot` + `StartListen` 回调 | 要车牌 / ITS 图进称重链路 | **是**（设备主动连本机 Listen 口） |
| Admin 远程纯 JPEG（`ClientLprCaptureService`） | 只出预览图 | **否** |

因此「Urban 远程抓拍成功、称重无牌」可以同时成立：远程路径不走 plate/ITS 推送。

## 2. Listen 回传约定（官方）

客户端：

```text
NET_DVR_StartListen_V30(localIp, localPort, MSGCallBack, …)
```

设备侧必须把「远程管理主机 / 远程报警主机」配成**同一 IP + 端口**。  
端口来源：MaterialClient 为 `SystemSettings.Urls`（默认形态 `http://…:9960`），解析后交给 `StartListen`。

实现参考：`repos/MaterialClient/src/MaterialClient.Common/Services/Hikvision/HikvisionLprService.cs`。

回调命令常见：

| `lCommand` | 含义 |
|------------|------|
| `COMM_UPLOAD_PLATE_RESULT` (`0x2800`) | 老车牌结果 |
| `COMM_ITS_PLATE_RESULT` (`0x3050`) | ITS 车牌 / 图片组 |

`ContinuousShoot` 只触发抓拍；**不携带**回调目的地。目的地只看设备已保存的主机配置。

## 3. 可用的配置命令

### 3.1 网络参数 — 报警主机（优先）

| 项 | 值 |
|----|-----|
| Get | `NET_DVR_GET_NETCFG_V30` = `1000` |
| Set | `NET_DVR_SET_NETCFG_V30` = `1001` |
| 结构 | `NET_DVR_NETCFG_V30` |
| 通道 | 无效 → `0xFFFFFFFF` |
| 关键字段 | `struAlarmHostIpAddr`、`wAlarmHostIpPort` |

与网页「远程报警主机」对应。Listen 自愈应**优先**对齐这两字段。

**注意：** Set 时必须先 Get 整包再改字段写回，避免用错误布局的空结构覆盖网卡 / 网关等参数。

### 3.2 ITS 数据上传主机（补充）

| 项 | 值 |
|----|-----|
| Get | `NET_ITS_GET_UPLOAD_CFG` = `5065` |
| Set | `NET_ITS_SET_UPLOAD_CFG` = `5066` |
| 结构 | `NET_ITS_UPLOAD_CFG`（含 `struRemoteDataHost1/2`） |
| 通道 | 相机 / ITS 通道号（探针默认 `1`） |
| 关键字段 | `struHostAddr`、`wHostPort`、`dwDataType`、`bySuspendUpload` |

官方车牌对接文档写明：监听方式下可用网页「远程主机」，或上述 Get/Set。  
部分机型同时存在报警主机与 ITS 上传主机；产品策略建议：

1. 始终对齐 `NETCFG_V30` 报警主机；
2. 若 `ITS_UPLOAD` Get 成功且与 Listen 不一致，再写 host1（或可配置槽位）。

### 3.3 本仓未采用的路径

| API | 说明 |
|-----|------|
| `SetupAlarmChan` + `SetDVRMessageCallBack_V31` | 布防模式；现场已证 Listen-only 可收，非本方案必需 |
| 仅改 `NET_DVR_SNAPCFG` | 只影响 ContinuousShoot 次数/画质，**不能**改上传主机 |

## 4. 与「配置配错」的对应关系

| 抓包 / 日志 | 含义 | 自动配报警主机是否有用 |
|-------------|------|------------------------|
| 无 `相机 → PC:ListenPort` SYN | 设备未指向本机或未推 | **有用**（先对齐主机） |
| 有 SYN、无 SYN-ACK | 本机入站被拦 | **无用**（见防火墙文档） |
| 有短连、应用无回调 | SDK/会话/回调问题 | **无用**（会话生命周期文档） |
| `ContinuousShoot accepted but no plate/ITS callback within 5s` | 指令成功、窗口内无回调 | 先按上表二分 |

知识状态：上表归纳为 `CONFIRMED`（与 2026-09 现场文档一致）；固件差异下命令是否始终可用为 `PENDING_VALIDATION`。
