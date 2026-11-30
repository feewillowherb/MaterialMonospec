## Context

BasePlatform 使用 `JCProject.Status` 表示项目状态，值 2 表示竣工。UrbanManagement 已定时按产品拉取项目目录，并在项目管理中结合工控机状态计算分组。

## Decisions

- 项目目录项新增 `isCompleted`，由 `JCProject.Status == 2` 生成。保留现有目录查询条件和授权期限处理。
- UrbanManagement 在 `GovProjects` 增加布尔列，现有记录默认值为 false。旧目录未提供标记时保留已有值。显式返回 false 时撤销竣工标记。
- 项目管理在计算设备分组和异常计数前剔除已竣工项目。已竣工分组保留项目资料、搜索和分页，同时隐藏设备状态、设备展开列、授权期限及业务操作。使用现有 URL 查询参数保存筛选，进入已竣工分组时清除异常条件。

## Deployment

先执行 UrbanManagement 数据库迁移，再部署使用新列的服务。BasePlatform PublicApi 更新后，下一次成功的目录拉取同步已竣工状态。
