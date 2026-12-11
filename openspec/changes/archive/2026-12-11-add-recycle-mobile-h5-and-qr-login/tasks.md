# Implementation Tasks: add-recycle-mobile-h5-and-qr-login

> **Git Workflow**: Mode A (Trunk-direct) — 首次修改 `repos/UrbanManagement` 前自 `main`（`origin/HEAD`）切出同名分支 `add-recycle-mobile-h5-and-qr-login`。

## 1. 后端：一次性扫码登录与多图收货凭证（`repos/UrbanManagement`）

- [x] 1.1 新增 `src/UrbanManagement.Recycle/Sso/RecycleMobileAuthTicketStore.cs`（接口 `IRecycleMobileAuthTicketStore` 与实现同文件、使用命名 `record`、`ISingletonDependency`、32 字节加密随机 Ticket + SHA-256 键 + 180 秒 TTL + `TryRemove` 原子单次消费 + 过期清理）
- [x] 1.2 在 `RecycleSsoSessionMiddleware.IsAnonymous` 中放行 `/m/auth`
- [x] 1.3 在 `UrbanManagementRecycleModule.cs` / `RecycleWebEndpoints.cs` 中注册 `POST /api/mobile-auth/tickets`（签发同域名 `/m/auth?ticket=...`）与 `GET /m/auth`（消费 Ticket、调用 `RecycleSessionCookie.SignInAsync` 并 302 跳转 `/m/home`；失败时 302 跳转 `/login?returnUrl=%2Fm%2Fhome&reason=qr_expired`）
- [x] 1.4 更新 `Pages/Login.cshtml` / `Login.cshtml.cs` 与 `wwwroot/login/login.css`：识别 `reason=qr_expired` 显示友好提示，并确保手机小屏输入框触控与字体 `>= 16px`
- [x] 1.5 更新 `RecycleWebEndpoints.cs`：`TransportPageRow` 新增 `IReadOnlyList<string> ReceivePhotoUrls`（返回全部 `ReceivingProof` 附件 URL）并保留 `ReceivePhotoUrl` 首图兼容；`POST /api/transports/{id}/photos` 返回新附件 URL
- [x] 1.6 编写单元测试覆盖 `RecycleMobileAuthTicketStore`（正常单次消费、防重放二次消费失败、过期拒绝、缺失拒绝）与 `TransportPageRow` 多图输出
- [x] 1.7 在 `RecycleVehicleAppService` 中校验同项目车牌号唯一性（新增/编辑时拒绝重复车牌号，返回 `RECYCLE:VEHICLE_DUPLICATE`）

## 2. 前端：PC 扫码弹窗与手机端独立 H5 视图（`repos/UrbanManagement/src/UrbanManagement.Recycle/client`）

- [x] 2.1 安装前端二维码渲染包 `qrcode`（及 `@types/qrcode`），在 `Shell.vue` 顶栏新增「手机扫码」按钮与扫码登录弹窗（倒计时 + 刷新二维码）；在 `Vehicles.vue` 表格与弹窗中新增启用/停用 `el-switch` 并透传后端校验错误信息
- [x] 2.2 新增 `src/mobile/imageWatermark.ts`：实现 HTML5 Canvas 图片等比缩放压缩与底部拍摄时间水印绘制
- [x] 2.3 新增移动端布局壳 `src/layouts/MobileShell.vue`（顶部导航栏 + 底部 TabBar `主页 / 个人中心` + 移动安全区样式）
- [x] 2.4 新增移动端业务视图（均严格遵守仅业务文案规范，不写架构/设计说明）：
  - `src/views/mobile/MobileHome.vue`（公司横幅 + 待收货/待补皮重角标 + 三大入口：卸货确认、车运清单、车辆管理；无「出货打卡」）
  - `src/views/mobile/MobilePending.vue`（待卸货列表、车牌搜索、状态筛选 `全部 / 待收货 / 待补皮重`）
  - `src/views/mobile/MobileUnload.vue`（运单摘要 + 补选/更换项目启用车牌弹窗 + 末端企业联想联动合同/卸点/产品 + 卸货时间 + 1~3 张必填拍照/相册 ActionSheet 与 Canvas 水印压缩上传；不含改毛重、计价与删单）
  - `src/views/mobile/MobileTransports.vue` 与 `src/views/mobile/MobileTransportDetail.vue`（车运清单搜索 + 过磅照与全部卸货凭证照展示）
  - `src/views/mobile/MobileVehicles.vue` 与 `src/views/mobile/MobileVehicleForm.vue`（搜索、最新/最早排序、精确 kg 皮重维护、启用/停用、新增/编辑/删除；无运行状态徽标与车辆二维码）
  - `src/views/mobile/MobileProfile.vue`（当前用户、切换电脑版、退出登录）
- [x] 2.5 更新 `src/router.ts`：挂载 `/m/*` 路由树，并在 `beforeEach` 中对 `<= 768px` 视口（未主动选电脑版时）自动分流至 `/m/home`

## 3. 构建与验证

- [x] 3.1 运行前端构建 `npm run build`（生成 `wwwroot/` 静态资源）并确认无 TypeScript / Vite 报错
- [x] 3.2 运行 `dotnet build` 与 `dotnet test` 验证 `UrbanManagement.Recycle` 与核心测试全部通过
- [x] 3.3 复核 `openspec validate add-recycle-mobile-h5-and-qr-login --strict` 与 UI 文案合规性
