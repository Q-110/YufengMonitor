# YufengMonitor（誉风土豆蓝牙监控 · iPhone 纯离线免费版）

面向电动车「誉风土豆」控制器散热风扇的极简 iOS 原生监控应用：纯本地蓝牙通信、不联网、不依赖云服务、不依赖 `App Group`，支持 GitHub Actions 免费云端编译与免费 Apple ID 自签安装。

## 核心特性

- **精准还原官方 BLE 协议**：直连 `FFF0 / FFF1 / FFF2` 明文 GATT 服务，按「誉风助手」官方字节公式解析控制器实时温度（0.1°C 精度）、风速百分比、3 路风扇转速、温控阈值与模式档位。
- **平时读完即断，不抢微信调参**：点击快速读取后获取一帧有效数据立即断开连接，随时切回微信「誉风助手」无冲突。
- **骑行灵动岛 / 锁屏实时卡片**：开启骑行监控后挂起后台自动回连，靠近通电车辆自动唤醒并每 2 秒（或温度变化 ≥ 0.5°C）刷新灵动岛与锁屏卡片；每 60 秒自动发送 `0xAA` 保活。
- **180 秒断连自动保护**：车辆熄火或远离后时间戳自动变橙色提醒，180 秒内靠近自动恢复，超时自动结束实时活动并释放蓝牙。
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
