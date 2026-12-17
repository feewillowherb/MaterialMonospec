# publish-recycle-ota-191（ops）

## 目的 / Goal

将 `MaterialClient.Recycle`（产品码 `5020`）的 Velopack 发布制品（含 Full / Delta `.nupkg`、`MaterialClient.Recycle-win-Setup.exe`、Inno Setup `MaterialClient.Recycle-Installer.exe`、`releases.win.json`、`RELEASES`、`assets.win.json`）打包并上传至正式口 **191**（`http://191.12.234.212:5233`）网关挂载的 `/opt/urbanmanagement/updates/recycle/`（对外路径 `/updates/recycle/`），随后校验 `releases.win.json` 与 `RELEASES` 返回 `200`（`no-cache`）且包含目标版本。

Goal 槽：`ops-publish-recycle-ota-191` · Status: **active** · 路径：`pipelines/graphs/ops/publish-recycle-ota-191/`

## 非目标

- 不修改 `repos/` 业务代码
- 不重建或重启 191 上的 Docker 容器（`/opt/urbanmanagement/updates` 以只读 bind 挂载到 `um-gateway:/app/Updates`，写入文件即时生效）
- 不提交 `secrets.local.yaml`、`runs/` 或 `.nupkg` / `.exe` 制品
- 不替代 OpenSpec；Agent 不判定 P3，cook 的 pass 不代表产品验收通过

## 模式

| 模式 | 动作 | 副作用 |
|------|------|--------|
| `pack`（默认） | 调用 `repos/MaterialClient/scripts/pack-recycle-ota.ps1` 打 Velopack Full/Delta + Inno Setup 包到 `.build-verify/recycle-releases-191` | 仅写本机输出目录与 `runs/<ts>/` |
| `upload -Apply` | 经共享 SSH/SCP 上传制品到 191 `/tmp/um-ota-upload/<runId>`，再原子安装到 `/opt/urbanmanagement/updates/recycle/`（`644`），并做外部 HTTP 校验 | 写入 191 更新目录；须人闸 `upload-approval` |
| `verify` | 直连探测 `http://191.12.234.212:5233/updates/recycle/releases.win.json` 与 `RELEASES` | 无 |

## Invoke

```powershell
$s = 'pipelines/graphs/ops/publish-recycle-ota-191/scripts/Invoke-PublishRecycleOta191.ps1'

powershell -ExecutionPolicy Bypass -File $s -Mode pack -Version 2.0.0
powershell -ExecutionPolicy Bypass -File $s -Mode upload -Version 2.0.0 -Apply
powershell -ExecutionPolicy Bypass -File $s -Mode verify -Version 2.0.0
```

脚本标 `experimental`。SSH / SCP 仅复用 `pipelines/_shared/ops/ssh/`，未配置本图 `secrets.local.yaml` 时自动回退复用 `../deploy-urban-acceptance/secrets.local.yaml` 的 SSH 目标与密钥口令。

## 判定级别

| 级 | 内容 | 谁判 |
|----|------|------|
| P0 | 本机打包完成或 SSH 可达 | Agent |
| P1 | 制品已上传安装到 191 `/opt/urbanmanagement/updates/recycle/` | Agent |
| P2 | 外部 `GET http://191.12.234.212:5233/updates/recycle/releases.win.json` 与 `RELEASES` 返回 200（`no-cache`）且包含目标版本 | Agent |
| P3 | 是否采纳本 run | 用户 |
