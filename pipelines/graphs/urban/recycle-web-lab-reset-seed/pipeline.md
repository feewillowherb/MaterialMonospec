# recycle-web-lab-reset-seed

## 目的 / Goal

清理 138 实验库中当前绑定 5020 项目的 Recycle 历史测试数据，并参照 `XNYH20251113001` 的真实单位名称、收货地址、材料与车牌样本，重新灌注约 20 条全链路演示/测试数据（公司、材料、车辆、合同及变更历史、运输单与事实锁价）。

Goal 槽：`recycle-web-lab-reset-seed` · Status: **active** · 路径：`pipelines/graphs/urban/recycle-web-lab-reset-seed/`

## 非目标

- 不修改 `repos/` 业务代码
- 不清理 `dbo.GovProjects`、ABP 用户权限表或 `__RecycleMigrationsHistory`
- 不调用市平台，所有单据 `SyncStatus = 0`（未上报）
- 不提交 secrets / runs，Agent 不宣布 P3 通过

## Invoke

```powershell
# 预览（默认 dryRun）
powershell -ExecutionPolicy Bypass -File pipelines/graphs/urban/recycle-web-lab-reset-seed/scripts/Invoke-RecycleWebLabResetSeed.ps1
# 清理并重新灌注到 138
powershell -ExecutionPolicy Bypass -File pipelines/graphs/urban/recycle-web-lab-reset-seed/scripts/Invoke-RecycleWebLabResetSeed.ps1 -Apply
```

## 判定级别

- **P0**：SSH 可达且 138 绑定 5020 指纹一致
- **P1**：SQL 计划生成并通过 dry-run 预览
- **P2**：`-Apply` 后库内各表行数与计划一致
- **P3**：用户在 138 页面验收数据可接受（仅用户判定）
