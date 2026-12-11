# Design: Recycle 手机浏览器 H5 视图与 PC 网页端扫码登录

## 1. 架构概览

本变更在现有 `UrbanManagement.Recycle` 单体 Web Host 内实现「同域名、同鉴权、同 API、端侧双视图」：

```mermaid
flowchart LR
    PC["PC 浏览器（宽屏）"] -->|"/vehicles /contracts /transports"| SPA["UrbanManagement.Recycle Vue SPA"]
    PC -->|"POST /api/mobile-auth/tickets"| AUTH["RecycleMobileAuthEndpoints"]
    Mobile["手机浏览器（窄屏）"] -->|"/login（账号密码）"| LOGIN["Login.cshtml"]
    Mobile -->|"/m/auth?ticket=xxx（扫码）"| AUTH
    LOGIN -->|"RecycleSessionCookie"| SPA
    AUTH -->|"一次性消费 Ticket → RecycleSessionCookie → 302 /m/home"| SPA
    SPA -->|"Desktop: Shell.vue"| PCViews["现有 PC 表格视图"]
    SPA -->|"Mobile: MobileShell.vue"| MViews["新增 /m/* 移动端视图"]
    MViews -->|"/api/transports /api/contracts /api/vehicles"| API["RecycleWebEndpoints"]
```

## 2. 后端设计（`UrbanManagement.Recycle`）

### 2.1 一次性扫码 Ticket 存储与端点

为避免引入不必要的数据库迁移与表维护，扫码 Ticket 生命周期极短（180 秒）且无需跨重启持久化或吊销，使用进程内线程安全存储：

- 文件：`src/UrbanManagement.Recycle/Sso/RecycleMobileAuthTicketStore.cs`（接口 `IRecycleMobileAuthTicketStore` 与实现 `RecycleMobileAuthTicketStore` 同文件，接口在前，遵循 `UrbanManagement/AGENTS.md`）。
- 注册：实现 `ISingletonDependency`（有运行期状态，符合 `minimal-di` 门槛），采用 `ConcurrentDictionary<string, MobileAuthTicketRecord>`。
- 数据模型（命名 `record`，禁用 tuple）：
  ```csharp
  public sealed record MobileAuthTicketIssueResult(
      string RawTicket,
      DateTimeOffset ExpiresAtUtc);

  public sealed record MobileAuthTicketRecord(
      string UserId,
      string UserName,
      int ProductCode,
      DateTimeOffset ExpiresAtUtc);

  public sealed record MobileAuthTicketConsumeResult(
      bool Accepted,
      MobileAuthTicketRecord? Ticket,
      string? FailureReason);
  ```
- 安全约束：
  - 生成 32 字节密码学随机数（`RandomNumberGenerator.GetBytes(32)`），Base64Url 编码为 `RawTicket`，存储键为 `SHA-256(RawTicket)` 的十六进制摘要。
  - `Consume(string rawTicket, DateTimeOffset now)` 使用 `ConcurrentDictionary.TryRemove` 保证**单次消费原子性**，并发重放时仅首次成功。
  - 每次 `Issue` / `Consume` 时顺带清理已过期条目，防止内存堆积。

### 2.2 扫码登录端点与中间件白名单

- `POST /api/mobile-auth/tickets`（受现有 `RecycleSsoSessionMiddleware` 保护，仅已登录 PC 会话可调用）：
  - 从当前 `HttpContext.User` 提取 `NameIdentifier`、`Name`、`product_code`（Testing 环境下无 User 时使用本地默认测试账号，便于本地联调）；
  - 调用 `IRecycleMobileAuthTicketStore.Issue(...)` 生成 180 秒有效 Ticket；
  - 返回 `MobileQrTicketResponse(string Url, DateTimeOffset ExpiresAtUtc, int ExpiresInSeconds)`，其中 `Url` 为当前请求的 `{Scheme}://{Host}/m/auth?ticket={rawTicket}`。
- `GET /m/auth`（新增到 `RecycleSsoSessionMiddleware.IsAnonymous` 白名单）：
  - 读取查询参数 `ticket`；
  - 调用 `Consume` 校验存在且未过期；
  - 成功时构造 `SsoWebLoginResult.Accept(ticket.UserId, ticket.UserName, ticket.ProductCode)` 并调用 `RecycleSessionCookie.SignInAsync(httpContext, result, options)` 写入与 `/login` 完全一致的持久化 Cookie，返回 `302 Redirect("/m/home")`；
  - 失败（缺失、已过期、已被使用）时返回 `302 Redirect("/login?returnUrl=%2Fm%2Fhome&reason=qr_expired")`，用户可直接用密码登录或重新扫码。
- `Login.cshtml` 配合：
  - 当 query 含 `reason=qr_expired` 时，在表单上方显示简短提示「二维码已失效，请重新扫码或使用账号密码登录」。
  - 保持 `login.css` 在小屏下输入框字体 `>= 16px`（防止 iOS Safari 聚焦缩放）。

### 2.3 多张收货照片支持（`RecycleWebEndpoints.cs`）

- 当前 `POST /api/transports/{id}/photos` 已支持同一运单多次上传 `purpose=receive` 附件，`RecycleAttachmentAppService.ListLinksAsync` 也会返回该运单的全部附件链接。
- 仅需扩展 `TransportPageRow`：
  - 新增 `IReadOnlyList<string> ReceivePhotoUrls`（按时间顺序返回所有 `RecycleAttachmentPurpose.ReceivingProof` 附件 URL）；
  - 保留既有 `string? ReceivePhotoUrl`（取首张），确保现有 PC 端 `Transports.vue` 零破坏兼容；
  - 同步在 `POST /api/transports/{id}/photos` 响应中返回 `{ ok: true, url: "/api/attachments/{id}" }`，便于前端即时回显。

## 3. 前端设计（`UrbanManagement.Recycle/client`）

### 3.1 同 SPA 路由分流

在 `client/src/router.ts` 中新增 `/m` 路由树，与 PC 路由树并列：

- PC 路由：`/` → `Shell.vue`（`/vehicles`、`/contracts`、`/transports`）。
- 手机路由：`/m` → `MobileShell.vue`：
  - `/m/home`：主页（公司项目横幅、待收货/待补皮重提醒、3 大入口：`卸货确认`、`车运清单`、`车辆管理`、底部 TabBar `主页 / 个人中心`；不设「出货打卡」）
  - `/m/pending`：待卸货列表（车牌搜索、状态筛选 `全部 / 待收货 / 待补皮重`）
  - `/m/unload/:id`：卸货登记（摘要卡 + 补选/更换启用车牌弹窗 + 末端企业联想 + 合同/卸点/产品联动 + 卸货时间 + 1~3 张卸货凭证拍照/相册含 Canvas 水印压缩）
  - `/m/transports`：车运清单（已收货列表 + 搜索）
  - `/m/transports/:id`：清单详情（完整字段 + 过磅照 + 多张卸货凭证照预览）
  - `/m/vehicles`：车辆管理（车牌搜索 + 最新/最早排序 + 新增/编辑/启停/删除）
  - `/m/profile`：个人中心（当前登录用户、切换电脑版、退出登录）
- 自动分流规则（`router.beforeEach`）：
  - 若 `window.innerWidth <= 768` 且用户未主动选择「电脑版」（`sessionStorage.getItem('recycle_view_mode') !== 'desktop'`），访问 `/`、`/vehicles`、`/contracts`、`/transports` 时自动重定向至 `/m/home`。
  - 访问 `/m/*` 时始终呈现手机端布局。

### 3.2 PC 端扫码弹窗（`Shell.vue`）

- 在 `Shell.vue` 顶栏用户区域左侧增加「手机扫码」按钮；
- 点击弹出对话框，调用 `POST /api/mobile-auth/tickets`，使用轻量纯 JS/SVG 二维码生成（`qrcode` npm 包，仅前端渲染为 DataURL/SVG，无外部网络请求），展示倒计时与「刷新二维码」按钮；倒计时归零后提示过期并允许一键刷新。

### 3.3 移动端图片压缩与时间水印（`client/src/mobile/imageWatermark.ts`）

- 纯函数工具模块，不引入重型依赖：
  - 接收 `File`，优先使用 `createImageBitmap`（自动校正手机 EXIF 方向）回退 `FileReader + Image`；
  - 等比缩放至最大边 `<= 1280px`；
  - 在图片底部绘制半透明黑色条与拍摄时间戳（`YYYY-MM-DD HH:mm:ss`）；
  - 输出 `image/jpeg`（quality `0.78`）的 `File` 对象，供 `FormData` 上传至 `POST /api/transports/{id}/photos`。

### 3.4 UI 文案纪律

严格遵循 `repos/UrbanManagement/AGENTS.md` 的 **Recycle Web demo UI** 规则：
- 页面只出现业务名词与操作按钮（如「卸货确认」「待补皮重」「拍照」「从相册选择」「手机扫码」），不写任何技术架构、OpenSpec、Mock 或地磅接口说明文案。

## 4. 风险与权衡

- **单实例内存 Ticket 存储**：当前 `UrbanManagement.Recycle` 为单实例部署，内存存储最简洁且无 Schema 变更；若未来扩展多副本水平部署，只需将 `IRecycleMobileAuthTicketStore` 实现替换为 Redis/SQL 即可，接口无需改动。
- **收货提交与多图上传顺序**：手机端提交卸货时，先调用 `PUT /api/transports/{id}` 保存合同/产品/收货时间/车牌，成功后串行上传 1~3 张压缩后的收货照片至 `POST /api/transports/{id}/photos`。若某张图片上传失败，保留当前表单与已选图片并提示重试，避免丢失现场照片。
