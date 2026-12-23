<div align="center">

<img src="images/app-icon.png" width="128" alt="TokenWatch">

# TokenWatch

[![Version](https://img.shields.io/badge/version-2.1.0-blue?style=flat-square)](https://github.com/sirpooya/osx-token-watch/releases/latest)
[![macOS](https://img.shields.io/badge/macOS-13%2B-black?style=flat-square)](https://www.apple.com/macos/)
[![License](https://img.shields.io/badge/license-MIT-green?style=flat-square)](../LICENSE)

AI コーディングツールのトークン使用量を、Mac のメニューバーで。

**[ウェブサイト](https://sirpooya.github.io/osx-token-watch/index.ja.html)**

[English](../README.md) | 日本語 | [简体中文](README.zh-CN.md) | [繁體中文](README.zh-TW.md) | [한국어](README.ko.md) | [Français](README.fr.md) | [Deutsch](README.de.md)

<img src="images/panel-mono.png" width="560" alt="メニューバーの TokenWatch と詳細パネル">

</div>

## 機能

- **すべての制限**：5時間、週間、モデル別の週間、追加使用量。それぞれ形と色が違います。
- **Claude と Codex をまとめて**：数値はサービスから直接取得するため、Web やモバイルの使用量も含まれます。複数のアカウントも好きな順番で並べて表示でき、ログアウトせずにオフにもできます。
- **Cursor、Gemini、GitHub Copilot にも対応**：オンにすると、各ツールが Mac ですでに使っているログインで制限を並べて表示します。Cursor と Copilot はブラウザからもログインできます。
- **設定不要**：Mac にある Claude Code と Codex のログインをそのまま使います。ブラウザでのログインもできます。
- **分析**：プロジェクト、ブランチ、モデル、作業の種類ごとの使用量、高額なセッションや無駄を確認できます。Mac 内のログから読み取ります。
- **コストとキャッシュ**：今日、昨日、過去30日間を API 料金に換算した金額（Claude と Codex の合計でも片方だけでも）と、まだ安く続けられるセッションがわかります。
- **リアルタイム**：作業中のセッションと確認待ちのセッション、Claude や Codex の遅延や停止がわかります。
- **ウィジェットと画像共有**：使用量をデスクトップに表示したり、画像にして共有したりできます。
- **好みに合わせて**：3種類のテーマ、リング、数字、バー、リストのスタイル（標準、コンパクト、詳細）、どの制限を表示するかを選べます。7言語対応。
- **プライバシー**：データはすべて Mac の中だけに保存され、ログイン情報は Keychain で保管されます。トラッキングはありません。

## インストール

[Releases](https://github.com/sirpooya/osx-token-watch/releases/latest) から DMG をダウンロードし、アプリを「アプリケーション」にドラッグします。Apple の公証を受けていないため、初回起動は macOS にブロックされます。「システム設定」>「プライバシーとセキュリティ」で「このまま開く」を選んでください。

Xcode 26 でビルドすることもできます：

```bash
git clone https://github.com/sirpooya/osx-token-watch.git
cd osx-token-watch
xcodebuild -scheme TokenWatch -configuration Release -derivedDataPath build CODE_SIGN_IDENTITY="-" build
open build/Build/Products/Release/TokenWatch.app
```

macOS 13 以降、Intel と Apple Silicon に対応。

独立したプロジェクトであり、Anthropic、OpenAI、Cursor、Google、GitHub とは関係ありません。

[問題報告](https://github.com/sirpooya/osx-token-watch/issues) | [コントリビュート](../CONTRIBUTING.md) | [Ko-fi で支援](https://ko-fi.com/pooya)
