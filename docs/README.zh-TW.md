<div align="center">

<img src="images/app-icon.png" width="128" alt="TokenWatch">

# TokenWatch

[![Version](https://img.shields.io/badge/version-2.1.0-blue?style=flat-square)](https://github.com/sirpooya/osx-token-watch/releases/latest)
[![macOS](https://img.shields.io/badge/macOS-13%2B-black?style=flat-square)](https://www.apple.com/macos/)
[![License](https://img.shields.io/badge/license-MIT-green?style=flat-square)](../LICENSE)

在 Mac 選單列查看 AI 程式開發工具的 token 用量。

**[網站](https://sirpooya.github.io/osx-token-watch/index.zh-tw.html)**

[English](../README.md) | [日本語](README.ja.md) | [简体中文](README.zh-CN.md) | 繁體中文 | [한국어](README.ko.md) | [Français](README.fr.md) | [Deutsch](README.de.md)

<img src="images/panel-mono.png" width="560" alt="選單列中的 TokenWatch 與詳細資訊面板">

</div>

## 功能

- **所有限制**：5 小時、每週、各模型每週和額外用量。每種限制都有自己的形狀和顏色。
- **Claude 與 Codex 同時查看**：數據直接來自服務本身，因此網頁和手機的用量也包含在內。多個帳戶會依你喜歡的順序並排顯示，也可以不登出就關閉。
- **也支援 Cursor、Gemini 和 GitHub Copilot**：開啟後，它們的限制會與其他限制一起顯示，使用各工具在 Mac 上已有的登入。Cursor 和 Copilot 也可以透過瀏覽器登入。
- **無需設定**：直接使用 Mac 上已有的 Claude Code 與 Codex 登入，也可以用瀏覽器登入。
- **洞察**：按專案、分支、模型和工作類型細分用量，並列出最貴的工作階段和浪費。資料讀取自您 Mac 上的記錄檔。
- **費用與快取**：今天、昨天和最近 30 天按 API 價格折算的費用（Claude 與 Codex 可一起看，也可只看一個），以及哪些工作階段現在繼續還很便宜。
- **即時**：查看哪些工作階段正在執行、哪一個在等您，以及 Claude 或 Codex 是否變慢或無法使用。
- **小工具與分享圖片**：在桌面上查看用量，或做成圖片來分享。
- **隨心自訂**：三種主題，圓環、數字或進度條，標準、緊湊或詳細列表，顯示哪些限制都由您決定。支援 7 種語言。
- **隱私**：所有資料只儲存在您的 Mac 上，登入資訊存放在 Keychain 中。沒有任何追蹤。

## 安裝

從 [Releases](https://github.com/sirpooya/osx-token-watch/releases/latest) 下載 DMG，把應用程式拖到「應用程式」。它未經 Apple 公證，首次啟動會被 macOS 阻擋：請打開「系統設定」>「隱私權與安全性」，選擇「強制打開」。

也可以用 Xcode 26 建置：

```bash
git clone https://github.com/sirpooya/osx-token-watch.git
cd osx-token-watch
xcodebuild -scheme TokenWatch -configuration Release -derivedDataPath build CODE_SIGN_IDENTITY="-" build
open build/Build/Products/Release/TokenWatch.app
```

支援 macOS 13 或更高版本，Intel 與 Apple Silicon。

獨立專案，與 Anthropic、OpenAI、Cursor、Google 和 GitHub 無關。

[問題回報](https://github.com/sirpooya/osx-token-watch/issues) | [參與貢獻](../CONTRIBUTING.md) | [在 Ko-fi 上支持](https://ko-fi.com/pooya)
