# Design: Urban V2 Four-Machine-Code Slot Binding (`ProductCode = 5050`)

## Context

`MaterialClient.Urban` 1.0（`ProductCode = 5001`）在 BasePlatform（`JC_ProductAuthority.MachineCode`）、UrbanManagement（`GovProject.MachineCode` + `JwtAntiTamperService` F4）和 `RefreshJwt` 三处均为单值覆盖与严格相等校验，导致一个项目同一时刻仅能绑定一台工控机。

目前 UrbanManagement 的运维侧（SignalR 在线态 `ClientOnlineStatus`、设备健康明细 `ClientDeviceOnlineStatus`、日志拉取、OTA 控制面）已按 `(ProId, ClientId)` 支持同一项目多工控机实例并发在线。本设计在保持 `5001` 路径零破坏的前提下，引入独立产品码 `5050`（Urban V2），通过槽位子表与成员验签打通「1 项目 ↔ 最多 4 台工控机同时在线」的授权闭环。

## Goals / Non-Goals

### Goals

- 新增 Urban V2 产品（`ProductCode = 5050`，落地前核对 BP `JC_Product` 未占用），支持单项目最多 **4 台工控机同时在线**（槽位 `1..4`）。
- BasePlatform 与 UrbanManagement 均采用**槽位子表**存储 `Slot`、`MachineCode`（可空）、`SiteName`，不修改 `5001` 单字段语义。
- 同项目允许 `5001` 与 `5050` **并存（不做互斥）**，双方授权有效期与机器码集合完全隔离。
- `SiteName` 仅在 BasePlatform 维护，随激活/Catalog 同步到 UrbanManagement，并经 JWT 传给客户端，在称重/过车记录上**冗余快照**保存。
- 2.0 `MaterialClient.Urban` **仅支持 `5050`**（全新安装，不兼容本地 1.0 数据），UrbanManagement Web/服务端同时承接 `5001` 与 `5050`。
- 槽位模型天然允许 `MachineCode` 为空并按 `Slot` 寻址，为后期按槽解绑预留扩展点。

### Non-Goals / Out of Scope

- **不做** `5001` 到 `5050` 的自动数据迁移或 1.0 → 2.0 桌面端无感升级（2.0 全新安装、重新激活）。
- **不做** 本期槽位解绑 UI / Unbind API（属后续独立 change，例如 `add-urban-v2-slot-unbind`）。
- **不做** `5050` 离线 `.urban` 授权文件下载（5050 全走在线激活码）。
- **不修改** `5001` 单机覆盖、F4 相等校验与离线下载既有行为。
- **禁止** 用逗号拼接多机器码存入单字段；**禁止** 数据库物理外键；**禁止** C# tuple 作为返回值/参数/字段类型（跨仓 C# 多值组合一律使用命名 `record`）。

## Decisions

### Product & Scope (D1–D8, D20, D26, D31, D32)

| ID | 决策项 | 结论 |
|----|--------|------|
| D1 | 并发场景 | 单项目最多 4 台工控机**同时在线**称重/过车（非主备）。 |
| D2 | 槽位与发码 | 固定槽位 `Slot ∈ {1, 2, 3, 4}`；BasePlatform 发码时**必选槽位**，Redis 载荷含 `Slot`、`ProductCode`、`SiteName`。 |
| D3 | 换机策略 | 同槽再激活**覆盖该槽 `MachineCode`**，其它 3 个槽不受影响。 |
| D4 | 项目级共享 | `5050` 的 `AccessCode` 与 `AuthEndTime` 在 4 槽间共享，不按槽拆有效期。 |
| D5 / D33 | 解绑（本期） | 本期**不交付**解绑 UI/API；换机靠发对应槽位激活码覆盖。 |
| D6 / D8 | 产品码 | 新增独立产品 Urban V2，**`ProductCode = 5050`**（暂定，BP 落地前核对 `JC_Product`）；`5001` 行为不变。 |
| D7 | 槽位上限 | 固定 4 槽（1–4），无第 5 槽。 |
| D20 | 5001 / 5050 关系 | **不做互斥**，同一 `ProId` 允许同时存在 `5001` 与 `5050` 授权，各自独立存储与校验。 |
| D26 / D31 | 客户端形态与迁移 | 2.0 `MaterialClient.Urban` **仅支持 `5050`**，全新安装、老数据可直接删除；无 1.0 → 2.0 升级/迁移需求。 |
| D32 | 场地名称 `SiteName` | 每槽带 `SiteName`；**仅允许在 BasePlatform 修改**；发码选填（空则默认 `场地1`~`场地4`），激活后可在 BP 直接改名；称重/过车记录**冗余 `SiteName` 快照**。 |

### Storage & API (D9–D11, D15–D19, D21, D30, D37)

| ID | 决策项 | 结论 |
|----|--------|------|
| D9 / D21 | 存储形态 | **槽位子表**（无物理外键，按逻辑列关联）：<br>• BasePlatform：新增 `JC_ProductAuthoritySlot`（`Id`, `AuthorityId`, `ProId`, `ProductCode`, `Slot`, `MachineCode?`, `SiteName`, `UpdateTime`，唯一索引 `(AuthorityId, Slot)`）<br>• UrbanManagement：新增 `GovProjectMachineSlot`（`Id`, `GovProjectId`/`ProId`, `Slot`, `MachineCode?`, `SiteName`, `LastSyncedAt`，唯一索引 `(ProId, Slot)`）；`GovProject` 增加 `V2AuthEndTime`（及可选 `V2AccessCode`）以与 `5001` 独立并存。 |
| D10 | Catalog 契约 | 复用 `GET /Api/ProjectCatalog/ListProjects`，支持返回 `ProductCode = 5050` 记录并附带 `slots` 数组（`slot`, `machineCode`, `siteName`）。`5050` 入目录条件：**至少一个槽 `MachineCode` 非空**（兼容后期空槽）。同一 `ProId` 并存 `5001` 与 `5050` 时按 `(ProId, ProductCode)` 分别返回，互不覆盖。 |
| D11 | 激活 API | **复用现有 `ActivateUrban` / `/api/urban/auth/activate`**，按请求 `ProductCode` 分支：`5001` 走原单字段覆盖，`5050` 走槽位子表按 `Slot` 覆盖。 |
| D15 | Redis 发码载荷 | 包含 `ProId`、`ProductCode`、`AccessCode`、`AuthEndTime`；当 `ProductCode = 5050` 时必含 `Slot (1..4)` 与 `SiteName`（归一化默认值 `场地{Slot}`）。缺 `Slot` 时拒绝发码/激活。 |
| D16 | 发码 UI | BasePlatform 5050 发码/授权页展示 4 个槽位状态（槽号、场地名称、遮掩机器码），支持选槽发码与直接编辑任意槽的 `SiteName`。 |
| D17 | 同机占两槽 | **拒绝**：激活 `5050` 槽 N 时，若该 `MachineCode` 已存在于同项目其它槽（`Slot != N`），返回明确错误并拒绝写入。 |
| D18 / D19 | 同槽同机 / 空槽 | 同槽同机再激活**幂等成功**并刷新 JWT；空槽允许激活占用。 |
| D30 | 离线文件 `.urban` | `5050` 本期**不做**离线 `.urban` 文件下载，全部走在线激活码。 |
| D37 | 后期解绑预留 | 子表以稳定 `Slot (1..4)` 寻址且 `MachineCode` 允许 `NULL`；F4 与 `RefreshJwt` 仅认**非空槽集合**；Catalog 同步允许部分或全部槽为空；预留后期 `UnbindSlot(proId, slot)` 扩展点。 |

### Token, F4 & Multi-IPC Runtime (D12–D14, D22–D25, D27–D29)

| ID | 决策项 | 结论 |
|----|--------|------|
| D12 / D13 | JWT Claims | `aud` 仍为 `MaterialClient.Urban`；`machineCode` 仍为单值（本请求机）；`5050` 签发的 JWT **必含** `productCode = "5050"`、`slot`（`"1"`..`"4"`）、`siteName`。 |
| D14 / D23 | `RefreshJwt` | `5050` 刷新请求必须携带请求机 `machineCode` 与 `productCode = 5050`；BasePlatform 校验该 `machineCode` 属于该项目 `5050` 非空槽集合后，按请求机重新签发 JWT（带最新 `siteName` 与 `authEndTime`）。 |
| D22 / D25 | UM F4 分流 | `JwtAntiTamperService` 解析 JWT `productCode` claim（缺失则按 `5001` 兼容老 1.0 客户端）：<br>• `5001`：`jwt.machineCode == GovProject.MachineCode` + 校验 `GovProject.AuthEndTime`；<br>• `5050`：`jwt.machineCode ∈ GovProjectMachineSlot(ProId)` 非空集合 + 校验 `GovProject.V2AuthEndTime`（按请求机触发 `RefreshJwt`）。 |
| D27 / D28 | 客户端本地状态 | `LicenseInfo` 仍只存本机 `MachineCode` + `LatestJwtToken`，扩展持久化 `ProductCode`、`Slot`、`SiteName`；仅本机所在槽被覆盖（导致本机 `machineCode` 不再属于非空槽集合）时触发 `DeviceChanged`。 |
| D29 | 客户端展示与记录快照 | 客户端 `StaticLicenseChecker` 要求 `productCode == 5050`；称重记录与过车记录上传 DTO 携带 `SiteName` 快照（服务端落库保留，1.0 老客户端缺该字段时允许为空）；客户端对非本机 `ClientRecordId` 的 `WeighingRecordApproved` SignalR 广播静默忽略。 |

## Architecture & Data Flow

### 激活与 F4 验签主链路（5050）

```mermaid
sequenceDiagram
    participant BPUI as BasePlatform Admin
    participant BP as BasePlatform PublicApi
    participant UM as UrbanManagement
    participant PC as MaterialClient.Urban 2.0

    BPUI->>BP: 选择项目 + 5050 + Slot(1..4) + SiteName 生成激活码
    BP->>BP: Redis 存储 {ProId, ProductCode=5050, Slot, SiteName, AccessCode, AuthEndTime}
    PC->>UM: POST /api/urban/auth/activate {ProductCode=5050, Code, MachineCode}
    UM->>BP: POST /Api/Auth/ActivateUrban {ProductCode=5050, Code, MachineCode}
    BP->>BP: 校验 Slot 与同机跨槽冲突(D17)，仅覆盖该 Slot 的 MachineCode & SiteName
    BP->>BP: 签发 JWT(productCode=5050, machineCode=请求机, slot, siteName)
    BP-->>UM: 激活结果 + JWT + Slot + SiteName
    UM->>UM: Upsert GovProjectMachineSlot(ProId, Slot) + V2AuthEndTime（不覆盖 5001）
    UM-->>PC: 激活结果
    PC->>PC: LicenseInfo 落盘本机 MachineCode / Slot / SiteName / JWT

    Note over PC,UM: 后续业务上传与防篡改
    PC->>UM: 称重/过车请求(携带 JWT + SiteName 快照)
    UM->>UM: F4 按 JWT productCode=5050 分流: jwt.machineCode ∈ 非空槽集合 & V2AuthEndTime 有效
    UM->>BP: RefreshJwt(ProId, ProductCode=5050, MachineCode=jwt.machineCode)
    BP-->>UM: 最新 JWT(含最新 SiteName / AuthEndTime)
```

### 代码分层与编码约束

- **命名 `record` 替代 tuple**：跨仓 C# 内部方法签名与查询结果（如槽位解析结果、F4 验签输入/输出、Catalog 槽位 DTO）全部使用命名 `record`（如 `UrbanSlotBindingSnapshot(int Slot, string? MachineCode, string SiteName)`），禁止使用 `(T1, T2)` / `ValueTuple`。
- **类型归属变更与投影**：实体状态变更通过类型自身实例方法完成（如 `slot.BindMachine(machineCode, siteName, now)`、`slot.RenameSite(siteName, now)`、`licenseInfo.ApplyUrbanV2Activation(...)`）；跨类型转换使用静态 `From*` / `To*`，不新增 `*Mapper` / `*HelperService` DI 服务。
- **无数据库物理外键**：`JC_ProductAuthoritySlot` 与 `GovProjectMachineSlot` 均不配置数据库 FK 或 EF `HasForeignKey` / 导航属性，在 Service 层按 `ProId` / `AuthorityId` 组合查询。
- **ViewModel 不直连 Repository**：客户端与 Admin 界面数据读取一律经 Service 层。

## Risks / Trade-offs

- **Risk 1：BasePlatform `ProductCode = 5050` 数值冲突** → 实施首步先查 `JC_Product` 与枚举定义确认未占用，再锁定常量。
- **Risk 2：同项目并存 `5001` 与 `5050` 时 Catalog 覆盖彼此字段** → Catalog API 按 `(ProId, ProductCode)` 返回，`GovProjectPullManager` 按 `ProductCode` 分支写入各自字段/子表，并补充并存同步单测。
- **Risk 3：BP 修改 `SiteName` 后客户端本地名称延迟更新** → 客户端在下次 `RefreshJwt` 换回新 JWT 时自动更新 `LicenseInfo.SiteName`；历史称重/过车记录因采用快照不受影响，Admin 实时设备列表直接关联 `GovProjectMachineSlot.SiteName` 立即反映最新名称。
- **Risk 4：老 1.0 客户端（`5001`）回归破坏** → `5001` 路径保持原单字段读写，F4 对无 `productCode` claim 的历史 JWT 默认按 `5001` 校验，并要求补齐 5001 回归单测。

## Migration Plan

- **数据库（Expand-Only）**：
  - BasePlatform 新增 `JC_ProductAuthoritySlot` 表，不改动 `JC_ProductAuthority.MachineCode`。
  - UrbanManagement 新增 `GovProjectMachineSlot` 表、`GovProject.V2AuthEndTime`（可空）、`GovProject.V2AccessCode`（可空），以及称重记录/过车记录表的可空 `SiteName` 列；1.0 在网客户端零停机兼容。
  - MaterialClient 2.0 为全新安装，EF SQLite 迁移增加 `LicenseInfo` 的 `ProductCode`、`Slot`、`SiteName` 字段与本地上传快照字段。
- **发布顺序**：`FdSoft.BasePlatform`（含 PublicApi）→ `UrbanManagement`（迁移 + F4 + Catalog 同步 + Admin）→ `MaterialClient.Urban` 2.0 安装包。
- **Git 工作流**：采用 Mode A（Trunk-direct），实施阶段在有实际改动的子仓分别从 trunk 创建同名分支 `add-urban-v2-four-machine-code`，验证后 squash 单提交合入各仓 trunk。
