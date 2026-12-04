# YufengMonitor（誉风土豆蓝牙监控 · iPhone 纯离线免费版）

面向电动车「誉风土豆」控制器散热风扇的极简 iOS 原生监控应用：纯本地蓝牙通信、不联网、不依赖云服务、不依赖 `App Group`，支持 GitHub Actions 免费云端编译与免费 Apple ID 自签安装。

## 核心特性

- **完整官方 BLE 读写协议**：直连 `FFF0 / FFF1 / FFF2` 明文 GATT 服务，支持实时温度（0.1°C 精度）、风速百分比、自适应 2/3 路转速解析，以及 App 内调参（静音/均衡/暴力预设、自动记忆的自定义温控参数、一键关停/恢复、解锁、改名与设密）。
- **常驻靠近自动回连**：绑定一次设备后长期保持待命，每次靠近通电车辆自动后台连接并持续刷新；每 60 秒自动发送 `0xAA` 保活。
- **自动常驻灵动岛 / 锁屏卡片**：打开 App 即自动开启并维持灵动岛，锁屏卡片与首页均无冗余断开按钮；如需释放蓝牙，可在首页右上角 `⋯` 菜单中断开并在重连后自动亮起。
- **温度优先的原生主控页面**采用 iOS 系统分组背景与圆角卡片，跟随系统深浅色，首页依次展示设备状态、温度圆环与三项辅助读数、单行 4 格模式栏、风扇转速和温控阈值。设备选择与自定义参数使用配套原生样式，一键关停、改名、设密与断开蓝牙位于右上角 `⋯` 菜单。

## 目录结构

- `project.yml`：XcodeGen 工程描述（2 个 App ID：`YufengMonitor` + `YufengMonitorLiveActivity`，外加 `YufengMonitorTests`）
- `Sources/Shared/`：主 App 与灵动岛共用的协议解码器、数据模型与深蓝液态玻璃组件
- `Sources/App/`：CoreBluetooth 后台管理、离线 Live Activity 协调器、SwiftUI 界面与系统快捷指令
- `Sources/LiveActivity/`：锁屏卡片与灵动岛（紧凑态 / 最小态 / 展开态）实现
- `Tests/`：协议解码、预设档位、短应答与异常帧容错单元测试
- `.github/workflows/build-ipa.yml`：GitHub Actions 免费 `macos-latest` 自动单测 + 打包无签名 `.ipa`
- `docs/ble-protocol.md`：完整 BLE 协议字节表与 `nRF Connect` 实车核对指引
- `docs/install-free-ios.md`：零成本云编译、Windows `Sideloadly` / `SideStore` 免费安装与实车验收清单
