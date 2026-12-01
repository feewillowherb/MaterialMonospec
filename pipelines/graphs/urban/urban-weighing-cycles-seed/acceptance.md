# Acceptance — urban-weighing-cycles-seed

Status: **pending**

Agent 不得将本文件改为通过。用户回复 `pass` / `fail` 后，只改**本次 run** 下的副本。

| 等级 | 条件 |
|------|------|
| P0 | Urban 客户端诊断口可达；指定工作库可查询 |
| P1 | 指定次数的车牌、上磅、离磅请求均成功 |
| P2 | 每个周期各有一条正确的 `WeighingRecords`（mode `201`）、`UrbanWeighingExtensions`，以及真实 LPR 附件（`AttachType=5`，文件字节 > 0） |
| P3 | 用户确认测试数据可接受 |

| 项 | 值 |
|----|-----|
| run | |
| 对象 | MaterialClient.Urban 本地工作库称重种子 |
| 原因 | |
