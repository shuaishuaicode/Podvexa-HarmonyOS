# Podvexa · HarmonyOS AirPods 伴侣

Podvexa 是一个原生 HarmonyOS（ArkTS / ArkUI）蓝牙耳机管理应用：显示 AirPods 电量与充电状态，连接时弹出电量卡片，提供桌面小组件、11 款弹窗皮肤和部分耳机设置。

> 第三方应用，与 Apple Inc. 无关联，也未获其认可或授权。AirPods、AirPods Pro 等是 Apple Inc. 的商标。

![Podvexa 首页](screenshots/01-home.png)

## 功能

- 显示左耳、右耳、充电盒电量与充电状态
- 耳机连接后自动弹出电量卡片；内置 11 款主题皮肤
- 2×2 / 2×4 桌面小组件
- 首页公告与公告详情
- 可选的账号登录、隐私同意与账号注销申请入口
- 在耳机和系统支持的范围内，提供降噪 / 通透、入耳检测、麦克风、按压操作等耳机设置

iOS 专属功能、跨应用悬浮窗，以及个别依赖 Apple 私有协议的功能不在本仓库范围内。

## 界面截图

以下截图来自应用实际界面；部分截图来自模拟器，电量数字仅用于展示。

### 首页、设备发现与设置

| 首页 | 设备发现 | 已连接状态 | 设置 |
| --- | --- | --- | --- |
| ![首页](screenshots/01-home.png) | ![设备发现](screenshots/features/device-discovery.jpg) | ![已连接状态](screenshots/features/connected-home.jpg) | ![设置](screenshots/features/settings.jpg) |

### 连接弹窗与 11 款皮肤

| 连接弹窗预览 | 连接后自动弹出 | 型号与电量卡片 |
| --- | --- | --- |
| ![连接弹窗预览](screenshots/features/popup-preview.jpg) | ![连接后自动弹出](screenshots/features/popup-auto-connect.jpg) | ![型号与电量卡片](screenshots/features/popup-model-artwork.jpg) |

| 皮肤列表 | 11 款皮肤总览 |
| --- | --- |
| ![皮肤列表](screenshots/features/skins-gallery.jpg) | ![11 款皮肤总览](screenshots/features/skins-overview.png) |

### 桌面小组件与首页公告

| 桌面小组件 | 添加小组件 | 小组件配置 | 充电盒电量 |
| --- | --- | --- | --- |
| ![桌面小组件](screenshots/features/widget-home.jpg) | ![添加小组件](screenshots/features/widget-added.jpg) | ![小组件配置](screenshots/features/widget-config.jpg) | ![充电盒电量](screenshots/features/widget-battery.jpg) |

| 首页公告 | 公告详情 |
| --- | --- |
| ![首页公告](screenshots/features/notice-home.jpg) | ![公告详情](screenshots/features/notice-detail.jpg) |

### 账号与隐私

| 登录 | 注册 | 未登录时的设备页提示 |
| --- | --- | --- |
| ![登录](screenshots/features/login.jpg) | ![注册](screenshots/features/register.jpg) | ![未登录时的设备页提示](screenshots/features/login-gate.jpg) |

| 首次启动隐私同意 | 系统权限说明 | 隐私政策 |
| --- | --- | --- |
| ![首次启动隐私同意](screenshots/features/consent.jpg) | ![系统权限说明](screenshots/features/permission.jpg) | ![隐私政策](screenshots/features/privacy-policy.jpg) |

### 桌面弹窗模式

需要配合华为智慧生活的蓝牙连接自动化使用。

| 桌面弹窗 | 弹窗设置 |
| --- | --- |
| ![桌面弹窗](screenshots/features/desktop-popup-home.jpg) | ![弹窗设置](screenshots/features/desktop-popup-settings.jpg) |

## 项目结构

| 路径 | 内容 |
| --- | --- |
| `Application/` | HarmonyOS 工程（DevEco Studio 打开此目录） |
| `tests/` | Node 协议 / 状态机测试与 fixture |
| `scripts/` | 构建、资源迁移和截图辅助脚本 |
| `CloudProgram/` | 历史云开发示例；耳机核心功能不依赖云开发 |
| `screenshots/` | README 展示截图 |
| `THIRD_PARTY_NOTICES.md` | 第三方来源与许可证说明 |

## 构建

需要 DevEco Studio 和对应的 HarmonyOS SDK。工程 `compatibleSdkVersion` 为 `6.1.1(24)`，`targetSdkVersion` 为 `26.0.1`。

```sh
# 在 Application 中通过 DevEco Studio / ohpm 恢复依赖并配置自己的签名。
# 然后可在仓库根目录运行：
./scripts/build.sh
```

脚本默认使用 macOS 上 `/Applications/DevEco-Studio.app` 的 SDK 和 JBR，也可以通过 `DEVECO_SDK_HOME`、`JAVA_HOME` 指定自己的路径。构建产物位于 `Application/entry/build/default/outputs/default/`。

**本仓库不包含任何签名证书、私钥或密码。** 真机安装前，请在 DevEco Studio 中用自己的调试或发布证书完成签名。

## 测试

```sh
cd CloudProgram && npm ci && cd ..
node tests/run.cjs
node tests/accounts.cjs
node tests/popups.cjs
```

Node 测试转译并运行实际的 `.ets` 协议和服务代码，系统蓝牙 / 网络 API 在测试中使用 mock。测试通过不等于已在真实耳机和所有 HarmonyOS 机型上完成验证。

## 当前验证范围

- 已在本机鸿蒙模拟器完成界面与权限检查，并构建 HarmonyOS HAP。
- 协议、状态机、账号与隐私共 100+ 项 Node 测试覆盖。
- **没有完成所有 AirPods 型号和所有 HarmonyOS 机型的真机联调。** 部分 HarmonyOS 7 机型对 AirPods 固定 PSM 的 L2CAP 协商有限制，可能无法使用降噪 / 通透等控制；电量、连接弹窗和桌面小组件不受影响。
- 首次使用需阅读并同意《用户协议》和《隐私政策》。被拒绝的权限只影响对应功能。

## 数据与账号

首页电量与公告可匿名查看；设备管理和部分设置需要登录可选的 Podvexa 账号。应用只调用 `AccountConfig.ets` 中声明的 HTTPS 服务地址，不包含第三方广告 SDK。使用的权限及隐私数据说明见应用内的隐私政策，接入自己的服务时请替换为你的合规文本和服务地址。

本仓库不提供生产环境的后端服务、AppSecret、短信配置、用户数据或运营配置。

## 参考与许可证

本项目基于以下 GPLv3 开源项目的协议实现和 UI 思路进行 HarmonyOS 移植。原项目的版权归各自作者所有，完整说明见 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)。

- [CAPod](https://github.com/d4rken-org/capod)
- [LibrePods](https://github.com/kavishdevar/librepods)

本项目以 **GPL-3.0-or-later** 发布，许可证全文见 [LICENSE](LICENSE)。贡献者提交代码即表示同意按该许可证发布。
