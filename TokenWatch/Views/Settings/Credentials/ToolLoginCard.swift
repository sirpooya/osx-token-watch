//
//  ToolLoginCard.swift
//  TokenWatch
//

import SwiftUI

/// The accounts on the page of Cursor, Gemini or GitHub Copilot: the login its own app has on this Mac, and those added
/// in the browser. Gemini has no login in the browser.
struct ToolLoginCard: View {
    let tool: Tool
    @ObservedObject private var store = ToolsStore.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            CredentialSectionHeader(title: L.SettingsTab.auth, icon: nil) {
                if ToolSignIn.isPossible(with: tool) { addAccountMenu }
            }

            AccountCard {
                if isSignedIn {
                    let sources = store.sources(of: tool)
                    ForEach(sources) { source in
                        if source != sources.first { SettingSectionDivider() }
                        row(source, isOnly: sources.count == 1)
                    }
                } else {
                    Text(L.Tools.notSignedIn)
                        .font(.system(size: 13))
                }
            }

            if !store.hasLogins(tool) {
                Text(L.Tools.hint)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 12)
            }
        }
    }

    private var isSignedIn: Bool {
        store.hasLogins(tool) || store.found.contains(tool) || store.tracked.contains(tool)
    }

    private func row(_ source: ToolSource, isOnly: Bool) -> some View {
        let state = store.states[source]
        let isLocal = source.loginID == nil
        let error = store.tracked.contains(tool) ? state?.error : nil

        return AccountRow(
            name: store.name(of: source) ?? (isLocal ? L.ClaudeAccount.sourceCLI(tool.loginName) : L.ClaudeAccount.sourceBrowser),
            plan: state?.usage?.plan ?? "",
            source: isLocal ? L.ClaudeAccount.sourceCLI(tool.loginName) : L.ClaudeAccount.sourceBrowser,
            problem: error?.message(for: source),
            logOutHelp: isLocal ? L.ClaudeAccount.logOutHint(tool.loginName) : "",
            // Alone, the login on this Mac goes with the switch at the top of the page
            onLogOut: isLocal && isOnly ? nil : { store.logOut(source) }
        )
    }

    private var addAccountMenu: some View {
        AddAccountMenu(
            localName: tool.loginName,
            local: store.usesLocal(tool) ? .added : (store.found.contains(tool) ? .ready : .missing),
            onLocal: { store.useLocal(tool) },
            onBrowser: { BrowserLogin.shared.signIn(tool) },
            onCopyLink: { BrowserLogin.shared.signIn(tool, copiesLink: true); return true }
        )
    }
}

extension ToolsStore {
    /// One line about a tool: what is wrong with it, or who is signed in
    func status(of tool: Tool) -> (text: String, isProblem: Bool) {
        guard tracked.contains(tool) else {
            return (found.contains(tool) || hasLogins(tool) ? L.Tools.signedIn : L.Tools.notSignedIn, false)
        }
        let sources = sources(of: tool)
        for source in sources {
            if let error = states[source]?.error { return (error.message(for: source), true) }
        }
        if sources.count > 1 { return (L.Provider.accountCount(sources.count), false) }
        let known = sources.first.map { [name(of: $0), states[$0]?.usage?.plan] }?.compactMap { $0 }.filter { !$0.isEmpty } ?? []
        return (known.isEmpty ? L.Tools.signedIn : known.joined(separator: " · "), false)
    }
}

extension ToolError {
    @MainActor func message(for source: ToolSource) -> String {
        switch self {
        case .notSignedIn: return L.Tools.notSignedIn
        // The tool renews its own login, one from the browser has to be made again
        case .loginExpired: return source.loginID == nil ? L.Tools.expired(source.tool.loginName) : L.ClaudeAccount.signInAgain
        case .rateLimited, .http, .unreadable: return L.Tools.unavailable
        }
    }
}
