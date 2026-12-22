# Design: 城管项目与资源化项目远程码与远程码截图

## 1. 数据模型与实体方法

### 1.1 `GovProject` 字段

在 `UrbanManagement.Core.Entities.GovProject` 新增：

```csharp
public string? RemoteCode { get; private set; }
public string? RemoteCodeScreenshotPath { get; private set; }
```

- `RemoteCode`：最大长度 `500`，可空，明文文本，无业务关联。
- `RemoteCodeScreenshotPath`：最大长度 `500`，可空，存放相对于存储根目录的规范化路径（如 `remote-code/{projectId:N}_{yyyyMMddHHmmssfff}.png`）。

### 1.2 类型归属方法（遵循 `type-owned-methods`）

在 `GovProject` 上提供实例方法：

```csharp
public void UpdateRemoteCode(string? remoteCode)
{
    var normalized = string.IsNullOrWhiteSpace(remoteCode) ? null : remoteCode.Trim();
    if (normalized is { Length: > 500 })
    {
        throw new ArgumentException("RemoteCode cannot exceed 500 characters.", nameof(remoteCode));
    }

    RemoteCode = normalized;
}

public string? ReplaceRemoteCodeScreenshot(string? relativePath)
{
    var previousPath = RemoteCodeScreenshotPath;
    var normalized = string.IsNullOrWhiteSpace(relativePath) ? null : relativePath.Trim();
    RemoteCodeScreenshotPath = normalized;
    return previousPath;
}
```

- `GovProjectPullManager` 与 `GovProject.ApplyActivationSync` 均不触碰 `RemoteCode` 与 `RemoteCodeScreenshotPath`，确保目录拉取与激活回写不会覆盖运营填写的数据。

### 1.3 `GovProjectDto` 投影

`GovProjectDto` 新增：

- `RemoteCode` (`string?`)
- `HasRemoteCodeScreenshot` (`bool`)：`!string.IsNullOrWhiteSpace(entity.RemoteCodeScreenshotPath)`
- `RemoteCodeScreenshotVersion` (`string?`)：当有截图时取 `Path.GetFileNameWithoutExtension(entity.RemoteCodeScreenshotPath)`（包含时间戳），用于前端 URL `?v=...` 规避覆盖上传后的浏览器缓存。

### 1.4 EF Core 配置与迁移

- `UrbanManagementDbContext.OnModelCreating` 为 `GovProject` 增加：
  - `b.Property(e => e.RemoteCode).HasMaxLength(500);`
  - `b.Property(e => e.RemoteCodeScreenshotPath).HasMaxLength(500);`
- 新增 EF Core Migration `AddGovProjectRemoteCodeFields`，添加两个 `nvarchar(500)` 可空列，并同步更新 `UrbanManagementDbContextModelSnapshot`。

## 2. 服务端存储与接口设计

### 2.1 应用服务与文件存储

遵循 `minimal-di` 与 `UrbanManagement/AGENTS.md`（接口与实现同文件、使用 `[AutoConstructor]`、禁用 tuple）：

- 在 `UrbanManagement.Core/Services/ProjectRemoteInfoService.cs` 定义 `IProjectRemoteInfoService` 与 `ProjectRemoteInfoService`（`ITransientDependency` + `[AutoConstructor]`，因需要注入 `IRepository<GovProject, Guid>` 与 `IStoragePathResolver`）。
- 使用命名 `record`（禁止 tuple）：
  - `ProjectRemoteInfoUpdateRequest(Guid ProjectId, string? RemoteCode, bool RemoveScreenshot, Stream? ScreenshotStream, string? FileName, string? ContentType, long? FileSize)`
  - `ProjectRemoteScreenshotFile(string FullPath, string ContentType)`
- 校验规则：
  - `RemoteCode` trim 后长度 `<= 500`；超出返回 `UserFriendlyException`（HTTP 400）。
  - 图片大小 `<= 5 * 1024 * 1024`（5MB）；超出返回 `UserFriendlyException`（HTTP 400）。
  - 允许的扩展名 / Content-Type：`.jpg`/`.jpeg` (`image/jpeg`)、`.png` (`image/png`)、`.webp` (`image/webp`)、`.gif` (`image/gif`)；根据 Content-Type 或扩展名归一化扩展名。
- 存储路径与清理：
  - 目标目录：`Path.Combine(storagePathResolver.GetStorageRootAbsolute(), "remote-code")`（默认解析为 `{ContentRoot}/Uploads/remote-code`）。
  - 文件名：`{projectId:N}_{DateTimeOffset.UtcNow:yyyyMMddHHmmssfff}{ext}`。
  - 若 `ScreenshotStream != null`：先写入新文件，更新 `GovProject` 并 `autoSave: true`；保存成功后，若存在旧路径且位于 `remote-code` 目录内，最佳努力删除旧文件。若保存失败，清理刚写入的新文件。
  - 若 `RemoveScreenshot == true` 且未上传新图：清空 `RemoteCodeScreenshotPath` 并持久化，随后删除旧文件。
- 路径安全：所有路径读写前使用 `Path.GetFullPath` 校验其严格位于 `remote-code` 根目录之下，防止路径穿越。

### 2.2 Admin BFF 端点（`AdminBffEndpoints.cs`）

挂在受 `.RequireAuthorization()` 保护的 `/api/admin` 分组下：

- `PUT /api/admin/projects/{id:guid}/remote-info`
  - 接受 `multipart/form-data`（`remoteCode`、`removeScreenshot`、`screenshot`）。
  - 调用 `IProjectRemoteInfoService.UpdateAsync(...)`，返回更新后的 `GovProjectDto`。
  - 对 `UserFriendlyException` 返回 400 JSON `{ error: { message } }`；项目不存在返回 404。
- `GET /api/admin/projects/{id:guid}/remote-code-screenshot`
  - 调用 `IProjectRemoteInfoService.TryOpenScreenshotAsync(id)`，不存在返回 404，否则返回 `Results.File(file.FullPath, file.ContentType)`（`Cache-Control: private, max-age=3600`）。

## 3. 前端 UI 与交互设计（`UrbanManagement.Admin/client`）

城管项目页（`productCode = 5001`）与资源化项目页（`productCode = 5020`）共用 `ProjectListView.vue`：

1. **表格列（仅在 `!isCompletedView` 时显示）**：
   - 「远程码」列：明文显示 `row.remoteCode || '-'`，开启 `show-overflow-tooltip`，不提供一键复制按钮。
   - 「远程码截图」列：当 `row.hasRemoteCodeScreenshot` 为真时，使用 `el-image` 渲染缩略图，绑定 `:preview-src-list="[buildRemoteScreenshotUrl(row)]"` 与 `preview-teleported`，点击查看大图；无图时显示 `-`。
   - 顶部搜索框过滤逻辑不变，不按 `remoteCode` 搜索。
2. **操作列与维护弹窗**：
   - 操作列新增「远程码」按钮，点击打开「远程信息」弹窗。
   - 弹窗内：
     - 「远程码」：`el-input type="textarea"`，`maxlength="500"`，`show-word-limit`，明文、非必填。
     - 「远程码截图」：
       - 点击上传/覆盖（限制图片文件且 ≤ 5MB）。
       - **粘贴截图**：弹窗打开期间监听 `window` 的 `paste` 事件，检测 `clipboardData.items` 中的 `image/*` 项，提取 `File` 并校验 ≤ 5MB，立即生成本地预览（`URL.createObjectURL`）覆盖当前预览图；弹窗关闭时移除事件监听并 `revokeObjectURL`。
       - 缩略图使用 `el-image` 支持点击查看大图；提供「移除截图」按钮。
     - 点击「保存」调用 `PUT /api/admin/projects/{id}/remote-info`，成功后更新本地 `projects` 数组中对应行并关闭弹窗。
