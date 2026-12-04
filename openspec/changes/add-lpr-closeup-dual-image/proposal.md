## Why

Urban / Recycle 海康 LPR 目前只提取并上传场景全景图，丢失设备回调中的车牌特写（旧 GovClient 中对应 `ITS_Pictype_PicNum2`）。运维与萧山上报需要 `[大图, 小图]`，Admin 照片核对也需要特写可读性。方案 B：新增独立 `AttachType.LprCloseUp`，与现有全景 `Lpr` 分离，避免同类型多附件语义模糊。

## What Changes

- 海康 ITS 回调同时提取场景全景（`byType == 1`）与车牌特写（非场景有效图，对齐旧 `PicNum2`）；臻识无独立特写时可缺省，不阻断主流程
- `LicensePlateRecognizedEventData` 增加特写路径字段；全景仍用现有 `LprImagePath`（兼容）
- 新增 `AttachType.LprCloseUp`（建议数值 `7`），称重全景继续 `Lpr`，特写落为 `LprCloseUp`
- 通行记录：全景 → `LargeImageAttachmentId`，特写 → `SmallImageAttachmentId`（去掉硬编码 `null`）
- Urban / Recycle 上传与 UrbanManagement 附件 API 接受并同步 `LprCloseUp`
- Admin 照片展示区分「车牌全景」「车牌特写」
- 萧山 / Gov `snapImages` 组装顺序保持 `[大图(Lpr), 小图(LprCloseUp)]`；缺小图不凑数

## Capabilities

### New Capabilities

- `lpr-closeup-dual-image`: 海康双图提取、事件双路径、Urban/Recycle 称重与通行对全景/`LprCloseUp` 的绑定与缺省降级

### Modified Capabilities

- `attachment-file-storage`: UrbanManagement 附件枚举与上传白名单纳入 `LprCloseUp`
- `urban-client-attachment-sync`: 称重同步上传集合包含 `LprCloseUp`
- `materialclient-urban-desktop`: Urban 称重创建时同时关联 `Lpr` 与可选 `LprCloseUp`
- `urban-passage-record`: 通行创建写入小图附件 Id，查询/上传带出特写

## Impact

- **MaterialClient.Common**：`AttachType`、`HikvisionLprService`、事件、附件落盘路径与称重绑定
- **MaterialClient.Common.Urban / MaterialClient.Urban**：通行 Handler、查询、上传白名单；Admin 侧文案若在 UM
- **MaterialClient.Recycle**：共用 Common 提取；同步白名单纳入 `LprCloseUp`
- **UrbanManagement**：`AttachType` 对齐、`FileService` / Tus / multipart 白名单、照片弹窗标签、`snapImages` 排序
- **兼容**：旧客户端仅传 `Lpr` 仍合法；无特写时单图上传不失败
- **非目标**：不恢复 GovClient 现行「只留场景图」行为；不改臻识设备固件能力
