## Why

手机端经扫码登录进入 Recycle 后，出货/卸货照片无法可靠查看。附件接口本身在带 `Recycle.Session` 时能返回 JPEG，但手机页用裸 `<img src="/api/attachments/{id}">` 依赖子请求自动带 Cookie，且没有点击放大；现场表现为打开运单后看不到图。

## What Changes

- 手机端出货/卸货照片改为凭会话 Cookie 拉取附件字节再以 blob URL 展示（不再依赖 `<img>` 直接打鉴权 URL）
- 手机待卸货列表与运单详情支持点击照片全屏查看
- 电脑版 `el-image` 预览路径保持不变；附件 `GET /api/attachments/{id}` 契约不变

## Capabilities

### New Capabilities

- `recycle-mobile-attachment-images`：手机端鉴权附件图片的加载与查看行为

### Modified Capabilities

- （无）服务端附件鉴权与 StorageKey 读取规则不变

## Impact

- 仓库：`repos/UrbanManagement`（`UrbanManagement.Recycle` Vue 手机页）
- API：无变更；仍要求同站 `Recycle.Session`
- 不动：扫码 ticket / SSO、电脑版清单预览、附件存储路径
