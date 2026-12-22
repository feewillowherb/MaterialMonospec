# project-remote-code-fields Specification

## Purpose

定义城管项目（ProductCode 5001/5002/0）与资源化项目（ProductCode 5020）的运营维护字段「远程码」和「远程码截图」的持久化、文件存储与覆盖清理、Admin 鉴权接口以及前端列表与弹窗维护能力。

## ADDED Requirements

### Requirement: GovProject 持久化远程码与远程码截图路径

`GovProject` 实体与 `GovProjects` 数据库表 SHALL 新增可空字段 `RemoteCode`（最大长度 500）与 `RemoteCodeScreenshotPath`（最大长度 500）。两个字段均为纯运营维护信息，无业务关联，非必填；BasePlatform 目录拉取同步与客户端在线激活回写 SHALL NOT 覆盖这两个字段的已有值。

#### Scenario: 保存与读取远程码文本
- **WHEN** 运营为任意城管项目或资源化项目保存长度不超过 500 字符的明文远程码
- **THEN** 系统 SHALL 将去首尾空白后的明文值持久化到 `GovProject.RemoteCode`
- **AND** 项目列表与详情 DTO SHALL 原样返回明文 `RemoteCode`

#### Scenario: 清空远程码文本
- **WHEN** 运营提交空字符串或仅空白字符作为远程码
- **THEN** 系统 SHALL 将 `GovProject.RemoteCode` 置为 `null`

#### Scenario: 超长远程码被拒绝
- **WHEN** 提交的远程码去首尾空白后超过 500 字符
- **THEN** 系统 SHALL 拒绝保存并返回 HTTP 400 错误提示

### Requirement: 远程码截图存储于 Uploads/remote-code 且单张可覆盖

系统 SHALL 将远程码截图保存于 `{StorageRoot}/remote-code/`（默认 `Uploads/remote-code/`）目录，单个项目最多保留一张当前有效截图。上传文件 SHALL 仅允许图片类型（JPG/PNG/WebP/GIF）且大小不超过 5MB。

#### Scenario: 上传并覆盖单张截图
- **WHEN** 运营为项目上传一张不超过 5MB 的合法图片
- **THEN** 系统 SHALL 将图片写入 `Uploads/remote-code/` 目录并更新 `GovProject.RemoteCodeScreenshotPath`
- **AND** 若该项目此前已有旧截图文件，系统 SHALL 在数据库更新成功后删除旧文件

#### Scenario: 超过 5MB 或非图片文件被拒绝
- **WHEN** 上传文件超过 5MB 或不是受支持的图片格式
- **THEN** 系统 SHALL 拒绝请求并返回 HTTP 400 错误，且不修改原截图记录

#### Scenario: 移除已有截图
- **WHEN** 运营选择移除截图并保存
- **THEN** 系统 SHALL 将 `GovProject.RemoteCodeScreenshotPath` 置为 `null` 并删除磁盘上的旧截图文件

#### Scenario: 鉴权读取截图
- **WHEN** 已登录的 Admin 用户请求 `GET /api/admin/projects/{id}/remote-code-screenshot`
- **THEN** 系统 SHALL 校验文件路径位于 `Uploads/remote-code/` 内并返回对应图片文件流
- **AND** 若项目无截图或文件缺失，返回 HTTP 404

### Requirement: 城管项目页与资源化项目页展示与维护远程码及截图

`UrbanManagement.Admin` 的城管项目页与资源化项目页 SHALL 在非已竣工视图中展示「远程码」与「远程码截图」两列，并提供维护弹窗。

#### Scenario: 列表展示远程码与查看大图
- **WHEN** 运营查看城管项目页或资源化项目页的在建/正常视图
- **THEN** 列表 SHALL 明文展示「远程码」列（不提供点击复制按钮）
- **AND** 列表 SHALL 展示「远程码截图」列，有图时显示缩略图且点击可查看大图，无图时显示 `-`
- **AND** 顶部关键字搜索框 SHALL NOT 扩展到按远程码搜索
- **AND** 切换到「已竣工」视图时 SHALL NOT 展示这两列

#### Scenario: 弹窗内填写远程码与粘贴/选择截图
- **WHEN** 运营点击项目行操作列的「远程码」按钮打开维护弹窗
- **THEN** 弹窗 SHALL 允许编辑最多 500 字符的明文远程码（非必填）
- **AND** 弹窗 SHALL 支持点击选择图片文件或直接在弹窗内粘贴剪贴板截图（单张 ≤ 5MB）
- **AND** 弹窗内缩略图 SHALL 支持点击查看大图、覆盖重传与移除截图
- **AND** 点击保存成功后，列表行 SHALL 立即更新为最新的远程码与截图预览
