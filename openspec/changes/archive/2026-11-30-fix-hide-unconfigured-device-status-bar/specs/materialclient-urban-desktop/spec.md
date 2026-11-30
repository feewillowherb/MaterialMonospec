## MODIFIED Requirements

### Requirement: 主界面布局四行结构

MaterialClient.Urban 主界面 MUST 采用四行三列布局。设备状态栏（Row 3）MUST 使用 MaterialClient.UI 的 DeviceStatusBar 共享控件替代内联实现。使用 MaterialClient 共享样式类替代内联样式。

#### Scenario: 主界面布局
- **WHEN** 主界面加载完成
- **THEN** SHALL 显示标题栏（Row 0, Auto height, #4169E1 背景）
- **AND** SHALL 显示重量区（Row 1, Auto height, #4A85F9 渐变背景）
- **AND** SHALL 显示三列内容区（Row 2, *）：
  - Col 0 (280px): 称重记录列表 + 筛选 + 分页
  - Col 1 (*): 主内容区
  - Col 2 (360px): 照片显示区
- **AND** 存在可显示的设备时 SHALL 显示 MaterialClient.UI DeviceStatusBar 控件（Row 3, Auto height），设备列表为空时 SHALL 收起该行

#### Scenario: 重量区显示真实称重数据
- **WHEN** 称重管线正在运行
- **THEN** 重量区 SHALL 显示 CurrentWeight（由 ViewModel 绑定驱动）
- **AND** SHALL 显示 WeightStatus 文案和对应颜色
- **AND** SHALL NOT 显示 mock 数据

#### Scenario: 窗口配置
- **WHEN** 主界面首次显示
- **THEN** SHALL 设置窗口大小为 1280×800
- **AND** SHALL 设置最小大小为 900×600
- **AND** SHALL 居中显示在屏幕上
- **AND** SHALL 使用 `SystemDecorations="None"`（与 MaterialClient 一致）
- **AND** SHALL 设置窗口 Icon（`/Assets/fd-ico.ico`）

### Requirement: 设备状态栏实时更新

MaterialClient.Urban 设备状态栏 MUST 使用 MaterialClient.UI 的 DeviceStatusBar 共享控件实时显示设备在线状态，MUST NOT 使用内联状态栏实现。设备集合 MUST 与主应用完全一致。

#### Scenario: 设备状态显示
- **WHEN** 主界面加载完成且存在可显示的设备
- **THEN** SHALL 使用 `<ui:DeviceStatusBar>` 控件显示设备状态
- **AND** SHALL 按 `device-status-bar` 的配置规则显示地磅和已配置的可选设备（● 在线/离线）

#### Scenario: 设备状态更新
- **WHEN** 设备状态发生变化
- **THEN** SHALL 通过 ILocalEventBus 事件驱动更新
- **AND** SHALL 在 1 秒内更新状态栏显示
- **AND** 在线设备 SHALL 显示绿色指示器
- **AND** 离线设备 SHALL 显示红色指示器
