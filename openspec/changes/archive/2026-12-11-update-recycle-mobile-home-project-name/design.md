## Context

Recycle 手机端主页 `MobileHome.vue` 将 banner 主标题写死为「萧山资源化利用」，个人中心写死「萧山资源化利用网页端」。`GET /api/session` 仅返回 `SessionName(UserName)`。真正的项目绑定在 `RecyclePersistence:BoundSourceProId`，对应 5020 `GovProject`（含 `ProName`），但未暴露给前端。

## Goals / Non-Goals

**Goals:**

- Session API 返回当前绑定项目的 `ProName`（及可选的 `SourceProId` 只读展示 id）
- 手机主页用户名上方、个人中心站点行展示项目名称
- 项目归属规则不变：仍只认服务端 `BoundSourceProId`

**Non-Goals:**

- 不改电脑版顶栏产品品牌文案
- 不在本 change 修复手机端附件图片无法查看（另案）
- 不引入客户端选项目或请求体改写项目

## Decisions

1. **扩展 `IRecycleProjectContext`，返回命名 `record`，禁止 tuple**  
   增加例如 `Task<RecycleBoundProject> RequireBoundProjectAsync(...)`，其中 `record RecycleBoundProject(Guid SourceProId, string ProName)`。现有 `RequireSourceProIdAsync` 可委托新方法以减少重复查询。  
   *备选*：仅在 endpoint 内直接查 `GovProject` — 否决，避免绕过绑定校验与重复 unbound 逻辑。

2. **`GET /api/session` 响应改为命名 `record`**  
   例如 `SessionSnapshot(string UserName, string ProjectName, Guid? SourceProId)`。绑定失败时 API 仍可返回用户名，`ProjectName` 为空字符串并记日志，或按现有业务 API 同样 fail-closed（与 list 一致优先 fail-closed 更安全）。本设计采用：**已登录但绑定无效时 `ProjectName` 为空，前端显示「未绑定项目」**，避免手机首页整页 500。

3. **前端只读 session 字段**  
   `MobileHome` / `MobileProfile` 使用 `projectName`；无值时显示「未绑定项目」，不得回退成产品品牌冒充项目名。

## Risks / Trade-offs

- [Risk] 绑定配置错误时用户看到空项目名 → Mitigation：文案「未绑定项目」+ 服务端日志  
- [Risk] 旧前端忽略新字段无影响 → Mitigation：仅加字段，不 **BREAKING** 删 `userName`  
- [Risk] `ProName` 过长撑破 banner → Mitigation：CSS 单行省略（实现时）

## Migration Plan

1. 实现后端 session + context  
2. 改 Vue 手机页  
3. 重建/发布 `um-recycle`（lab 或正式口按现有 Graph）  
4. 回滚：恢复旧 session 形状与写死文案即可；无 DB migration

## Open Questions

- 无
