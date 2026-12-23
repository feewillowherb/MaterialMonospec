## MODIFIED Requirements

### Requirement: Vzvision 回调图片编码与落盘

`VzvisionLprService` 在车牌回调中处理 `pImgFull`（`VZ_LPRC_IMAGE_INFO`）时，MUST 使用 `VzLPRSDK.dll` 提供的 `VzLPRClient_ImageEncodeToJpeg` 接口在回调返回前将原始图像结构编码为 JPEG 字节流（质量使用 `JpegCompressionUtil.LprCompressionQuality`），并落盘至 `Lpr/{yyyy}/{MM}/{dd}/` 目录。系统 MUST NOT 将 `VZ_LPRC_IMAGE_INFO.pBuffer` 当作现成 JPEG 字节流直接拷贝或按 `uWidth * uHeight * 3` 估算并扫描 `0xFF 0xD9`。当 `pImgFull` 为空、像素缓冲为空或 SDK 编码失败时，系统 MUST 记录告警日志并返回 `null`，MUST NOT 阻断有效车牌识别事件发布。当回调返回空车牌或无效车牌占位符（例如 `_无_`）但携带有效 `pImgFull` 时，系统 MUST 仍将图片编码落盘并以空车牌（`PlateNumber = ""`）发布携带 `LprImagePath` 的 `LicensePlateRecognizedEventData`（与海康 LPR 行为对齐）；若无效车牌且无有效图片，则记录告警并不发布事件。

#### Scenario: 回调携带有效原始图像时正确编码并落盘 JPEG

- **WHEN** `OnPlateInfo` 收到非空 `pImgFull` 且 `VZ_LPRC_IMAGE_INFO` 指向有效像素缓冲
- **THEN** 系统 MUST 调用 `VzLPRClient_ImageEncodeToJpeg` 将图像编码为有效 JPEG 字节（以 `0xFF 0xD8` 开头、`0xFF 0xD9` 结尾）
- **AND** MUST 将文件写入 `Lpr/{yyyy}/{MM}/{dd}/` 目录下并返回相对路径写入 `LicensePlateRecognizedEventData.LprImagePath`

#### Scenario: 回调无图片或编码失败时告警降级

- **WHEN** `pImgFull` 为 `IntPtr.Zero`，或 `imgInfo.pBuffer` 为 `IntPtr.Zero`，或 `VzLPRClient_ImageEncodeToJpeg` 返回值 `<= 0`
- **THEN** 系统 MUST 记录 Warning 日志（含车牌号与失败原因/返回码）并返回 `null`
- **AND** 有效车牌识别事件 MUST 仍正常发布（`LprImagePath` 为 `null`）

#### Scenario: 无效车牌占位符仍保留回调图片

- **WHEN** `OnPlateInfo` 收到无效车牌占位符（例如 `_无_`）或空白车牌，且 `pImgFull` 指向有效像素缓冲
- **THEN** 系统 MUST 仍将 `pImgFull` 编码保存为 JPEG 附件
- **AND** MUST 发布 `LicensePlateRecognizedEventData`，其中 `PlateNumber` 为空字符串且 `LprImagePath` 指向已保存的图片
- **AND** 若同时无有效图片，系统 MUST 仅记录 Warning 日志且不发布事件
