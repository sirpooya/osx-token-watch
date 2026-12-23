# Release Notes

面向用户的发布说明。发版时 CI 提取**当前版本段落**（`## [X.Y.Z]` 到下一个 `## [` 之间），
同时用于两处：

- **Sparkle 应用内更新弹窗**（注入 `appcast.xml` 的 `<description>`）
- **GitHub Release 正文**（拼接 `.github/RELEASE_TEMPLATE.md` 的固定段落）

因此这里**只写用户可感知的现象**：口语化、去技术词，可在条目末尾致谢
`(thanks @author, #N)`。完整技术变更（含内部重构、CI、安全加固）记录在
[CHANGELOG.md](./CHANGELOG.md)，那份不进 Sparkle。

> 版本号权威源仍是 CHANGELOG.md（与 Xcode `MARKETING_VERSION` 校验一致）。
> 发版时本文件必须有对应的 `## [X.Y.Z]` 段落，否则 Sparkle / Release 正文会为空。

## [Unreleased]

### Added
- **Copy login link**: A third way under Add Account. It copies the link instead of opening your default browser, so an account you use in another browser is one paste away. No window opens and nothing has to stay open: the account joins the list by itself
- **More accounts of Cursor and GitHub Copilot**: Sign in with the browser, beside the login the tool already has on your Mac. Each account has its own limits in the panel and the menu bar

### Changed
- **Browser login without a window**: Only the browser opens. The app waits in the background for up to 15 minutes, and the page in the browser says how the login really went

## [2.1.0] - 2026-12-24

### Added
- **Cursor, Gemini and GitHub Copilot**: Their limits in the panel and the menu bar, beside Claude and Codex. Each uses the login its own tool already has on your Mac and is off until you switch it on
- **List Style**: A menu instead of the Compact List switch, with a new Detailed style: a card per account, how much is used, when it resets, and whether it lasts until then. Change it in the settings and the panel opens for a few seconds to show it
- **Bars**: A new menu bar style with up to three small bars per account, on top of each other, with the time marker if you use it
- **Stacked Numbers**: Up to three numbers on top of each other, in smaller text only when there are three
- **Service Status**: A red warning sign pops up beside the menu bar rings when Claude or Codex is down. The panel also says when one is slow. Can be turned off
- **Live Sessions**: Every open Claude Code and Codex session, in a Sessions tab of the panel: working, idle or waiting for you, with an orange dot on the tab when one needs you. Click one to go to its window. Can be turned off
- **Desktop Widgets**: Eight of them, in light and dark mode: one limit, all limits, an account switcher, cost, cost history, the pace of one or two limits, and token activity (macOS 14 or later)
- **Usage tab**: What today, yesterday and the last 30 days cost, for Claude and Codex and per model, right in the panel. A menu shows both together, only Claude or only Codex. Can be turned off
- **Cache**: Which sessions are still warm and until when, and how much a cold one has to read again
- **Welcome window**: Finds the logins your coding tools have on this Mac and lets you choose which to track
- **Share as Image**: A picture of your usage to copy or save, without project names

### Changed
- **New icon**: A gauge, in the menu bar too
- **Claude Limits**: How full your limits got is now a card in Insights, with a bar per day or hour, also for the weekly limits of single models. It replaces the History tab
- **Accounts page**: Claude, Codex and the others each have their own page: switch it off without logging out, add or remove accounts, see when it was last updated, and choose which limits to show
- **Your own order**: The Accounts page keeps active and inactive accounts apart, and the active ones can be dragged. The panel, the menu bar and the widgets follow that order
- **Settings tabs**: The selection slides to the tab you click, and nothing moves while you only point at them
- **Opening the app again opens the panel**: Handy when the menu bar icon is hidden

### Fixed
- **Segmented controls**: The gap around the selected segment is the same above and below
- **Keychain prompts**: Renewing the Claude Code login no longer asks for the Keychain password either

## [2.0.0] - 2026-12-23

### Added
- **Insights**: See where your usage went, by project, branch, model and kind of work, with your most expensive sessions, how the work went, and what was wasted. Read from the Claude Code and Codex logs on your own Mac
- **All accounts at once**: Every Claude and Codex account shows side by side in the menu bar and the panel, with its plan and team. No more switching
- **Codex login from this Mac**: The app can use the login Codex already has, no browser needed
- **Menu Bar Style**: Progress rings, percentages, or stacked percentages
- **Compact List**: One line per limit in the panel
- **Token Activity**: A year of your work, one square per day

### Changed
- **Simpler settings**: One Accounts page, a live menu bar preview, and three themes: Mono, Colorful and Usage
- **Claude and Codex in one panel**: Codex now sits under Claude in a single column
- **Adaptive refresh**: Every 3 minutes while you use Claude Code or Codex, slowing to 15 when idle, or only when you ask

### Removed
- **Diagnostics page**: It reported failures for logins that worked

### Fixed
- **Missing countdowns**: The time left on Claude limits no longer shows a dash
- **"Couldn't refresh" notices**: The app asks less often, so it runs into the service's own limit far less
- **Keychain prompts**: The password prompt no longer appears on every refresh
- **Empty Codex rows**: Limits your Codex plan does not have are no longer listed
- **Accounts in the same team**: Two people in one team no longer replace each other
