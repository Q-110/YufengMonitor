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

1. 靠近通电电动车，打开 **誉风监控**，点击顶部左侧设备入口，选择 `YuF` 开头的设备完成首次绑定（绑定后立刻进入常驻自动连接并自动开启灵动岛）。
2. 日常使用方式：
   - **平时自动连与灵动岛**：只要打开 App 且未释放蓝牙，灵动岛会自动开启并在后台随车辆靠近自动回连刷新；若灵动岛达到系统 8 小时上限，重新打开 App 自动补起。
   - **单页切换模式与调参**：首页温度表盘上方为单行 4 格模式栏（静音、均衡、暴力、自定义）。App 会自动记忆你的自定义温控参数：在其他模式下单击「自定义」直接一键切回，已在自定义下再单击（或任意模式下长按）弹出自定义参数编辑页；弹窗内支持点击温度或初始输出数字直接用数字键盘输入，同时保留 `-` / `+` 微调。点击右上角 `⋯` 菜单可执行一键关停/恢复设置、修改名称与设置密码。
   - **释放蓝牙**：如需临时切换回微信「誉风助手」或收起灵动岛，可在首页右上角 `⋯` 菜单中点击「断开蓝牙」；点「重新连接」即可恢复自动连并重新亮起灵动岛。
3. 可在 iPhone「快捷指令」App 中搜索 **誉风监控**，使用「释放誉风蓝牙」「连接誉风蓝牙」添加到桌面或操作按钮。

## 四、iPhone 实车验收清单

1. **安装与权限**：用免费 Apple ID 成功签装，无 App Groups / 签名冲突报错；蓝牙与实时活动权限正常弹出。
2. **单页主控与自动灵动岛**：打开 App 自动亮起灵动岛，首页自上而下依次为设备栏、单行 4 格模式栏、对称 2+1 表盘指标（风速%、峰值转速、初始输出%）、双风扇与阈值，无转把模式、时序方向及底部冗余按钮。
3. **长时断连后自动回连**：车辆熄火或远离超过 5 分钟后再次通电靠近，无需点击任何按钮，后台自动回连并恢复刷新。
4. **首页切档与自定义记忆调参**：单击静音/均衡/暴力立即切档；保存或读取过自定义参数后，切去预设再单击「自定义」直接一键切回，已在自定义时再点（或任意模式下长按）弹出编辑页，弹窗内点击数字可直接键盘输入并应用生效。
5. **右上角菜单管理**：点击右上角 `⋯` 菜单可正常触发一键关停/恢复、改名、设密及断开/重连蓝牙，设备锁定时自动弹解锁框并在解锁后继续执行。
