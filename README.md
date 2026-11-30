# YufengMonitor（誉风土豆蓝牙监控 · iPhone 纯离线免费版）

面向电动车「誉风土豆」控制器散热风扇的极简 iOS 原生监控应用：纯本地蓝牙通信、不联网、不依赖云服务、不依赖 `App Group`，支持 GitHub Actions 免费云端编译与免费 Apple ID 自签安装。

## 核心特性

- **精准还原官方 BLE 协议**：直连 `FFF0 / FFF1 / FFF2` 明文 GATT 服务，按「誉风助手」官方字节公式解析控制器实时温度（0.1°C 精度）、风速百分比、3 路风扇转速、温控阈值与模式档位。
- **常驻靠近自动回连**：绑定一次设备后长期保持待命，以后每次靠近通电车辆自动后台连接并持续刷新温度与转速；每 60 秒自动发送 `0xAA` 保活。
- **一键释放蓝牙，随时微信调参**：需要打开微信「誉风助手」改参数时，手动点「释放蓝牙（切微信调参）」立即断开；调完点「重新连接」即可恢复靠近自动连。
- **独立手动灵动岛 / 锁屏实时卡片**：灵动岛与蓝牙连接彻底解耦，仅在首页手动点击「开启灵动岛」时显示；关闭灵动岛不影响蓝牙后台自动连接。
- **深蓝液态玻璃视觉**：延续深蓝液态玻璃双栏表盘风格，温度按冷蓝 / 翠绿 / 琥珀黄 / 警戒红分级变色，长按灵动岛可看 3 路转速并一键断开。

## 目录结构

- `project.yml`：XcodeGen 工程描述（2 个 App ID：`YufengMonitor` + `YufengMonitorLiveActivity`，外加 `YufengMonitorTests`）
- `Sources/Shared/`：主 App 与灵动岛共用的协议解码器、数据模型与深蓝液态玻璃组件
- `Sources/App/`：CoreBluetooth 后台管理、离线 Live Activity 协调器、SwiftUI 界面与系统快捷指令
- `Sources/LiveActivity/`：锁屏卡片与灵动岛（紧凑态 / 最小态 / 展开态）实现
- `Tests/`：协议解码、预设档位、短应答与异常帧容错单元测试
- `.github/workflows/build-ipa.yml`：GitHub Actions 免费 `macos-latest` 自动单测 + 打包无签名 `.ipa`
- `docs/ble-protocol.md`：完整 BLE 协议字节表与 `nRF Connect` 实车核对指引
- `docs/install-free-ios.md`：零成本云编译、Windows `Sideloadly` / `SideStore` 免费安装与实车验收清单
