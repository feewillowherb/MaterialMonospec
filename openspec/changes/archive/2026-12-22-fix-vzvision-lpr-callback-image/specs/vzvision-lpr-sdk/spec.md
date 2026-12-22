## MODIFIED Requirements

### Requirement: Vzvision 设备连接与车牌回调

系统 MUST 使用 `VzLPRClient_Open`（及配置中的 IP、端口、用户名、密码）建立与一体机的连接，注册 `VzLPRClient_SetPlateInfoCallBack` 时 MUST 启用图片回调（`bEnableImage = 1`），在回调中从 `TH_PlateResult` 解析车牌与颜色信息、从 `pImgFull` 提取并落盘全场景 JPEG 图片，并发布车牌识别事件（`LicensePlateRecognizedEventData`），且 `DeviceType` MUST 为 `LprDeviceType.Vzvision`。本能力**不**包含 **`VzLPRClient_StartRealPlay`**：系统 MUST NOT 为实现车牌业务而调用实时视频预览/浏览（无 HWND 预览窗口路径）。

#### Scenario: 无实时画面预览

- **WHEN** Vzvision LPR 集成按本规范运行
- **THEN** 系统 MUST NOT 依赖 `VzLPRClient_StartRealPlay` 完成车牌识别与事件上报

#### Scenario: 注册回调启用图片传输

- **WHEN** `VzvisionLprService` 打开设备句柄并调用 `VzLPRClient_SetPlateInfoCallBack`
- **THEN** 系统 MUST 传入 `bEnableImage = 1` 以启用回调图片数据传递

#### Scenario: 收到识别结果并发布事件

- **WHEN** SDK 以回调方式上报至少一条有效车牌结果
- **THEN** 系统 MUST 发布车牌识别事件，其中包含非空车牌号、映射后的颜色类型（若可解析）、来自配置的设备名称、正确的设备类型枚举值，以及当回调携带有效全场景图时对应的 `LprImagePath`

#### Scenario: 回调线程安全

- **WHEN** 非托管回调在任意线程执行
- **THEN** 系统 MUST 在回调线程完成必要的非托管读取与异步事件发布，MUST NOT 使用 `ObserveOn(RxApp.MainThreadScheduler)` 调度到 UI 线程，避免应用关闭时死锁

## ADDED Requirements

### Requirement: Vzvision 回调图片编码与落盘

`VzvisionLprService` 在车牌回调中处理 `pImgFull`（`VZ_LPRC_IMAGE_INFO`）时，MUST 使用 `VzLPRSDK.dll` 提供的 `VzLPRClient_ImageEncodeToJpeg` 接口在回调返回前将原始图像结构编码为 JPEG 字节流（质量使用 `JpegCompressionUtil.LprCompressionQuality`），并落盘至 `Lpr/{yyyy}/{MM}/{dd}/` 目录。系统 MUST NOT 将 `VZ_LPRC_IMAGE_INFO.pBuffer` 当作现成 JPEG 字节流直接拷贝或按 `uWidth * uHeight * 3` 估算并扫描 `0xFF 0xD9`。当 `pImgFull` 为空、像素缓冲为空或 SDK 编码失败时，系统 MUST 记录告警日志并返回 `null`，MUST NOT 阻断车牌识别事件发布。

#### Scenario: 回调携带有效原始图像时正确编码并落盘 JPEG

- **WHEN** `OnPlateInfo` 收到非空 `pImgFull` 且 `VZ_LPRC_IMAGE_INFO` 指向有效像素缓冲
- **THEN** 系统 MUST 调用 `VzLPRClient_ImageEncodeToJpeg` 将图像编码为有效 JPEG 字节（以 `0xFF 0xD8` 开头、`0xFF 0xD9` 结尾）
- **AND** MUST 将文件写入 `Lpr/{yyyy}/{MM}/{dd}/` 目录下并返回相对路径写入 `LicensePlateRecognizedEventData.LprImagePath`

#### Scenario: 回调无图片或编码失败时告警降级

- **WHEN** `pImgFull` 为 `IntPtr.Zero`，或 `imgInfo.pBuffer` 为 `IntPtr.Zero`，或 `VzLPRClient_ImageEncodeToJpeg` 返回值 `<= 0`
- **THEN** 系统 MUST 记录 Warning 日志（含车牌号与失败原因/返回码）并返回 `null`
- **AND** 车牌识别事件 MUST 仍正常发布（`LprImagePath` 为 `null`）
