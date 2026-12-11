# recycle-mobile-attachment-images Specification

## Purpose
TBD - created by archiving change fix-recycle-mobile-attachment-images. Update Purpose after archive.
## Requirements
### Requirement: Mobile loads attachment images with session credentials

手机端展示出货/卸货照片时，SHALL 使用与页面会话相同的同站 Cookie 凭据请求 `GET /api/attachments/{id}`，再将成功响应渲染为图片；SHALL NOT 仅依赖浏览器对鉴权相对路径的裸 `<img src>` 自动加载作为唯一手段。

#### Scenario: Authenticated mobile session shows weighing photo

- **WHEN** 用户已通过扫码或账号登录 Recycle 手机端，且运单 `weighPhotoUrl` 指向有效附件
- **THEN** 待卸货列表或运单详情中的出货照片可见（非裂图、非永久空白）

#### Scenario: Missing session does not invent anonymous image access

- **WHEN** 请求附件时没有有效 `Recycle.Session`
- **THEN** 服务端仍返回未授权，手机端展示加载失败占位而非伪造图片

### Requirement: Mobile photo tap opens fullscreen preview

手机端已成功加载的出货/卸货照片 SHALL 支持点击后全屏查看，并支持关闭回到原页面。

#### Scenario: Tap weighing thumb opens preview

- **WHEN** 用户在手机待卸货列表或运单详情点击已加载的出货照片
- **THEN** 系统以全屏方式展示该照片，且用户可以关闭预览

