# recycle-mobile-session-display Specification

## Purpose
TBD - created by archiving change update-recycle-mobile-home-project-name. Update Purpose after archive.
## Requirements
### Requirement: Mobile home shows bound project name above the user

Recycle 手机端主页 SHALL 在用户名上方展示当前绑定项目的 `ProName`（来自 `/api/session` 的项目名称字段）。SHALL NOT 在该位置使用产品品牌文案「萧山资源化利用」或「萧山资源化利用网页端」冒充项目名称。

#### Scenario: Bound project name is shown after QR login

- **WHEN** 用户通过扫码或账号登录进入 `/m/home`，且服务端 `BoundSourceProId` 对应有效的 5020 `GovProject`
- **THEN** 主页 banner 主标题 SHALL 显示该 `GovProject.ProName`
- **AND** 用户名仍显示在主标题下方

#### Scenario: Unbound project falls back without product brand

- **WHEN** 用户已登录但绑定项目名称不可用（未配置或校验失败）
- **THEN** 主页 banner 主标题 SHALL 显示明确的未绑定提示（例如「未绑定项目」）
- **AND** SHALL NOT 回退显示产品品牌名称

### Requirement: Mobile profile shows the same project name

个人中心 SHALL 使用与主页相同的 session 项目名称展示当前站点/项目，SHALL NOT 写死「萧山资源化利用网页端」作为项目行。

#### Scenario: Profile site row mirrors session project name

- **WHEN** 用户打开 `/m/profile` 且 session 含非空项目名称
- **THEN** 站点/项目行 SHALL 显示该项目名称

### Requirement: PC top-right header displays active ProName and supports multi-project switching

`Shell.vue` SHALL display the active `projectName` (`ProName`) in the top-right header area. When the user has more than one authorized `5020` project, the header SHALL render a searchable project dropdown switcher that posts to `/api/session/switch-project` and reloads the active business view. When the user has exactly one authorized project, it SHALL render a read-only project badge without dropdown controls. When the user has zero authorized projects, the UI SHALL render a clear unassigned-project guidance state instead of triggering unhandled `500` business queries.

#### Scenario: Multi-project user switches project from PC top-right header

- **WHEN** a user with two authorized `5020` projects selects the second project in the top-right switcher
- **THEN** the client SHALL call `POST /api/session/switch-project`
- **AND** the top-right header SHALL update to the new `ProName`
- **AND** the current page (`Transports`, `Vehicles`, `Contracts`, or `Productions`) SHALL reload with the new project's data

### Requirement: Mobile H5 inherits active project on QR login and supports project switching

When PC issues a one-time mobile QR login ticket, the ticket SHALL include the current `activeProId`. After scanning, Mobile H5 SHALL display the active `ProName` on `/m/home` and `/m/profile`, and when multiple authorized projects exist, allow switching projects from the mobile project banner.

#### Scenario: Mobile QR login preserves PC active project

- **WHEN** a PC user switches to project B and generates a mobile QR ticket
- **THEN** scanning the QR code SHALL sign in the mobile session with `active_pro_id = B`

