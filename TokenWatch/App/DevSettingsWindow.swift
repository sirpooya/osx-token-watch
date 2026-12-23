//
//  DevSettingsWindow.swift
//  TokenWatch
//

#if DEBUG
import AppKit
import SwiftUI

/// Settings-only launch for `scripts/dev.sh`: the process shows the settings window and nothing
/// else. No status item, polling, Keychain sync, Sparkle or session ledger, so it runs next to the
/// installed app without disturbing it. It shares the installed app's bundle id on purpose, so the
/// panes show real accounts, history and preferences.
enum DevSettingsWindow {
    private static let mode = ProcessInfo.processInfo.environment["TOKENWATCH_DEV_SETTINGS"]
    static let isEnabled = mode != nil

    /// Last tab shown, so a relaunch lands on the pane being worked on
    static let tabKey = "dev.settingsTab"

    private static var window: NSWindow?
    private static var loginWindows: [NSWindow] = []

    @MainActor static func open() {
        if mode == "login" { return openLogin() }
        if mode == "login-page" { return openLoginPage() }
        let window = SettingsView.makeWindow(
            initialTab: UserDefaults.standard.integer(forKey: tabKey),
            autosaveName: "TokenWatch.DevSettingsWindow"
        )
        window.isReleasedWhenClosed = false
        // Floats over the editor, and is shown without activating, so a relaunch never takes focus
        window.level = .floating
        // This app is rarely the active one, and macOS shows no tooltips then
        window.allowsToolTipsWhenApplicationIsInactive = true
        window.orderFrontRegardless()
        self.window = window

        NotificationCenter.default.addObserver(
            forName: NSWindow.willCloseNotification, object: window, queue: .main
        ) { _ in
            NSApp.terminate(nil)
        }
    }

    /// `scripts/dev.sh --login`: the Codex login window waiting and signed in, side by side. Fixed
    /// states, nothing signs in, and the browser is never opened. Quits when the last window closes.
    @MainActor private static func openLogin() {
        let states: [CodexOAuthCoordinator.LoginState] = [.waitingForBrowser, .success(accountName: "work@example.com")]
        let gap: CGFloat = 20
        let screen = NSScreen.main?.visibleFrame ?? .zero
        for (index, state) in states.enumerated() {
            let window = WebLoginWindowManager.shared.makeCompactWindow(
                title: L.WebLogin.codexWindowTitle,
                content: CodexOAuthLoginView(coordinator: .preview(state)).capsuleButtons(),
                width: 440, height: 300
            )
            let left = screen.midX - window.frame.width - gap / 2
            window.setFrameOrigin(NSPoint(x: left + CGFloat(index) * (window.frame.width + gap), y: window.frame.minY))
            window.orderFrontRegardless()
            loginWindows.append(window)

            NotificationCenter.default.addObserver(
                forName: NSWindow.willCloseNotification, object: window, queue: .main
            ) { _ in
                MainActor.assumeIsolated {
                    loginWindows.removeAll { $0 === window }
                    if loginWindows.isEmpty { NSApp.terminate(nil) }
                }
            }
        }
    }

    /// `scripts/dev.sh --login-page`: only the page the browser ends on. Kept apart from the windows, so
    /// working on those does not open a new browser tab on every build.
    @MainActor private static func openLoginPage() {
        let page = FileManager.default.temporaryDirectory.appendingPathComponent("tokenwatch-signed-in.html")
        if (try? OAuthCallbackServer.responseHTML(success: true).write(to: page, atomically: true, encoding: .utf8)) != nil {
            NSWorkspace.shared.open(page)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { NSApp.terminate(nil) }
    }
}
#endif
