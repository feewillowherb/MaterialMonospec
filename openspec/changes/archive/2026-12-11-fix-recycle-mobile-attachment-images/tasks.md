## 1. Mobile image helper

- [x] 1.1 新增手机端鉴权图片 composable/组件：`fetch` 带 Cookie → blob URL，失败占位，卸载 revoke
- [x] 1.2 支持点击全屏预览与关闭

## 2. Wire mobile pages

- [x] 2.1 `MobilePending.vue` 出货缩略图改用鉴权图片组件
- [x] 2.2 `MobileTransportDetail.vue` 出货/卸货照片改用鉴权图片组件

## 3. Verify

- [ ] 3.1 扫码或同站 Cookie 下打开待卸货/详情，照片可见且可全屏查看
- [x] 3.2 `openspec validate fix-recycle-mobile-attachment-images --strict`
