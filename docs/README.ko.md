<div align="center">

<img src="images/app-icon.png" width="128" alt="TokenWatch">

# TokenWatch

[![Version](https://img.shields.io/badge/version-2.1.0-blue?style=flat-square)](https://github.com/sirpooya/osx-token-watch/releases/latest)
[![macOS](https://img.shields.io/badge/macOS-13%2B-black?style=flat-square)](https://www.apple.com/macos/)
[![License](https://img.shields.io/badge/license-MIT-green?style=flat-square)](../LICENSE)

AI 코딩 도구의 토큰 사용량을 Mac 메뉴 막대에서.

**[웹사이트](https://sirpooya.github.io/osx-token-watch/index.ko.html)**

[English](../README.md) | [日本語](README.ja.md) | [简体中文](README.zh-CN.md) | [繁體中文](README.zh-TW.md) | 한국어 | [Français](README.fr.md) | [Deutsch](README.de.md)

<img src="images/panel-mono.png" width="560" alt="메뉴 막대의 TokenWatch와 세부 정보 패널">

</div>

## 기능

- **모든 제한**: 5시간, 주간, 모델별 주간, 추가 사용량. 저마다 모양과 색이 다릅니다.
- **Claude와 Codex를 함께**: 수치를 서비스에서 직접 가져오므로 웹과 모바일 사용량도 포함됩니다. 여러 계정도 원하는 순서로 나란히 표시되고, 로그아웃하지 않고도 끌 수 있습니다.
- **Cursor, Gemini, GitHub Copilot도 지원**: 켜면 각 도구가 Mac에서 이미 사용 중인 로그인으로 제한을 함께 표시합니다. Cursor와 Copilot은 브라우저로도 로그인할 수 있습니다.
- **설정 불필요**: Mac에 있는 Claude Code와 Codex 로그인을 그대로 사용합니다. 브라우저로 로그인할 수도 있습니다.
- **분석**: 프로젝트, 브랜치, 모델, 작업 종류별 사용량과 비용이 큰 세션, 낭비를 볼 수 있습니다. 내 Mac의 로그에서 읽습니다.
- **비용과 캐시**: 오늘, 어제, 최근 30일을 API 가격으로 환산한 비용(Claude와 Codex 함께 또는 하나만)과 아직 저렴하게 이어 갈 수 있는 세션을 보여 줍니다.
- **실시간**: 어떤 세션이 작업 중이고 어떤 세션이 나를 기다리는지, Claude나 Codex가 느리거나 중단됐는지 보여 줍니다.
- **위젯과 이미지 공유**: 사용량을 데스크탑에서 보거나 이미지로 공유합니다.
- **내 취향대로**: 세 가지 테마, 링, 숫자 또는 막대, 표준·간단히·자세히 목록, 표시할 제한을 직접 고릅니다. 7개 언어 지원.
- **프라이버시**: 모든 데이터는 내 Mac에만 저장되고 로그인 정보는 Keychain에 보관됩니다. 추적은 없습니다.

## 설치

[Releases](https://github.com/sirpooya/osx-token-watch/releases/latest)에서 DMG를 내려받아 앱을 응용 프로그램으로 드래그하세요. Apple 공증을 받지 않아 처음 실행할 때 macOS가 차단합니다. 시스템 설정 > 개인정보 보호 및 보안에서 '그래도 열기'를 선택하세요.

Xcode 26으로 직접 빌드할 수도 있습니다:

```bash
git clone https://github.com/sirpooya/osx-token-watch.git
cd osx-token-watch
xcodebuild -scheme TokenWatch -configuration Release -derivedDataPath build CODE_SIGN_IDENTITY="-" build
open build/Build/Products/Release/TokenWatch.app
```

macOS 13 이상, Intel 및 Apple Silicon 지원.

독립 프로젝트이며 Anthropic, OpenAI, Cursor, Google, GitHub와 관련이 없습니다.

[문제 신고](https://github.com/sirpooya/osx-token-watch/issues) | [기여하기](../CONTRIBUTING.md) | [Ko-fi로 후원](https://ko-fi.com/pooya)
