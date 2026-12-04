## Context

海康 ITS `COMM_ITS_PLATE_RESULT` 的 `struPicInfo[]` 通常含两张图：场景全景（`byType == 1`，旧 GovClient `ITS_Pictype_PicNum1`）与车牌特写（非场景有效图，旧 `PicNum2`）。现行 `HikvisionLprService` 只取场景图；事件仅 `LprImagePath`；通行 `SmallImageAttachmentId` 恒为 `null`；称重只绑单个 `AttachType.Lpr`。UrbanManagement 附件白名单仅为 `Lpr(5)` / `UrbanPhoto(6)`。

方案 B：新增 `AttachType.LprCloseUp = 7`，全景继续 `Lpr`，特写独立类型，便于替换、展示标签与 `snapImages` 排序。

## Goals / Non-Goals

**Goals:**

- Urban / Recycle 海康路径同时落盘并上传全景 + 特写
- 通行 Large/Small 与称重 `Lpr`/`LprCloseUp` 语义一致
- UM 白名单、Tus/multipart、Admin 标签、萧山 `[大图, 小图]` 对齐
- 无特写（臻识或缺帧）时平滑降级为单全景

**Non-Goals:**

- 不改 GovClient 现行「只留场景图」行为
- 不新增 mapper / 不为纯映射注册 DI
- 不把特写塞进列表右侧缩略（通行列表仍可只放大图）
- 不清理历史仅全景数据

## Decisions

### 1. AttachType 方案 B：`LprCloseUp = 7`

- **选择**：枚举新增 `LprCloseUp`，数值 `7`；MaterialClient 与 UrbanManagement 同值对齐。
- **备选 A**：同 `Lpr` 多附件靠顺序区分 → 替换/审批/标签易混，否决。
- **命名**：与代码侧 `Lpr` 一致（历史 spec 文案偶发写 `Lrp`，实现以 `Lpr`/`LprCloseUp` 为准）。

### 2. 海康提取规则

```
foreach pic in struPicInfo[0..dwPicNum):
  if dwDataLen == 0: continue
  if byType == HikItsPictureTypeScene (1): scene = pic
  else: closeUp = first non-scene (plate close-up)
```

- 有 scene → 存为全景（`Lpr` / Large）
- 有 closeUp 且当前模式为 Urban 或 Recycle → 在回调中存为特写（`LprCloseUp` / Small）；Standard 仅走原有全景落盘流程
- 仅有其一 → 只传存在的；禁止复制凑双图
- 旧版 `COMM_UPLOAD_PLATE_RESULT`：无独立特写缓冲则只全景（与今日一致）

### 3. 事件与落库

| 字段/列 | 含义 | AttachType |
|---------|------|------------|
| `LprImagePath` | 全景相对路径（兼容） | `Lpr` |
| `LprCloseUpImagePath` | 特写相对路径（可空） | `LprCloseUp` |
| Passage `LargeImageAttachmentId` | 全景附件 | `Lpr` |
| Passage `SmallImageAttachmentId` | 特写附件 | `LprCloseUp` |

称重：`AttachmentService` 按类型分别 upsert，禁止用 `LprCloseUp` 覆盖 `Lpr`。

### 4. 上传与 Gov `snapImages`

- Urban 同步白名单：`Lpr | LprCloseUp | UrbanPhoto`
- Passage upload：已传 Large+Small Id，补齐落库即可
- Recycle：若业务照片聚合含 LPR，纳入 `LprCloseUp`（入口优先级在 `Lpr` 之后，不抢 EntryPhoto）
- 组装 `snapImages`：`[Lpr Base64?, LprCloseUp Base64?]`，缺则省略，不垫空串凑位
- Admin：`PreviewPhotoItemDto` / 画廊标签：`Lpr`→「车牌全景」，`LprCloseUp`→「车牌特写」，`UrbanPhoto`→「现场抓拍」

### 5. 类型归属与 DI

- 双图解析结果用命名 `record`（禁止 tuple）
- 附件创建走现有 Service + 类型工厂；不新增 `*Mapper*` / 纯逻辑 Transient

## Risks / Trade-offs

- [海康偶发无特写或 byType 非常规] → 非场景首张兜底；缺则单图降级并打 Debug 日志
- [UM 白名单未同步部署导致客户端 400] → 先发 UM 接受 `7`，再发客户端；或同批次发布
- [审批「采纳枪机图」仍只产 `Lpr`] → 本 change 不强制产特写；文档标明特写仅设备回调
- [Recycle 平台 API 只要单图] → 按对方契约选主图（优先全景）；有特写则按对方字段扩展或附加，不阻断

## Migration Plan

1. UrbanManagement：枚举 + `IsUrbanWeighingAttachment` + FileService/Tus/Controller 文案与测试
2. MaterialClient.Common：枚举、海康双存、事件字段
3. Urban 通行/称重绑定与上传白名单；Recycle 同步白名单
4. Admin 标签与 `snapImages` 排序
5. 回滚：停发客户端即可（UM 多接受 `7` 无害）；已落库 `LprCloseUp` 行可保留

## Open Questions

- Recycle 对端 API 是否已有独立「小图」字段；若无，本 change 默认只保证本地落库 + 能上传的通道携带，对端映射在联调时确认（不阻塞 Urban 主路径）。
