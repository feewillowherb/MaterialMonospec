# Tasks: add-project-remote-code-fields

## 1. Backend Entity, DTO & Migration (`repos/UrbanManagement`)

- [x] 1.1 在 `UrbanManagement.Core/Entities/GovProject.cs` 新增 `RemoteCode`、`RemoteCodeScreenshotPath` 属性及 `UpdateRemoteCode` / `ReplaceRemoteCodeScreenshot` 实例方法
- [x] 1.2 在 `UrbanManagement.Core/Models/GovProjectDto.cs` 扩展 `RemoteCode`、`HasRemoteCodeScreenshot`、`RemoteCodeScreenshotVersion` 字段并在 `FromEntity` 中映射
- [x] 1.3 在 `UrbanManagement.Core/EntityFrameworkCore/UrbanManagementDbContext.cs` 配置列最大长度（500），新增 EF Core Migration `AddGovProjectRemoteCodeFields` 并更新 `UrbanManagementDbContextModelSnapshot.cs`

## 2. Backend Service & Admin BFF (`repos/UrbanManagement`)

- [x] 2.1 在 `UrbanManagement.Core/Services/ProjectRemoteInfoService.cs` 实现 `IProjectRemoteInfoService` / `ProjectRemoteInfoService`（500 字符校验、5MB 图片校验、写入 `Uploads/remote-code/`、覆盖/移除时清理旧文件、路径穿越防护与安全读取）
- [x] 2.2 在 `UrbanManagement.Admin/AdminBffEndpoints.cs` 新增 `PUT /api/admin/projects/{id:guid}/remote-info` 和 `GET /api/admin/projects/{id:guid}/remote-code-screenshot` 鉴权端点

## 3. Admin Vue Frontend (`repos/UrbanManagement`)

- [x] 3.1 在 `UrbanManagement.Admin/client/src/api/projects.ts` 扩展 `GovProjectDto` 类型，新增 `updateProjectRemoteInfo` 与 `buildProjectRemoteScreenshotUrl`
- [x] 3.2 在 `UrbanManagement.Admin/client/src/views/ProjectListView.vue` 非已竣工表格中新增「远程码」（明文、无复制按钮）与「远程码截图」（点击查看大图）列，操作列新增「远程码」按钮及维护弹窗（支持文件选择、`Ctrl+V` 粘贴截图、5MB 校验、点击查看大图、覆盖与移除）

## 4. Verification

- [x] 4.1 在 `UrbanManagement.Core.Tests` 新增单元测试覆盖远程码 500 字符边界、5MB 限制、单图覆盖清理旧文件、移除截图与安全读取
- [x] 4.2 运行 `dotnet test`、`dotnet build` 与 Admin 前端 `npm run build` 验证全部通过
