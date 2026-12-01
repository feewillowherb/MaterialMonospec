# urban-weighing-cycles-seed

## 目的 / Goal

向本机运行中的 `MaterialClient.Urban` 客户端灌注多周期称重测试数据（默认 **100** 条）。经诊断口注入车牌、稳重与离磅，由客户端正常写库；cook 只读核对 `WeighingRecords` 与 `UrbanWeighingExtensions`。

Goal 槽：`urban-weighing-cycles-seed` · Status: **active** · Family: **ingest**

姊妹图（FEV / SQLITE_BUSY 观察，非本图）：`materialclient/fev-urban-weighing-cycles`（goal `urban-weighing-cycles-sqlite-busy`）。

## 非目标

- 不检测、不以 `SQLITE_BUSY` / Recovery 阻塞作为 P2 失败条件（可在 summary 里附带计数）
- 不写回 Web / UrbanManagement 库
- 不改 `repos/` 业务代码
- 不宣布 P3

## 配置指针

- `./config.yaml`
- `./contract.yaml`
- `./fixtures/scenario.json`
- `./secrets.example.yaml`（本图通常不需要密钥；客户端须已授权并开诊断口）

## Sockets

| | |
|--|--|
| Start | `urban-diagnostic-idle` |
| End | `urban-weighing-seeded` |
| Cook | new-object |

## 前置

1. 启动连接**独立测试库**的 `MaterialClient.Urban`，`MinimalWebHost__EnableOnStartup=true`（默认 `http://localhost:9933`；LPR 监听口勿占用同一端口）。
2. 地磅为 `ScaleType.TestMode (2)`；授权由用户完成。
3. 称重服务就绪后，把客户端**实际打开**的库路径与日志目录传给 Invoke。

## 运行

```powershell
powershell -ExecutionPolicy Bypass -File pipelines/graphs/urban/urban-weighing-cycles-seed/scripts/Invoke-UrbanWeighingCyclesSeed.ps1 `
  -Database <工作库绝对路径> `
  -LogRoot <日志目录绝对路径> `
  -Cycles 100 `
  -Fast
```

或：`/run-ingest-pipeline urban/urban-weighing-cycles-seed`

行为：每周期 `test-plate` 注入 **mock 车牌**（无图）→ 稳重 → 等落库 → **等真机主动抓拍**落 `AttachType=5` LPR 文件 → 离磅 `0.3t` → 见离磅日志后进下一周期。前置须 `EnableTriggerLprCapture=true` 且 LPR 设备在线。`-Fast` 将 `departureSettleMs` 置 0。

`pass`：周期数达标；每车牌一条 Urban 模式（`201`）称重行、一条扩展行、至少一张真实 LPR 附件。`fail`：缺单、缺图、模式/重量不符。`blocked`：诊断口、TestMode 或主动抓拍未就绪。

证据包在 `runs/<yyyy-MM-ddTHHmmss>/`：`summary.json`、`http.json`、`log-excerpt.txt`、`manifest.yaml`、`report.md`。P3 仅用户。
