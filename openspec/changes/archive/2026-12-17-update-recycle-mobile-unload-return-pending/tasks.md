# Tasks

## 1. UrbanManagement.Recycle 前端修改

- [x] 1.1 修改 `repos/UrbanManagement/src/UrbanManagement.Recycle/client/src/views/mobile/MobileUnload.vue`，将提交成功后的 `router.replace('/m/transports')` 改为 `router.replace('/m/pending')`。

## 2. 构建与验证

- [x] 2.1 在 `repos/UrbanManagement/src/UrbanManagement.Recycle/client` 执行 `npm run build` 验证前端构建通过。
- [x] 2.2 在主仓库运行 `openspec validate update-recycle-mobile-unload-return-pending --strict` 验证规范无误。
