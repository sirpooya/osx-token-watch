<div align="center">

<img src="images/app-icon.png" width="128" alt="TokenWatch">

# TokenWatch

[![Version](https://img.shields.io/badge/version-2.1.0-blue?style=flat-square)](https://github.com/sirpooya/osx-token-watch/releases/latest)
[![macOS](https://img.shields.io/badge/macOS-13%2B-black?style=flat-square)](https://www.apple.com/macos/)
[![License](https://img.shields.io/badge/license-MIT-green?style=flat-square)](../LICENSE)

在 Mac 菜单栏查看 AI 编程工具的 token 用量。

**[网站](https://sirpooya.github.io/osx-token-watch/index.zh-cn.html)**

[English](../README.md) | [日本語](README.ja.md) | 简体中文 | [繁體中文](README.zh-TW.md) | [한국어](README.ko.md) | [Français](README.fr.md) | [Deutsch](README.de.md)

<img src="images/panel-mono.png" width="560" alt="菜单栏中的 TokenWatch 和详情面板">

</div>

## 功能

- **所有限制**：5 小时、每周、各模型每周和额外用量。每种限制都有自己的形状和颜色。
- **Claude 与 Codex 同时查看**：数据直接来自服务本身，因此网页和手机的用量也包含在内。多个账户会按你喜欢的顺序并排显示，也可以不退出登录就关闭。
- **也支持 Cursor、Gemini 和 GitHub Copilot**：打开后，它们的限制会与其他限制一起显示，使用各工具在 Mac 上已有的登录。Cursor 和 Copilot 也可以通过浏览器登录。
- **无需配置**：直接使用 Mac 上已有的 Claude Code 和 Codex 登录，也可以用浏览器登录。
- **洞察**：按项目、分支、模型和工作类型细分用量，并列出最贵的会话和浪费。数据读取自您 Mac 上的日志。
- **费用与缓存**：今天、昨天和最近 30 天按 API 价格折算的费用（Claude 和 Codex 可一起看，也可只看一个），以及哪些会话现在继续还很便宜。
- **实时**：查看哪些会话正在运行、哪一个在等您，以及 Claude 或 Codex 是否变慢或无法使用。
- **小组件与分享图片**：在桌面上查看用量，或做成图片来分享。
- **随心定制**：三种主题，圆环、数字或进度条，标准、紧凑或详细列表，显示哪些限制都由您决定。支持 7 种语言。
- **隐私**：所有数据只保存在您的 Mac 上，登录信息存放在 Keychain 中。没有任何跟踪。

## 安装

从 [Releases](https://github.com/sirpooya/osx-token-watch/releases/latest) 下载 DMG，把应用拖到“应用程序”。应用未经 Apple 公证，首次启动会被 macOS 阻止：请打开“系统设置”>“隐私与安全性”，选择“仍要打开”。

也可以用 Xcode 26 构建：

```bash
git clone https://github.com/sirpooya/osx-token-watch.git
cd osx-token-watch
xcodebuild -scheme TokenWatch -configuration Release -derivedDataPath build CODE_SIGN_IDENTITY="-" build
open build/Build/Products/Release/TokenWatch.app
```

支持 macOS 13 或更高版本，Intel 和 Apple Silicon。

独立项目，与 Anthropic、OpenAI、Cursor、Google 和 GitHub 无关。

[问题反馈](https://github.com/sirpooya/osx-token-watch/issues) | [参与贡献](../CONTRIBUTING.md) | [在 Ko-fi 上支持](https://ko-fi.com/pooya)
