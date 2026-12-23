//
//  BrowserLogin.swift
//  TokenWatch
//

import AppKit
import SwiftUI

/// Signing in with a real browser: its page opens, or its link is copied for another browser, and that is all there is
/// to see. The app waits for the answer in the background, the page says how it went, and the account joins the list.
/// Only GitHub needs a small window, for the code to type on its page.
final class BrowserLogin {
    static let shared = BrowserLogin()

    private var claude: ClaudeOAuthCoordinator?
    private var codex: CodexOAuthCoordinator?
    private var tools: [Tool: ToolLoginCoordinator] = [:]
    private var codeWindow: NSWindow?

    private init() {}

    /// - Parameter copiesLink: puts the link on the clipboard instead of opening the default browser
    /// - Returns: whether there is a page to sign in on. Without one the login has failed already.
    @discardableResult
    func signIn(_ provider: ProviderType, copiesLink: Bool = false, onAccountCreated: ((Account) -> Void)? = nil) -> Bool {
        let isWaiting: Bool
        switch provider {
        case .claude:
            if let claude, claude.isWaiting {
                claude.onAccountCreated = onAccountCreated
                claude.handOut(copiesLink: copiesLink)
                return true
            }
            claude?.cancel()
            let login = ClaudeOAuthCoordinator()
            claude = login
            login.start(copiesLink: copiesLink, onAccountCreated: onAccountCreated)
            isWaiting = login.isWaiting
        case .codex:
            if let codex, codex.isWaiting {
                codex.onAccountCreated = onAccountCreated
                codex.handOut(copiesLink: copiesLink)
                return true
            }
            codex?.cancel()
            let login = CodexOAuthCoordinator()
            codex = login
            login.start(copiesLink: copiesLink, onAccountCreated: onAccountCreated)
            isWaiting = login.isWaiting
        }
        if !isWaiting { NSSound.beep() }
        return isWaiting
    }

    // MARK: - Cursor and GitHub Copilot

    func signIn(_ tool: Tool, copiesLink: Bool = false) {
        if let login = tools[tool], login.handOut(copiesLink: copiesLink) {
            if tool == .copilot { showCode(login) }
            return
        }
        tools[tool]?.cancel()
        let login = ToolLoginCoordinator()
        tools[tool] = login
        login.start(tool, copiesLink: copiesLink) { [weak self, weak login] in
            guard let self, let login else { return }
            switch login.state {
            case .waiting(_, let code):
                if code != nil { showCode(login) }
            case .success:
                guard tool == .copilot else { return }
                let window = codeWindow
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { window?.close() }
            case .failed:
                if tool == .copilot { codeWindow?.close() }
                if !login.hadPage { NSSound.beep() }
            case .starting, .finishing:
                break
            }
        }
    }

    /// Closing it does not end the login: with the code typed it has done its job
    private func showCode(_ login: ToolLoginCoordinator) {
        codeWindow?.close()
        let window = makeCompactWindow(
            title: L.WebLogin.toolWindowTitle(Tool.copilot.displayName), content: ToolCodeView(login: login).capsuleButtons(),
            width: ToolCodeView.size.width, height: ToolCodeView.size.height
        )
        codeWindow = window
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    /// A small fixed size window, not resizable
    func makeCompactWindow<V: View>(title: String, content: V, width: CGFloat, height: CGFloat) -> NSWindow {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: width, height: height),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.contentView = NSHostingView(rootView: content)
        window.title = title
        window.center()
        window.isReleasedWhenClosed = false
        window.level = .floating
        return window
    }
}
