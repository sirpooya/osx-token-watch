<div align="center">

<img src="images/app-icon.png" width="128" alt="TokenWatch">

# TokenWatch

[![Version](https://img.shields.io/badge/version-2.1.0-blue?style=flat-square)](https://github.com/sirpooya/osx-token-watch/releases/latest)
[![macOS](https://img.shields.io/badge/macOS-13%2B-black?style=flat-square)](https://www.apple.com/macos/)
[![License](https://img.shields.io/badge/license-MIT-green?style=flat-square)](../LICENSE)

Token-Nutzung deiner KI-Coding-Tools in der Mac-Menüleiste.

**[Website](https://sirpooya.github.io/osx-token-watch/)**

[English](../README.md) | [日本語](README.ja.md) | [简体中文](README.zh-CN.md) | [繁體中文](README.zh-TW.md) | [한국어](README.ko.md) | [Français](README.fr.md) | Deutsch

<img src="images/panel-mono.png" width="560" alt="TokenWatch in der Menüleiste mit geöffnetem Detailfenster">

</div>

## Funktionen

- **Alle Limits**: 5 Stunden, Woche, Woche pro Modell und zusätzliche Nutzung. Jedes hat eine eigene Form und Farbe.
- **Claude und Codex zusammen**: Die Zahlen kommen direkt von den Diensten, Web und Mobilgeräte zählen also mit. Mehrere Konten stehen nebeneinander, in deiner Reihenfolge, und jedes lässt sich ohne Abmelden ausschalten.
- **Auch Cursor, Gemini und GitHub Copilot**: Einschalten, und ihre Limits stehen neben den anderen, mit der Anmeldung, die jedes Tool auf deinem Mac bereits hat, bei Cursor und Copilot auch über den Browser.
- **Keine Einrichtung**: Nutzt die Claude-Code- und Codex-Anmeldung auf deinem Mac, oder du meldest dich im Browser an.
- **Einblicke**: Nutzung nach Projekt, Branch, Modell und Art der Arbeit, dazu die teuersten Sitzungen und Verschwendung. Gelesen aus den Protokollen auf deinem Mac.
- **Kosten und Cache**: Was heute, gestern und die letzten 30 Tage zu API-Preisen kosten würden, für Claude und Codex zusammen oder einzeln, und welche Sitzungen sich noch günstig fortsetzen lassen.
- **Live**: Welche Sitzungen arbeiten, welche auf dich wartet und ob Claude oder Codex langsam oder ausgefallen ist.
- **Widgets und Bild zum Teilen**: Deine Nutzung auf dem Schreibtisch oder als Bild zum Posten.
- **Nach deinem Geschmack**: Drei Themen, Ringe, Zahlen oder Balken, eine normale, kompakte oder detaillierte Liste, und nur die Limits, die du auswählst. In 7 Sprachen.
- **Privat**: Alle Daten bleiben auf deinem Mac, Anmeldungen liegen im Schlüsselbund. Kein Tracking.

## Installation

Lade das DMG unter [Releases](https://github.com/sirpooya/osx-token-watch/releases/latest) und ziehe die App in den Programme-Ordner. Sie ist nicht von Apple notarisiert, daher blockiert macOS den ersten Start: Öffne Systemeinstellungen > Datenschutz & Sicherheit und wähle Dennoch öffnen.

Oder baue sie mit Xcode 26:

```bash
git clone https://github.com/sirpooya/osx-token-watch.git
cd osx-token-watch
xcodebuild -scheme TokenWatch -configuration Release -derivedDataPath build CODE_SIGN_IDENTITY="-" build
open build/Build/Products/Release/TokenWatch.app
```

Läuft ab macOS 13, auf Intel und Apple Silicon.

Ein unabhängiges Projekt, nicht mit Anthropic, OpenAI, Cursor, Google oder GitHub verbunden.

[Probleme melden](https://github.com/sirpooya/osx-token-watch/issues) | [Mitwirken](../CONTRIBUTING.md) | [Auf Ko-fi unterstützen](https://ko-fi.com/pooya)
