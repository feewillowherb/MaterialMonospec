## Context

- Lab 验证：扫码 ticket 签发的 `Recycle.Session` Cookie 下，存在文件时 `GET /api/attachments/{id}` 返回 `image/jpeg`。
- 现场「照片加载失败」主因：`RecycleAttachments` 有记录但 Uploads 盘上文件缺失（lab 抽样 14 条仅 4 个文件仍在），`ReadAsync` 回 400，列表却仍下发 URL。
- 手机页改为凭 Cookie `fetch`→blob 展示，并对缺失文件在 `ListLinksAsync` 侧过滤，避免裂图/失败文案。

## Goals / Non-Goals

**Goals**

- 扫码登录后，手机待卸货与运单详情能稳定显示出货/卸货照片
- 点击照片可全屏查看
- 不改变附件 API 与鉴权模型

**Non-Goals**

- 不改电脑版预览
- 不引入短时 token / 匿名附件 URL
- 不在本 change 改项目名称展示（见 `update-recycle-mobile-home-project-name`）

## Decisions

1. **凭 Cookie 的 `fetch` → `blob:` URL 展示**  
   - 与列表接口相同的同站 Cookie 路径，避免部分手机浏览器对 `<img>` 子请求带 Cookie 不稳定。  
   - 备选：query token（否决：扩大攻击面、要改服务端）。

2. **轻量全屏预览（点击切换）**  
   - 不引入新 UI 库；详情与缩略图共用同一 blob URL。  
   - 备选：Element Plus `el-image` 上手机（否决：手机壳未统一注册 Element 图片预览依赖，且体积无必要）。

3. **组件边界**  
   - 新增手机侧 composable / 小组件封装「鉴权图加载 + 点击预览 + revokeObjectURL」；Pending / Detail 复用。

## Risks / Trade-offs

- [Risk] 大图全量进内存 → Mitigation：现状 `ReadAsync` 本就整文件返回；单页运单照片数量有限；卸载时 revoke。  
- [Risk] 401 时裂图无提示 → Mitigation：失败时显示「照片加载失败」占位，不静默空白。

## Migration Plan

- 仅发 Recycle 前端（随 `um-recycle` 镜像）。回滚即回退该镜像。

## Open Questions

- 无
