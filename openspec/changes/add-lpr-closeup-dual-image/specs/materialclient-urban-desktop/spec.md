## MODIFIED Requirements

### Requirement: Lrp 附件类型保存

MaterialClient.Urban MUST 在 UrbanMode = 201 时保存车牌识别全景图片为 `Lpr` 类型附件，并在存在车牌特写落盘路径时额外保存 `LprCloseUp` 类型附件；MUST NOT 在其他模式保存 `Lpr` / `LprCloseUp` 附件。LPR 图片 MUST 经过压缩处理。创建称重记录时，若当前称重周期内存在已落盘的全景相对路径，MUST 将该路径写入 `AttachmentFile` 且 `AttachType = Lpr`；若存在特写相对路径，MUST 另写 `AttachmentFile` 且 `AttachType = LprCloseUp`，并均关联至该 `WeighingRecord`。替换或采纳全景 `Lpr` MUST NOT 删除已有 `LprCloseUp`。

#### Scenario: Urban 模式保存 Lrp 附件

- **WHEN** UrbanMode = 201 且车牌识别成功并已生成全景 LPR 图片文件
- **THEN** SHALL 在创建称重记录时写入 `AttachmentFile`，`AttachType = Lpr`
- **AND** SHALL 使用 `JpegCompressionUtil.TryCompressJpegBytes` 压缩图片（在 LPR 服务落盘阶段）
- **AND** SHALL 压缩质量保持车牌识别清晰度
- **AND** SHALL 通过 `WeighingRecordAttachment` 关联到当前称重记录

#### Scenario: Urban 模式同时保存 LprCloseUp

- **WHEN** UrbanMode = 201 且识别周期同时存在全景与特写相对路径
- **THEN** SHALL 写入 `AttachType = Lpr` 与 `AttachType = LprCloseUp` 各一条
- **AND** SHALL 二者均关联到同一称重记录

#### Scenario: 非Urban 模式不保存 Lrp 附件

- **WHEN** WeighingMode != UrbanMode (201)
- **THEN** MUST NOT 保存 `Lpr` 或 `LprCloseUp` 类型附件
- **AND** SHALL 使用现有附件类型（Photo 等）

#### Scenario: Hikvision Lrp 附件保存

- **WHEN** HikvisionLprService 执行车牌识别且 WeighingMode = UrbanMode
- **THEN** SHALL 将识别结果全景图片落盘并在称重记录创建时关联为 `Lpr` 类型
- **AND** WHEN 同时提取到特写图片 THEN SHALL 落盘并通过 `LicensePlateRecognizedEventData.LprCloseUpImagePath` 传递供称重落库为 `LprCloseUp`
- **AND** SHALL 压缩图片以减少存储空间
- **AND** SHALL 通过 `LicensePlateRecognizedEventData.LprImagePath` 传递全景相对路径供称重落库使用

#### Scenario: Vzvision Lrp 附件保存

- **WHEN** VzvisionLprService 执行车牌识别且 WeighingMode = UrbanMode
- **THEN** SHALL 将识别结果图片落盘并在称重记录创建时关联为 `Lpr` 类型
- **AND** SHALL 压缩图片以减少存储空间
- **AND** SHALL 通过 `LicensePlateRecognizedEventData.LprImagePath` 传递相对路径供称重落库使用
- **AND** WHEN 设备未提供独立特写 THEN MUST NOT 强制创建 `LprCloseUp`

#### Scenario: Lrp 图片压缩质量

- **WHEN** 压缩 `Lpr` 或 `LprCloseUp` 图片
- **THEN** SHALL 使用适当的 JPEG 质量（85-95%）
- **AND** SHALL 确保车牌号码仍然清晰可识别
- **AND** SHALL 减少文件大小至少 30%

#### Scenario: 当前周期无 LRP 图片

- **WHEN** UrbanMode = 201 但当前称重周期内无 `LprImagePath`
- **THEN** SHALL 仍创建称重记录与 UrbanPhoto 附件（若有抓拍）
- **AND** MUST NOT 创建空的 `Lpr` 或 `LprCloseUp` 附件记录
