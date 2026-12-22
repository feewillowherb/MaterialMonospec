# Proposal: 城管项目与资源化项目新增远程码与远程码截图字段

## Why

运营人员在日常远程运维工控客户端时，需要在项目列表中记录并查阅各项目的远程协助码及目标客户端桌面/页面截图。目前城管项目页与资源化项目页均缺少承载这类纯运维信息的字段，运营只能在外部文档中维护，检索与核对效率低。

## What Changes

1. **项目实体与数据库扩展（`UrbanManagement.Core`）**：
   - 在 `GovProject` 实体新增 `RemoteCode`（可空文本，最大 500 字符）和 `RemoteCodeScreenshotPath`（可空相对路径，最大 500 字符）。
   - 新增 EF Core Migration 为 `GovProjects` 表添加对应可空列；BasePlatform 目录同步与客户端激活回写保持不修改这两个字段。
   - 扩展 `GovProjectDto` 暴露 `RemoteCode`、`HasRemoteCodeScreenshot` 和 `RemoteCodeScreenshotVersion`（用于图片覆盖后的缓存刷新）。
2. **远程信息维护与图片读取接口（`UrbanManagement.Admin`）**：
   - 新增 `PUT /api/admin/projects/{id:guid}/remote-info`（`multipart/form-data`），支持一次性保存远程码文本、上传/覆盖单张远程码截图或清空截图。
   - 截图文件存放于 `{StorageRoot}/remote-code/`（默认 `Uploads/remote-code/`），限制图片类型且单张不超过 5MB；覆盖上传或移除后清理旧截图文件。
   - 新增 `GET /api/admin/projects/{id:guid}/remote-code-screenshot` 鉴权读取截图。
3. **城管项目页与资源化项目页 UI（`UrbanManagement.Admin/client`）**：
   - 在非已竣工的项目列表中新增「远程码」（明文展示，不提供一键复制）与「远程码截图」（缩略图，点击查看大图）两列；不改变顶部关键字搜索范围，不在已竣工视图展示。
   - 在操作列新增「远程码」按钮，打开维护弹窗，支持填写/清空远程码（最多 500 字符）、点选文件上传截图、**弹窗内直接 `Ctrl+V` 粘贴剪贴板截图**、点击查看大图预览、覆盖上传及移除截图。

## Capabilities

### New Capabilities

- `project-remote-code-fields`: 定义 `GovProject` 的远程码与远程码截图持久化、文件存储与覆盖清理、Admin 鉴权接口，以及城管项目页与资源化项目页的列表展示与弹窗维护能力。

## Impact

- **受影响仓库**：`repos/UrbanManagement`（`UrbanManagement.Core`、`UrbanManagement.Admin`、`UrbanManagement.Core.Tests`）。
- **无业务耦合**：两个字段纯属运营维护信息，不参与 BasePlatform 同步、客户端授权或称重业务流程，不下发至桌面客户端。
- **兼容性**：数据库新增可空列，向后兼容存量数据与现有接口消费者；不修改 `AttachmentFile` 表结构与既有 `AttachType` 约束。
