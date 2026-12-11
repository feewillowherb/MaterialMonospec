## Why

手机端扫码进入 Recycle 主页后，用户名上方固定显示产品品牌「萧山资源化利用」，现场人员无法确认当前绑定的是哪个工地/项目，与运维和收货场景期望的「项目名称」不一致。

## What Changes

- 扩展 Recycle `/api/session`：在现有用户名之外返回当前绑定项目的展示名称（来自 `RecyclePersistence:BoundSourceProId` 对应的 5020 `GovProject.ProName`）
- 手机主页 banner 与个人中心站点文案改为展示该项目名称；产品品牌文案不再占用用户名上方主标题位置
- 电脑版顶栏产品标题「萧山资源化利用网页端」保持不变（产品壳品牌）

## Capabilities

### New Capabilities

- `recycle-mobile-session-display`：手机端会话展示（项目名称、用户名）与主页/个人中心文案绑定规则

### Modified Capabilities

- `recycle-web-abp-host`：`/api/session` 必须携带绑定项目展示名；项目归属仍只来自服务端 `BoundSourceProId`

## Impact

- 仓库：`repos/UrbanManagement`（`UrbanManagement.Recycle` 宿主与 Vue client、`IRecycleProjectContext` / session 契约）
- API：`GET /api/session` 响应字段扩展（兼容旧客户端忽略未知字段）
- 不动：SSO 登录、扫码 ticket、`BoundSourceProId` 绑定规则、电脑版 brand 标题
