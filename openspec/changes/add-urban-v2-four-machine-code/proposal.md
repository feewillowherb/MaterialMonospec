# Proposal: Urban V2 Four-Machine-Code Slot Binding (`ProductCode = 5002`)

## Why

当前城管地磅桌面端（`MaterialClient.Urban` 1.0，`ProductCode = 5001`）采用「1 项目 ↔ 1 机器码」的单机覆盖授权模型：BasePlatform `JC_ProductAuthority.MachineCode` 与 UrbanManagement `GovProject.MachineCode` 均为单字段覆盖写，F4 防篡改校验要求严格相等。现场多场地/多出入口项目需要同一项目下最多 **4 台工控机同时在线称重/过车**，并能区分每台工控机所属场地名称；同时已部署的 1.0（`5001`）客户需要保持原行为稳定运行，支持同一项目在 1.0 与 2.0 之间并存过渡。

## What Changes

1. **新增独立产品 Urban V2（`ProductCode = 5002`，暂定，落地前在 BasePlatform `JC_Product` 确认未占用）**：
   - 存量 `5001` 保持单机覆盖语义不变；同一项目允许 `5001` 与 `5002` **并存（不做互斥）**。
   - **2.0 客户端仅支持 `5002` 授权**，面向全新安装场景，无 1.0 → 2.0 本地升级或老数据迁移需求。
   - **UrbanManagement（Web / 服务端）同时兼容 `5001`（1.0 老客户端）与 `5002`（2.0 新客户端）**。
2. **固定 4 槽位子表模型 + 场地名称（`SiteName`）**：
   - BasePlatform 与 UrbanManagement 各自新增**槽位子表**（逻辑关联 `ProId` / 授权主键，无数据库外键），固定槽位 `Slot ∈ {1, 2, 3, 4}`，字段包含 `Slot`、`MachineCode`（可空，为后期按槽解绑预留）、`SiteName`（场地名称）。
   - `SiteName` **仅允许在 BasePlatform 修改**（发码选槽时选填，空则默认 `场地1`~`场地4`；激活后支持在 BasePlatform 槽位列表直接改名并经 Catalog 同步到 UrbanManagement）。
   - 4 槽共享 `5002` 项目级 `AccessCode` 与 `AuthEndTime`；`5001` 与 `5002` 的 `AuthEndTime` 在 UrbanManagement 独立存储与校验，互不覆盖。
3. **发码选槽、激活覆盖与成员验签**：
   - BasePlatform 发码时必选槽 `1..4`（Redis 载荷含 `ProId`、`ProductCode`、`Slot`、`SiteName`、`AccessCode`、`AuthEndTime`），复用 `ActivateUrban` 端点按 `ProductCode` 分支：
     - 同槽覆盖，其它槽不受影响；
     - 同槽同机再激活幂等刷新 JWT；
     - 同一 `MachineCode` 已占用同项目其它槽时拒绝激活；
     - 本期不做 `5002` 离线 `.urban` 文件下载，全部走在线激活码；
     - 本期不做解绑 UI/API，但槽位模型支持空槽与按 `Slot` 寻址（预留后期解绑）。
   - UrbanManagement F4（`JwtAntiTamperService`）按 JWT `productCode` 分流：缺省或 `5001` 走原单字段相等校验；`5002` 校验 `jwt.machineCode ∈ 非空槽集合` 与 `5002` 有效期，并按请求机调用 `RefreshJwt`。
4. **称重/过车记录冗余 `SiteName` 快照与多机协同**：
   - 客户端在 `LicenseInfo` 保存本机 `Slot` / `SiteName`，上传称重记录与过车记录时冗余写入 `SiteName` 快照（服务端落库保留，避免后续改名影响历史记录）。
   - 客户端处理按 `ProId` 组广播的 `WeighingRecordApproved` 推送时，对非本机记录静默忽略。

## Capabilities

### New Capabilities

- `urban-v2-four-machine-code`: Urban V2（`5002`）固定 4 槽位子表授权、发码选槽覆盖、`SiteName` 权威维护与业务记录快照、F4 成员校验与按请求机刷新 JWT、2.0 客户端 5002-only 激活与多机协同。

### Modified Capabilities

- `baseplatform-project-catalog-api`: 扩展目录接口支持 `ProductCode = 5002` 及其槽位子表明细（`slots`），按 `(ProId, ProductCode)` 返回且任一非空槽即入目录，不影响既有 `5001` / `5020` 契约。
- `gov-project-baseplatform-pull-sync`: 拉取边界接纳 `5002`（与 `5001`、`5020` 并存），独立同步 `5002` 槽位子表与 V2 有效期，不覆盖同项目 `5001` 数据。
- `urban-license-startup-gate`: 2.0 `MaterialClient.Urban` 启动门禁要求 JWT `productCode = 5002`（拒绝 `5001` 或缺省 `productCode` 令牌），在线激活路径不再依赖 `.urban` 离线文件。
- `materialclient-urban-desktop`: 2.0 桌面端采用 `ProductCode = 5002`，落盘本机 `Slot`/`SiteName`，上传称重与过车记录携带 `SiteName` 快照，并安全忽略非本机审批广播。

## Impact

- **`repos/FdSoft.BasePlatform`（含 PublicApi）**：`JC_Product` 注册 `5002`、新增槽位子表、授权/发码 UI 选槽与 `SiteName` 编辑、Redis 载荷扩展、`ActivateUrban` 按 `ProductCode` 分支、`RefreshJwt` 按请求机校验非空槽、`ProjectCatalog` 扩展 `5002` 与槽位返回。
- **`repos/UrbanManagement`**：新增 `GovProjectMachineSlot` 子表与 `5002` 独立有效期存储、称重/过车表新增 `SiteName` 快照列、`GovProjectPullManager` 支持 `5002` 与 `5001` 并存同步、`UrbanAuthActivateAppService` 按槽同步、`JwtAntiTamperService` F4 按 `productCode` 分流与按请求机刷新、Admin 展示工控机槽位与场地名称。
- **`repos/MaterialClient`**：`ProductCode` 新增 `UrbanV2 = 5002`、2.0 `MaterialClient.Urban` 仅支持 `5002`、`StaticLicenseChecker` 校验 `productCode == 5002`、`LicenseInfo` 扩展 `Slot`/`SiteName`、称重/过车上传 DTO 携带 `SiteName` 快照、`WeighingRecordApproved` 忽略非本机记录。
- **既有调研依据**：承接并更新 `docs/2026-08-25-urban-v2-four-machine-code-binding/` 中的决策（产品码定 `5002`、采用槽位子表、`SiteName` 提前纳入本期且仅 BP 可改、2.0 客户端仅认 `5002`、同项目 `5001`/`5002` 不互斥）。
