<div align="center">

<img src="docs/images/app-icon.png" width="128" alt="TokenWatch">

# TokenWatch

[![Version](https://img.shields.io/badge/version-2.1.0-blue?style=flat-square)](https://github.com/sirpooya/osx-token-watch/releases/latest)
[![macOS](https://img.shields.io/badge/macOS-13%2B-black?style=flat-square)](https://www.apple.com/macos/)
[![License](https://img.shields.io/badge/license-MIT-green?style=flat-square)](LICENSE)

Token usage of your AI coding tools, in the Mac menu bar.

**[Website](https://sirpooya.github.io/osx-token-watch/)**

English | [日本語](docs/README.ja.md) | [简体中文](docs/README.zh-CN.md) | [繁體中文](docs/README.zh-TW.md) | [한국어](docs/README.ko.md) | [Français](docs/README.fr.md) | [Deutsch](docs/README.de.md)

<img src="docs/images/panel-mono.png" width="560" alt="TokenWatch in the menu bar, with the details panel open">

</div>

## Features

- **Every limit**: 5-hour, weekly, weekly per model and extra usage. Each has its own shape and color.
- **Claude and Codex together**: The figures come from the services themselves, so web and mobile usage counts too. Several accounts show side by side, in the order you like, and any can be switched off without logging out.
- **Cursor, Gemini and GitHub Copilot too**: Switch them on and their limits join the others, with the login each tool already has on your Mac, or for Cursor and Copilot one from the browser.
- **No setup**: Uses the Claude Code and Codex logins already on your Mac, or sign in with the browser.
- **Insights**: Usage by project, branch, model and kind of work, with your most expensive sessions and waste. Read from the logs on your own Mac.
- **Cost and cache**: What today, yesterday and the last 30 days would cost at API prices, for Claude and Codex together or just one, and which sessions are still cheap to continue.
- **Live**: See which sessions are working and which one waits for you, and whether Claude or Codex is slow or down.
- **Widgets and share card**: Your usage on the desktop, or as a picture to post.
- **Make it yours**: Three themes, rings, numbers or bars, a standard, compact or detailed list, and only the limits you pick. In 7 languages.
- **Private**: All data stays on your Mac and logins are kept in the Keychain. No tracking.

## Install

Download the DMG from [Releases](https://github.com/sirpooya/osx-token-watch/releases/latest) and drag the app to Applications. It is not notarized by Apple, so macOS blocks the first launch: open System Settings > Privacy & Security and choose Open Anyway.

Or build it with Xcode 26:

```bash
git clone https://github.com/sirpooya/osx-token-watch.git
cd osx-token-watch
xcodebuild -scheme TokenWatch -configuration Release -derivedDataPath build CODE_SIGN_IDENTITY="-" build
open build/Build/Products/Release/TokenWatch.app
```

Runs on macOS 13 or later, Intel and Apple Silicon.

An independent project, not affiliated with Anthropic, OpenAI, Cursor, Google or GitHub.

[Issues](https://github.com/sirpooya/osx-token-watch/issues) | [Contributing](CONTRIBUTING.md) | [Support on Ko-fi](https://ko-fi.com/pooya)
