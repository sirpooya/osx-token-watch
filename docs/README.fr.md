<div align="center">

<img src="images/app-icon.png" width="128" alt="TokenWatch">

# TokenWatch

[![Version](https://img.shields.io/badge/version-2.1.0-blue?style=flat-square)](https://github.com/sirpooya/osx-token-watch/releases/latest)
[![macOS](https://img.shields.io/badge/macOS-13%2B-black?style=flat-square)](https://www.apple.com/macos/)
[![License](https://img.shields.io/badge/license-MIT-green?style=flat-square)](../LICENSE)

L'utilisation de tokens de vos outils de code IA, dans la barre des menus du Mac.

**[Site web](https://sirpooya.github.io/osx-token-watch/)**

[English](../README.md) | [日本語](README.ja.md) | [简体中文](README.zh-CN.md) | [繁體中文](README.zh-TW.md) | [한국어](README.ko.md) | Français | [Deutsch](README.de.md)

<img src="images/panel-mono.png" width="560" alt="TokenWatch dans la barre des menus, avec le panneau de détails ouvert">

</div>

## Fonctionnalités

- **Toutes les limites** : 5 heures, semaine, semaine par modèle et utilisation supplémentaire. Chacune a sa forme et sa couleur.
- **Claude et Codex ensemble** : Les chiffres viennent des services eux-mêmes, l'utilisation web et mobile est donc comprise. Plusieurs comptes s'affichent côte à côte, dans l'ordre de votre choix, et chacun se désactive sans se déconnecter.
- **Cursor, Gemini et GitHub Copilot aussi** : Activez-les et leurs limites rejoignent les autres, avec la connexion que chaque outil a déjà sur votre Mac ou, pour Cursor et Copilot, via le navigateur.
- **Aucune configuration** : Utilise les connexions Claude Code et Codex déjà présentes sur votre Mac, ou connectez-vous avec le navigateur.
- **Analyses** : Utilisation par projet, branche, modèle et type de travail, avec vos sessions les plus chères et le gaspillage. Lues dans les journaux de votre Mac.
- **Coût et cache** : Ce qu'aujourd'hui, hier et les 30 derniers jours coûteraient aux tarifs de l'API, pour Claude et Codex ensemble ou séparément, et les sessions encore peu chères à poursuivre.
- **En direct** : Les sessions qui travaillent, celle qui vous attend, et si Claude ou Codex est lent ou en panne.
- **Widgets et image à partager** : Votre utilisation sur le bureau, ou en image à publier.
- **À votre goût** : Trois thèmes, des anneaux, des chiffres ou des barres, une liste standard, compacte ou détaillée, et seulement les limites choisies. En 7 langues.
- **Privé** : Toutes les données restent sur votre Mac et les connexions sont dans le Trousseau. Aucun suivi.

## Installation

Téléchargez le DMG depuis [Releases](https://github.com/sirpooya/osx-token-watch/releases/latest) et glissez l'app dans Applications. Elle n'est pas notariée par Apple, macOS bloque donc le premier lancement : ouvrez Réglages Système > Confidentialité et sécurité et choisissez Ouvrir quand même.

Ou compilez-la avec Xcode 26 :

```bash
git clone https://github.com/sirpooya/osx-token-watch.git
cd osx-token-watch
xcodebuild -scheme TokenWatch -configuration Release -derivedDataPath build CODE_SIGN_IDENTITY="-" build
open build/Build/Products/Release/TokenWatch.app
```

Fonctionne sur macOS 13 ou ultérieur, Intel et Apple Silicon.

Projet indépendant, sans lien avec Anthropic, OpenAI, Cursor, Google ni GitHub.

[Problèmes](https://github.com/sirpooya/osx-token-watch/issues) | [Contribuer](../CONTRIBUTING.md) | [Soutenir sur Ko-fi](https://ko-fi.com/pooya)
