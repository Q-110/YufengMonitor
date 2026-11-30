# 零成本云编译与免费自签安装指南（Windows + iPhone）

本方案不需要 Mac，也不需要付费苹果开发者账号（0 元）。核心流程：**GitHub 免费云端编译无签名 `.ipa` → Windows 用 `Sideloadly`（或手机 `SideStore`）用免费 Apple ID 签名装进 iPhone**。

> 本工程只包含 2 个 App ID（`YufengMonitor` 主应用 + `YufengMonitorLiveActivity` 实时活动扩展），不包含 `App Groups` 或 `Push Notifications` 权限，完全符合免费 Apple ID 限额。

## 一、用 GitHub Actions 免费编出 `.ipa` 安装包

1. 登录 GitHub，新建一个仓库（公开或私有均可，私有仓库每月也有免费额度，公开仓库免费无限）。
2. 把本目录 `YufengMonitor` 里的全部文件（包含隐藏目录 `.github/workflows/build-ipa.yml`）推送到仓库根目录的 `main` 分支：
   ```powershell
   cd YufengMonitor
   git init -b main
   git add .
   git commit -m "init YufengMonitor"
   git remote add origin https://github.com/<你的用户名>/<仓库名>.git
   git push -u origin main
   ```
3. 打开 GitHub 仓库的 **Actions** 标签页，等待 `Build YufengMonitor Unsigned IPA` 工作流跑绿（约 3–5 分钟）：
   - 自动运行 `YufengProtocolSpecTests` 协议单元测试。
   - 自动检查无免费账号禁用权限项（无 `.entitlements`）。
   - 自动编译 Release 版本并打包 `YufengMonitor-unsigned.ipa`。
4. 点击完成的构建记录，在底部 **Artifacts** 下载 `YufengMonitor-unsigned-ipa.zip`，解压得到 `YufengMonitor-unsigned.ipa`。

## 二、免费安装到 iPhone（二选一）

### 方式 A：Windows `Sideloadly`（最省事，推荐）

适合平时电脑和手机连同一个家里 Wi-Fi，**只占 2 个 App ID**，开启 Wi-Fi 自动续签后基本无感。

1. 在 Windows 安装苹果官方 iTunes（非微软商店版）与 iCloud，再安装免费工具 [Sideloadly](https://sideloadly.io/)。
2. 用数据线连接 iPhone 到电脑并在手机上点「信任此电脑」。
3. 打开 Sideloadly，把 `YufengMonitor-unsigned.ipa` 拖进去，填入你的普通 Apple ID。
4. 展开 **Advanced Options**，确认 **Remove limitation on supported devices** 不勾选、保留默认重签插件即可，勾选 **Wi-Fi Refresh / Auto Refresh**，点击 **Start** 安装。
5. 首次安装后在 iPhone 上信任开发者证书：
   - `设置 → 通用 → VPN与设备管理 → 开发者 App → 信任`。
   - 开启实时活动权限：`设置 → 誉风监控 → 实时活动` 打开；允许蓝牙权限。
6. 之后每 7 天只要电脑开着 Sideloadly 且手机在同一 Wi-Fi 下，会自动后台续签。

### 方式 B：手机端 `SideStore`（脱离电脑，满 3 个 App ID）

由于免费账号限制同时激活最多 3 个 App ID，`SideStore` 自身占 1 个 + 本 App 主程序 1 个 + 灵动岛扩展 1 个 = 刚好 3 个（若还装了其他自签 App 请优先选方式 A）。

1. 按 SideStore 官方教程先在手机装好 SideStore 与配对文件。
2. 把 `YufengMonitor-unsigned.ipa` 传到 iPhone「文件」App，分享到 SideStore 安装。
3. 每 7 天内在手机连接 Wi-Fi 打开 WireGuard / StosVPN，在 SideStore 里点一下刷新即可续签。

## 三、首次使用与快捷指令设置

1. 靠近通电电动车，打开 **誉风监控**，点击顶部「点击绑定誉风风扇」，选择 `YuF` 开头的设备完成首次绑定（绑定后会自动快速读取一次并断开）。
2. 日常两种用法：
   - **平时看一眼**：打开 App 点右下角刷新图标或「快速读取」，拿到温度转速后立即断开蓝牙，随时切去微信「誉风助手」调参不打架。
   - **骑行实时看**：点击「开启骑行灵动岛」（还没到车旁也可以提前点，卡片会显示“等待靠近”，靠近通电后自动后台连上并跳动温度与转速）。
3. 可在 iPhone「快捷指令」App 中搜索 **誉风监控**，把「开启誉风骑行监控」添加到桌面图标、锁屏按钮或操作按钮，上车前一键拉起。

## 四、iPhone 实车验收清单

1. **安装与权限**：用免费 Apple ID 成功签装，无 App Groups / 签名冲突报错；蓝牙与实时活动权限正常弹出。
2. **数值核对**：靠近通电电动车开启监控，锁屏与灵动岛自动连接并刷新温度、风速百分比、3 路转速和模式，与微信「誉风助手」数值一致。
3. **断连与自动释放**：熄火或远离车辆后，状态切为「已断开」且时间变为橙色；超过 180 秒自动结束灵动岛并释放连接；180 秒内重新靠近可自动恢复。
4. **与微信共存**：在 App 内或长按灵动岛点击「断开」后，立刻打开微信「誉风助手」能正常连接并调参，无蓝牙占用冲突。
