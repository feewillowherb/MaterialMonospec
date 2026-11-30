# deploy-fdsoft-lab-138（ops）

## 目的 / Goal

把 `FdSoft.SSO`、`FdSoft.BasePlatform`、`FdSoft.BasePlatform.PublicApi` 以及轻量 `rabbitmq` 部署到实验口 138 的独立 Docker Compose 栈（`fdsoft-lab`），复用 138 现有 `urbanmanagement` 的 `mssql`（`FD_Base` / `Fd_Logs`）与 `redis`，使 138 实验环境彻底脱离 135 机器。

- SSO：`http://192.168.3.138:8500`
- BasePlatform：`http://192.168.3.138:8501`
- PublicApi：`http://192.168.3.138:8551`

Goal 槽：`ops-deploy-fdsoft-lab-138` · Status: **active** · 路径：`pipelines/graphs/ops/deploy-fdsoft-lab-138/`

## 非目标

- 不修改 `repos/` 业务代码
- 不替换 138 上 `urbanmanagement` 的 `compose.yaml`
- 不提交 `secrets.local.yaml` / `runs/`，不把口令写入证据
- 不替代 OpenSpec；Agent 不判定 P3

## 模式

| 模式 | 动作 | 副作用 |
|---|---|---|
| `publish`（默认） | 本机 `dotnet publish` 三个 .NET 6.0 服务 + 打包 bundle（含 Dockerfile / compose.yaml） | 只写本次 `runs/<ts>/prepare/` |
| `deploy -Apply` | 上传 bundle 到 138，构建 3 个服务镜像，按需从 138 `urbanmanagement` 生成脱敏运行配置 `config/*.appsettings.Production.json`，再 `docker compose up -d` | 修改 138 上的 `fdsoft-lab` 镜像、容器与配置。须人闸 `deploy-approval` |
| `verify` | 只读探测 8500 / 8501 / 8551 | 无 |

## Sockets

| | |
|---|---|
| Start | `fdsoft-lab-138-sources-ready` |
| End | `fdsoft-lab-138-services-running` |
| Cook | `new-object` |

## Invoke

```powershell
$s = 'pipelines/graphs/ops/deploy-fdsoft-lab-138/scripts/Invoke-DeployFdSoftLab138.ps1'
powershell -ExecutionPolicy Bypass -File $s -Mode publish
powershell -ExecutionPolicy Bypass -File $s -Mode deploy -Apply
powershell -ExecutionPolicy Bypass -File $s -Mode verify
```

脚本标 experimental。SSH / SCP 只用 `pipelines/_shared/ops/ssh/`。

## 人闸 / Gate

- 缺 `secrets.local.yaml`
- `deploy` 未带 `-Apply`
- 138 缺少 `urbanmanagement_default` 网络或 `FD_Base` 库
- 最终验收：用户 `pass` / `fail`

## 判定级别

| 级 | 内容 | 谁判 |
|---|---|---|
| P0 | 本机 bundle 构建成功，或 SSH 可达 | Agent |
| P1 | 138 上 3 个镜像构建完成且 `docker compose up -d` 成功 | Agent |
| P2 | 8500 (SSO)、8501 (BasePlatform)、8551 (PublicApi) 均返回预期 HTTP 状态 | Agent |
| P3 | 业务验收采纳 | 用户 |
