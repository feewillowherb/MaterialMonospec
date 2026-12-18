## Context

`UrbanManagement.Recycle` 作为多客户共用的资源化利用 Web/H5 门户，需要将「进程级单项目绑定（`BoundSourceProId`）」升级为「用户会话级多项目动态上下文」。

## Goals / Non-Goals

**Goals**
- PublicApi 提供基于 `JC_UserRole`（`Role.ProductId = 5041`）与 `JC_Corporation`（项目级直接绑定 + 公司级 `RootCoId` 自动展开）并与 `JC_ProductAuthority`（`5020`）取交集的只读查询。
- Recycle 服务端在登录、刷新会话、切换项目与业务请求时，均由服务端验证 `active_pro_id` 属于该用户的授权项目集合，禁止信任前端任意 `ProId`。
- PC 右上角清晰展示当前 `ProName`，多项目支持可搜索下拉切换，单项目只读展示，零项目友好引导。
- Mobile H5 扫码继承 PC 当前 `active_pro_id`，并支持底部切换抽屉。

**Non-Goals**
- 不修改 `FdSoft.SSO` 登录协议。
- 不修改 `RecycleDeviceReceiveMiddleware` 的设备 JWT 鉴权链路（该链路已按设备自身 `SourceProId` 隔离）。

## Decisions

1. **PublicApi 接口契约**：
   - `GET /api/ProjectCatalog/ListUserProjects?userId={int}&roleProductCode=5041&projectProductCode=5020`
   - 鉴权：复用现有 `PublicApiServiceAuth`（与 `ListProjects` 同一中间件）。
   - 返回：`{ success: true, data: { items: [{ proId, proName, coId, coName }] } }`。
2. **授权项目解析与缓存（`UrbanManagement.Recycle`）**：
   - 新建 `IRecycleUserProjectAccessService` / `RecycleUserProjectAccessService`（`IMemoryCache` 短 TTL 60 秒按 `userId` 缓存，减少每次请求打 PublicApi；调用 `/api/session/switch-project` 或登录时可刷新）。
   - 查询结果与本地 `GovProjects`（`ProductCode == 5020 && !IsDeleted`）按 `SourceProId` 求交集，保证所有业务读写严格落在本地已同步的有效 5020 项目上。
   - 若 PublicApi 未配置 `BaseUrl` 或未开启（如本地单机实验），且配置了 `BoundSourceProId`，则回退返回该单个 `BoundSourceProId` 对应项目，确保向后兼容。
3. **Cookie 与 `IRecycleProjectContext`**：
   - `RecycleSessionCookie` 新增 `active_pro_id` Claim（GUID 字符串）；
   - `RecycleHttpProjectContext`（在 `UrbanManagement.Recycle` 注册覆盖默认 `IRecycleProjectContext`）解析顺序：
     1. 若 `HttpContext.Items` 含 `RecycleDeviceReceiveMiddleware.SourceProIdItem`（设备上传链路），直接使用该 `SourceProId`；
     2. 否则若当前已认证用户含 `active_pro_id` Claim，核验其属于该用户有效授权项目后返回；
     3. 否则若用户有授权项目列表，取首个有效项目返回；
     4. 否则若配置了 `RecyclePersistence:BoundSourceProId` 且未配置 PublicApi 用户查询，回退 `BoundSourceProId`；
     5. 均不可用则抛出 `RECYCLE:PROJECT_UNBOUND`。
4. **前端状态联动**：
   - `Shell.vue` 维护响应式项目上下文（`activeProId`、`projectName`、`projects`），切换项目成功后触发 `<router-view :key="activeProId" />` 重建当前业务页面，确保车辆/合同/运输/日产量全部彻底刷新、无跨项目残留状态。
