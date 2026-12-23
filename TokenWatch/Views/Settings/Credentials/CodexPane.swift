//
//  CodexPane.swift
//  TokenWatch
//

import SwiftUI

/// The accounts on Codex's page, the same list as Claude's. A login comes from Codex itself on this Mac or
/// through the browser.
struct CodexPane: View {
    @ObservedObject private var settings = UserSettings.shared
    @State private var localLoginFound = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            CredentialSectionHeader(title: L.SettingsTab.auth, icon: nil) {
                if !settings.codexAccounts.isEmpty { addAccountMenu }
            }

            AccountCard {
                if settings.codexAccounts.isEmpty {
                    if localLoginFound {
                        Text(L.ClaudeAccount.cliAvailableHint("Codex"))
                            .font(.system(size: 12))
                            .foregroundColor(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    SignInOptions(provider: .codex)
                } else {
                    ForEach(settings.codexAccounts) { account in
                        if account.id != settings.codexAccounts.first?.id { SettingSectionDivider() }
                        accountRow(account)
                    }
                }
            }
        }
        .onAppear { localLoginFound = CodexCLILogin.isAvailable }
    }

    private func accountRow(_ account: Account) -> some View {
        let isLocal = isLocalLogin(account)

        return AccountRow(
            name: account.displayName,
            plan: settings.planAndTeam(for: account),
            source: isLocal ? L.ClaudeAccount.sourceCLI("Codex") : L.ClaudeAccount.sourceBrowser,
            needsSignIn: settings.needsSignIn(account),
            logOutHelp: isLocal ? L.ClaudeAccount.logOutHint("Codex") : "",
            onLogOut: { CodexCLILogin.logOut(account) }
        )
    }

    private var addAccountMenu: some View {
        AddAccountMenu(
            localName: "Codex",
            local: settings.codexAccounts.contains(where: isLocalLogin) ? .added : (localLoginFound ? .ready : .missing),
            onLocal: { CodexCLILogin.signIn() },
            onBrowser: { BrowserLogin.shared.signIn(.codex) },
            onCopyLink: { BrowserLogin.shared.signIn(.codex, copiesLink: true) }
        )
    }

    private func isLocalLogin(_ account: Account) -> Bool {
        account.sessionKey == CodexCLILogin.credential
    }
}
