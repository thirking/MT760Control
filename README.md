# MT760Control

<img src="assets/icon-preview.png" alt="MT760Control 应用图标" width="128" height="128">

Rapoo MT760 的原生 macOS 配置工具。当前版本为 `0.2.0`，支持 macOS 14 或更新版本、Apple 芯片和 Intel。

- 在主窗口或菜单栏调整 macOS 的跟踪速度、指针加速开关和滚轮速度。蓝牙直连无需接收器，其他 macOS 鼠标也可使用这些调节项。
- 区分有线 USB、2.4G 无线和蓝牙。蓝牙连接时，即使插着空闲的 2.4G 接收器，也会显示蓝牙状态，并在硬件设置页用浅蓝色提示卡说明如何切换连接。
- 使用 **2.4G 接收器或有线 USB** 调整回报率、DPI 档位和当前档位，同时连接时优先使用有线接口。
- 自定义 11 个按键的映射，包括鼠标按键、键盘快捷键和媒体控制。
- 查看固件版本、实时电量和 DPI，支持恢复出厂设置。

关闭主窗口后，应用留在菜单栏。点击 18 pt 无线鼠标模板图标可打开紧凑的下拉面板，快速调节系统鼠标、打开完整设置或退出。通过 2.4G 或有线 USB 连接时，也可在面板中切换 DPI 档位和回报率。

## 下载安装

1. 前往 [GitHub Releases](https://github.com/thirking/MT760Control/releases/latest)，下载 `.dmg`。可下载同名 `.sha256` 文件，在下载目录运行 `shasum -a 256 -c MT760Control-*-macos.dmg.sha256` 校验。
2. 打开 DMG，将 `MT760Control.app` 拖入「应用程序」。
3. 应用使用临时（ad-hoc）签名。首次可在访达中右键选择「打开」。若系统仍拦截，尝试打开一次后进入「系统设置 → 隐私与安全性」，选择「仍要打开」。确认来源和校验和后，也可运行 `xattr -d com.apple.quarantine /Applications/MT760Control.app`，再打开应用。[Apple 打开应用说明](https://support.apple.com/zh-cn/102445)
4. 在「系统设置 → 隐私与安全性 → 输入监控」中允许 MT760Control，重新打开应用以读取实时电量和 DPI。使用命令行探测时，请授权启动命令的终端应用。[Apple 输入监控说明](https://support.apple.com/zh-cn/guide/mac-help/mchl4cedafb6/mac)

## 开发背景

Rapoo 网页驱动依赖 WebHID 的 `Feature 0x08`，MT760 2.4G 接收器的描述符缺少该报告，导致网页驱动无法连接。本应用使用原生 IOKit 发送 `Output 0xBA`，并读取 `Input 0xBA` 响应。

## 本地构建

使用 Xcode 16.4 或更新版本。默认构建支持 Apple 芯片和 Intel 的通用包，产物位于 `dist/`。

```sh
swift test
./scripts/build-app.sh
./scripts/package-dmg.sh
```

如需仅构建本机架构，可运行 `MT760_ARCH=native ./scripts/package-dmg.sh`。DMG 的文件名和应用版本均取自 `VERSION`。

`./scripts/generate-icon.swift` 使用 Core Graphics 绘制标准 iconset，并通过 `iconutil` 重新生成 `Resources/AppIcon.icns` 和 README 预览。

运行 `swift run MT760Control --probe` 可查看连接状态。使用有线 USB 或 2.4G 连接鼠标时，还可读取固件、回报率、DPI 和按键映射。

## 许可证

[MIT](LICENSE)
