## Why

竣工项目继续出现在日常设备分组时，会影响运维排查。项目管理需要提供独立的只读分组，供用户查找已竣工项目。

## What Changes

- 从 BasePlatform 项目目录同步竣工标记。
- 项目管理增加「已竣工」筛选与独立计数。已竣工项目移出日常项目分组与异常筛选。
- 已竣工列表只展示项目信息。授权到期、设备上报、称重接收和后台同步沿用现有流程。

## Capabilities

### Modified Capabilities

- `baseplatform-project-catalog-api`：目录返回竣工标记。
- `gov-project-baseplatform-pull-sync`：同步并持久化竣工标记。
- `admin-vue-workspace`：项目管理提供独立的已竣工列表。

## Impact

- FdSoft.BasePlatform：扩展目录响应 DTO。
- FdSoft.BasePlatform.PublicApi：从项目状态生成响应标记。
- UrbanManagement：扩展目录同步、数据库迁移、项目 DTO 和 Admin Vue 列表。
