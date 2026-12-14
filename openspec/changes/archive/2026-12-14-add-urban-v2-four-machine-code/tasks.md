# Tasks: Urban V2 Four-Machine-Code Slot Binding (`ProductCode = 5002`)

> **分支约定（Mode A）**：实施前在有实际改动的子仓分别从 trunk 创建同名分支 `add-urban-v2-four-machine-code`；验证通过后以 squash 单提交合入各仓 trunk。
> **编码红线**：跨仓 C# 多值组合一律使用命名 `record`（禁止 tuple）；槽位子表禁止数据库物理外键与 EF `HasForeignKey`；实体状态变更使用类型自身实例方法，跨类型转换使用静态 `From*`/`To*`（不新增 Mapper/Helper DI 服务）；ViewModel 禁止注入 Repository。

## 1. FdSoft.BasePlatform（权威源，优先实施）

- [x] 1.1 核对 `JC_Product` 与 `ProductExtEnum` 确认 `5002` 未被占用，注册 Urban V2（`ProductCode = 5002`）
- [x] 1.2 新增 `JC_ProductAuthoritySlot` 槽位子表（`Id`, `AuthorityId`, `ProId`, `ProductCode`, `Slot`, `MachineCode?`, `SiteName`, `UpdateTime`，唯一索引 `(AuthorityId, Slot)`，无物理外键）与实体/持久化映射，保持 `JC_ProductAuthority.MachineCode` 专供 `5001` 不变
- [x] 1.3 实现槽位领域方法（如 `BindMachine`、`RenameSite`、`NormalizeSiteName` 默认 `场地{Slot}`）与同项目 `5001`/`5002` 并存（不做互斥）规则
- [x] 1.4 扩展授权/发码后台 UI：`5002` 展示 4 槽状态（槽号、场地名称、遮掩机器码），发码时必选槽 `1..4`、选填 `SiteName`（空则默认 `场地{Slot}`），支持在 BP 直接修改任意槽 `SiteName`（无需重发码）；`5002` 不显示离线 `.urban` 下载入口
- [x] 1.5 扩展 Redis 激活码载荷（含 `ProId`, `ProductCode`, `Slot`, `SiteName`, `AccessCode`, `AuthEndTime`），缺 `Slot` 时拒绝发码/激活
- [x] 1.6 扩展 `ActivateUrban` 按 `ProductCode` 分支：`5001` 保持原单字段覆盖；`5002` 校验同机跨槽冲突（D17 拒绝）、同槽同机幂等刷新（D18）、按槽覆盖写入 `JC_ProductAuthoritySlot` 并签发含 `productCode = 5002`、`slot`、`siteName`、`machineCode` 的 JWT
- [x] 1.7 扩展 `RefreshJwt`：当 `productCode = 5002` 时校验请求机 `machineCode` 属于该项目非空槽集合，按请求机重新签发 JWT（携带最新 `siteName` 与 `authEndTime`）
- [x] 1.8 扩展 `GET /Api/ProjectCatalog/ListProjects`：支持返回 `ProductCode = 5002`（至少 1 个非空槽即入目录）并附带 `slots` 数组（`slot`, `machineCode`, `siteName`），同项目 `5001` 与 `5002` 按 `(proId, productCode)` 分别返回互不覆盖
- [ ] 1.9 补充 BasePlatform 单测/回归验证：`5002` 四槽激活/覆盖/同机跨槽拒绝/改名/空槽兼容 + `5001` 单机回归

## 2. UrbanManagement（服务端与 Admin）

- [x] 2.1 新增 `GovProjectMachineSlot` 实体与 EF Core 迁移（`Id`, `ProId`, `Slot`, `MachineCode?`, `SiteName`, `LastSyncedAt`，唯一索引 `(ProId, Slot)`，无物理外键），`GovProject` 新增可空 `V2AuthEndTime`、`V2AccessCode`（Expand-Only 迁移，不影响 `5001`）
- [x] 2.2 称重记录与过车记录实体及 EF Core 迁移新增可空 `SiteName` 快照列；接收 DTO 与服务落库写入 `SiteName` 快照（兼容 1.0 老客户端缺省为空）
- [x] 2.3 更新 `GovProjectPullManager`：拉取边界接纳 `5002`（与 `5001`、`5020` 并存），按 `ProductCode` 独立同步 `GovProjectMachineSlot` 与 `V2AuthEndTime`（支持空槽与 `SiteName` 更新），不覆盖同项目 `5001` 字段
- [x] 2.4 更新 `UrbanAuthActivateAppService`：代理 `ActivateUrban` 按 `ProductCode` 分支，同步 `5002` 槽位与 `V2AuthEndTime`（按槽 upsert，不覆盖其它槽与 `5001`）
- [x] 2.5 更新 `JwtAntiTamperService`（F4）：解析 JWT `productCode` claim（缺省按 `5001` 兼容老 1.0 客户端）；`5002` 校验 `jwt.machineCode ∈ 非空槽集合` 与 `V2AuthEndTime`，并按请求机 `machineCode` + `productCode = 5002` 调用 `RefreshJwt`
- [ ] 2.6 更新 Admin 展示（项目/工控机详情与设备监控）：只读展示 `5002` 槽位列表与按 `MachineCode` 关联的 `SiteName`（Admin 不提供 `SiteName` 编辑入口，且本期不提供解绑按钮）
- [ ] 2.7 补充 UrbanManagement 单测：4 机并发 F4 通过、覆盖槽 1 踢旧机且槽 2–4 正常、5001/5002 同项目并存互不覆盖、改名后历史快照不变、1.0 老 JWT 回归通过

## 3. MaterialClient（Urban 2.0 桌面端）

- [x] 3.1 `ProductCode` 枚举新增 `UrbanV2 = 5002`；`MaterialClient.Urban` 2.0 切换至 `ProductCode.UrbanV2 (5002)`，不再支持 `5001`
- [x] 3.2 `LicenseInfo` 实体与 SQLite 迁移新增 `ProductCode`、`Slot`、`SiteName` 字段（采用实体实例方法更新激活与刷新后的字段）
- [x] 3.3 更新 `StaticLicenseChecker` 与启动门禁：要求 JWT 携带 `productCode == 5002`（拒绝 `5001` 或缺失 `productCode` 的旧令牌），提取并落盘 `Slot` 与 `SiteName`
- [x] 3.4 更新 `LicenseService` 激活与刷新流：激活请求固定发送 `ProductCode = 5002`；收到 `RefreshJwt` 新令牌时同步刷新本地 `LicenseInfo.SiteName` 与 `AuthEndTime`
- [x] 3.5 更新 `UrbanServerUploadService` 与 `UrbanPassageUploadService`：上传称重与过车 DTO 携带本地 `LicenseInfo.SiteName` 快照
- [x] 3.6 更新 `WeighingRecordApproved` SignalR 推送处理：当 `ClientRecordId` 不属于本机记录时静默忽略（不报错、不误发 ACK）
- [ ] 3.7 在项目信息页/主界面适当展示本机 `SiteName` 与槽位信息（通过 Service 获取，ViewModel 不直连 Repository）
- [ ] 3.8 补充 MaterialClient 单元测试：`5002` 启动门禁（拒绝 `5001` / 接受 `5002`）、`SiteName` 快照上报、非本机审批广播静默忽略

## 4. 跨仓联调与收尾验证

- [ ] 4.1 端到端联调验收：同项目 `5002` 四槽先后激活并同时在线上传（验证称重/过车 `SiteName` 快照、SignalR `(ProId, ClientId)` 独立在线态）
- [ ] 4.2 换机覆盖验收：重发槽 1 码由新机 E 激活，确认 E 正常、旧机 A 收到 `DeviceChanged`、槽 2–4 正常
- [ ] 4.3 并存与回归验收：同项目同时存在 1.0（`5001`）与 2.0（`5002`）工控机各自正常上传与刷新，互不影响
- [ ] 4.4 更新 `docs/2026-08-25-urban-v2-four-machine-code-binding/` 调研状态与最终决策摘要（标记已进入 OpenSpec 提案）
