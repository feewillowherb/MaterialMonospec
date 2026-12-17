# Change: Update Recycle mobile unload submit navigation to return to pending list

## Why

在 Recycle 手机端进行现场卸货登记时，现场通常有大量待卸货车辆需要连续处理。当前 `MobileUnload.vue` 提交成功后直接跳转到「车运清单」（`/m/transports`），导致操作员每完成一单都需要退出车运清单、重新进入「卸货确认」待卸货列表，频繁打断作业节奏。

## What Changes

- 修改 `UrbanManagement.Recycle` 手机端卸货登记页（`MobileUnload.vue`）提交成功后的跳转目标：由 `/m/transports` 改为返回「待卸货列表」（`/m/pending`），方便现场操作员快速选择并处理下一辆待卸货车辆。
- 更新 `recycle-mobile-h5` 规范中的手机端卸货登记场景，明确提交成功后返回 `/m/pending`。

## Capabilities

### Modified Capabilities

- `recycle-mobile-h5`：更新手机端卸货登记工作流提交成功后的路由跳转行为。

## Impact

- 涉及子仓库：`repos/UrbanManagement`（`src/UrbanManagement.Recycle/client/src/views/mobile/MobileUnload.vue`）。
- 不涉及后端接口、数据库 Schema 或桌面端变更。
