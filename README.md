# MT760Control

Rapoo MT760 的原生 macOS 配置工具，支持 2.4G 接收器和有线 USB。双连接时优先使用有线接口。需要 macOS 14 或更新版本。

```sh
swift test
swift run MT760Control --probe
./scripts/build-app.sh
```

`--probe` 读取固件、回报率、DPI 和 11 个按键映射。运行后输出报告并退出。构建脚本生成并签名 `dist/MT760Control.app`，可在访达中双击打开。

如果 macOS 拒绝打开控制接口或无法读取实时电量和 DPI，请在「系统设置 → 隐私与安全性 → 输入监控」中允许 MT760Control。通过命令行探测时，需允许启动命令的应用。

2.4G 接收器的配置通道使用 Report `0xBA`。发送 Output Report 时缓冲区含报告 ID，共 32 字节。通过 IOKit 同步读取 Input Report 时，返回数据从 ACK 开始，EEPROM 数据从偏移 4 开始。
