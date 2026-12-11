# Change: Recycle 手机浏览器 H5 视图与 PC 网页端扫码登录

## Why

萧山资源化利用现场人员在系统移植前习惯通过移动端完成「卸货确认、车运清单查看、车辆管理」等高频作业，但当前项目不希望开发和维护微信小程序；同时地磅工控端已将「车牌识别、称重、过磅抓拍」改为自动录入，原小程序的手动「出货打卡」已不再适用。

此外，现场卸货员既需要能在手机浏览器通过账号密码直接登录，也需要由已登录「萧山资源化利用网页端」的 PC 端提供限时二维码实现免密扫码进入，并要求卸货凭证支持上传多张（1~3 张）且必填。

## What Changes

1. **同站点自适应双视图（不拆新站点）**：
   - 手机端与「萧山资源化利用网页端」（`UrbanManagement.Recycle`）共用同一域名、同一后端与同一套 Vue SPA。
   - PC 宽屏保留现有 `Shell.vue` 表格后台；手机窄屏（或 `/m/*` 路径）进入独立的移动端视图，包含：主页、待卸货列表、卸货登记、车运清单与详情、车辆管理、个人中心。
   - 移除移植前小程序的手动「出货打卡」日常入口；手机端保持精简，不提供「删除未收货运单」、「修改毛重」和「单价/总金额计价预览」。
2. **双登录方式（密码登录 + PC 端扫码登录，无吊销）**：
   - **手机密码登录**：直接复用现有 `/login`（`Login.cshtml`），优化小屏表单触控体验。
   - **PC 网页端扫码登录**：在 PC 端顶栏新增「手机扫码登录」按钮与弹窗，调用 `POST /api/mobile-auth/tickets` 生成 3 分钟有效、单次消费即失效的同域名二维码（`/m/auth?ticket=...`）；手机扫码后由后端校验并消费 Ticket，复用 `RecycleSessionCookie.SignInAsync` 写入同项目作用域的持久化会话 Cookie 并 302 跳转 `/m/home`。
   - 会话过期沿用现有 `RecycleSessionCookie` 机制，不新增吊销授权码功能。
3. **卸货凭证支持多张（1~3 张）且必填**：
   - 移动端卸货登记页支持 1~3 张卸货凭证拍照/相册选择，客户端通过 HTML5 Canvas 压缩并自动绘制拍摄时间水印后逐张上传至 `POST /api/transports/{id}/photos`（`purpose=receive`），至少上传 1 张才允许提交。
   - 后端 `GET /api/transports` 扩展返回 `receivePhotoUrls`（所有收货凭证 URL 列表），同时保留 `receivePhotoUrl`（首张）兼容现有 PC 表格展示。

## Capabilities

### New Capabilities

- `recycle-mobile-h5`: 定义 `UrbanManagement.Recycle` 同站点移动端 H5 独立视图（主页、待卸货列表、卸货登记、车运清单、车辆管理）、Canvas 拍照压缩时间水印，以及 PC 端一次性限时二维码扫码登录与手机密码登录分流行为。

### Modified Capabilities

- `recycle-web-persistence-api`: 扩展 `GET /api/transports` 响应中的收货凭证字段以返回多张收货照片 URL（`receivePhotoUrls`），同时保持现有 `receivePhotoUrl` 向后兼容。

## Impact

- **受影响仓库**：仅 `repos/UrbanManagement`（`src/UrbanManagement.Recycle` 后端与 `client` Vue 前端；不涉及 `MaterialClient`、`FdSoft.BasePlatform` 或数据库 Schema 变更）。
- **分支策略**：Mode A（Trunk-direct），在 `repos/UrbanManagement` 与主仓库均自 trunk 切出同名分支 `add-recycle-mobile-h5-and-qr-login`。
- **调研依据**：[docs/2026-12-11-recycle-mobile-h5-workflow/00-调研总览.md](../../../docs/2026-12-11-recycle-mobile-h5-workflow/00-调研总览.md)（已获用户确认决策：同网页双视图、密码+扫码无吊销、多图必填、手机端精简）。
