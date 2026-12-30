# AutoClipType

AutoClipType 是一个 macOS 菜单栏工具，用来把本机剪贴板里的文本模拟成逐字键盘输入。它适合 VNC、远程桌面等不支持剪贴板共享或剪贴板同步不可靠的场景。

## 功能

- 菜单栏常驻，不显示 Dock 图标
- 默认全局热键为 Command + Shift + V（⌘⇧V）。如果你习惯在其他应用中用它粘贴纯文本，可以在设置里更换热键
- 等待或输入时，再次按触发热键可停止本次输入
- “按 Esc 停止本次输入”默认开启。仅在等待或输入期间占用单独的 Esc 键，结束后自动释放。可在“触发热键”下关闭
- 字符间延迟可设置为 0 到 5 秒，默认 0.02 秒
- 开始前延迟可设置为 0 到 5 秒，默认 0 秒
- 延迟和热键均可一键恢复默认值
- 自动逐字输入，无需选择模式，不切换系统输入法或键盘布局
- 可打印的 ASCII 字符同时携带美式键盘键码和目标字符，中文、Emoji 等使用 Unicode 事件
- 换行和制表符分别模拟 Enter 和 Tab，可能触发表单提交或焦点切换
- 远程客户端对 Unicode 的支持和远端键盘布局会影响输入结果，建议先用短文本测试
- 重要错误才请求并发送系统通知，例如缺少模拟按键权限或剪贴板没有文本
- 设置页显示模拟按键权限状态，并可跳转系统设置
- 支持用户明确开启的登录后自动启动，默认关闭
- 支持英文和简体中文，默认跟随系统语言
- 支持浅色和深色外观，默认跟随系统主题
- Debug 和 Release 均启用 App Sandbox，使用同一个应用标识 `com.akagiyui.AutoClipType`。

## 隐私

AutoClipType 纯本地运行。它只会在你主动按下热键触发输入时读取当前剪贴板文本，不监听剪贴板变化，不保存剪贴板历史，不上传任何内容，也不需要网络功能。

## 权限

向其他 App 发送模拟按键需要用户授权。AutoClipType 使用 `CGPreflightPostEventAccess()` 和 `CGRequestPostEventAccess()` 检查和申请发送按键的权限，详见 [Apple DTS 对沙盒事件发送的说明](https://developer.apple.com/forums/thread/789896)。

首次使用时，在 AutoClipType 设置中点按“打开系统设置”。即使没有弹出授权提示，也可以在“系统设置 → 隐私与安全性”中手动授权。

- macOS 27.3 及以上版本，在“系统与 App 保护覆盖”中点按“+”，选择 AutoClipType，按需选择允许输入的 App。
- macOS 27.0 至 27.2，在“设备控制和数据访问”中允许 AutoClipType。
- 较早版本，在“辅助功能”中打开 AutoClipType。若未列出，点按“+”添加。

如果系统开关已打开，应用仍提示未授权，请退出并重新打开 AutoClipType。

## 验证

运行以下命令检查应用签名中的沙盒权限、按键事件和取消逻辑。

```sh
xcodebuild test -project AutoClipType.xcodeproj -scheme AutoClipType \
  -destination 'platform=macOS'
```

授权后，在空白文本框中用默认热键输入 `aA|Zz中文🙂`，检查大小写、管道符和末尾字符。远程控制台可先测试 `aA|Zz`。打开“按 Esc 停止本次输入”并增大字符间延迟，确认按 Esc 能中断长文本，下一次输入仍可正常触发。

## 构建与分发

本机已有 Developer ID 签名身份并已在 Xcode 登录项目团队时，运行 `./scripts/notarize-local.sh` 即可提交 Apple 公证并生成已验证的 ZIP。无需连接其他开发机。

签名、公证、打包（zip / DMG / PKG）以及 GitHub Actions 自动发布的完整说明，见 **[docs/NOTARIZATION.md](docs/NOTARIZATION.md)**（面向新人的分步教程）。打 tag 自动出公证包的工作流见 [.github/workflows/release.yml](.github/workflows/release.yml)。
