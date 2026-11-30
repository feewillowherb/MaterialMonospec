## 1. FdSoft.BasePlatform 和 PublicApi

- [x] 1.1 扩展目录 DTO，从现有项目状态投影竣工标记。

## 2. UrbanManagement

- [x] 2.1 保存并公开目录竣工标记，添加 SQL Server 迁移。
- [x] 2.2 增加独立分组、计数和只读列表，保留搜索、分页及 URL 筛选。

## 3. 验证

- [x] 3.1 严格验证 OpenSpec。
- [x] 3.2 验证代码构建和相关回归测试。
- [ ] 3.3 在目标环境验证 BasePlatform 标记竣工及改回在建后的列表切换。

本地验证包括 PublicApi 和 Vue 构建、EF 迁移 SQL 和模型快照检查、模拟目录数据下的前端分组，以及 20 条项目同步和工控机状态相关测试。全量测试因四个现有测试文件编译失败，定向运行时通过临时 MSBuild 参数排除了这些文件。
