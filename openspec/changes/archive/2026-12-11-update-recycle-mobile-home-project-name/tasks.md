## 1. 后端 session 与项目上下文

- [x] 1.1 在 `UrbanManagement.Core` 增加命名 `record RecycleBoundProject(Guid SourceProId, string ProName)`，扩展 `IRecycleProjectContext` 提供 `RequireBoundProjectAsync`（绑定无效时抛既有 unbound 异常或按 design 约定由调用方处理）
- [x] 1.2 将 `GET /api/session` 改为返回含 `UserName`、`ProjectName`（及可选 `SourceProId`）的命名 `record`；绑定无效时 `ProjectName` 为空字符串，不填产品品牌
- [ ] 1.3 补充/更新覆盖 session 与绑定校验的单元或宿主测试（若已有 Recycle 测试工程则挂入）

## 2. 手机端文案

- [x] 2.1 更新 `MobileHome.vue`：banner 主标题绑定 `projectName`，无值显示「未绑定项目」，去掉写死的「萧山资源化利用」
- [x] 2.2 更新 `MobileProfile.vue`：站点/项目行使用同一 session 项目名称，去掉写死的「萧山资源化利用网页端」
- [x] 2.3 确认电脑版 `Shell.vue` 品牌标题未改动

## 3. 验证

- [ ] 3.1 本地或 lab 上登录/扫码后确认 `/api/session` 含项目名，手机主页与个人中心展示与 `GovProject.ProName` 一致
