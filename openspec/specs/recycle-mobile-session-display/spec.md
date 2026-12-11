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

