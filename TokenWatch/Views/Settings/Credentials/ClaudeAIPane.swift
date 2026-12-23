//
//  ClaudeAIPane.swift
//  TokenWatch
//
//  The accounts on Claude's page, in one list wherever a login came from (Claude Code on this Mac or
//  the browser). Signed out, it offers the same choices as the login window.
//

import SwiftUI

struct ClaudeAIPane: View {
    @ObservedObject private var settings = UserSettings.shared
    @ObservedObject private var cliSync = ClaudeCodeSyncService.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            CredentialSectionHeader(title: L.SettingsTab.auth, icon: nil) {
                if !settings.accounts.isEmpty { addAccountMenu }
            }

            if settings.accounts.isEmpty {
                signedOutCard
            } else {
                accountsCard
            }
        }
        .onAppear { cliSync.refreshEntries() }
    }

    // MARK: - Signed out

    private var signedOutCard: some View {
        AccountCard {
            Text(cliSync.isAvailable ? L.ClaudeAccount.cliAvailableHint("Claude Code") : L.Usage.signInPrompt)
                .font(.system(size: 12))
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            SignInOptions()
        }
    }

    // MARK: - Accounts

    private var accountsCard: some View {
        AccountCard {
            ForEach(settings.accounts) { account in
                if account.id != settings.accounts.first?.id { SettingSectionDivider() }
                accountRow(account)
            }

            if case .failed(let message) = cliSync.state {
                CredentialInlineError(message: message)
            }
        }
    }

    private var addAccountMenu: some View {
        AddAccountMenu(
            localName: "Claude Code",
            local: cliSync.isSynced ? .added : (cliSync.isAvailable ? .ready : .missing),
            isBusy: cliSync.isSyncing,
            onLocal: { Task { await cliSync.sync() } },
            onResync: { Task { await cliSync.sync() } },
            onBrowser: { BrowserLogin.shared.signIn(.claude) },
            onCopyLink: { BrowserLogin.shared.signIn(.claude, copiesLink: true) }
        )
    }

    private func accountRow(_ account: Account) -> some View {
        let isCLI = account.credentialSource.isCLISynced

        return AccountRow(
            name: account.displayName,
            plan: settings.planAndTeam(for: account),
            source: sourceLabel(account),
            needsSignIn: settings.needsSignIn(account),
            logOutHelp: isCLI ? L.ClaudeAccount.logOutHint("Claude Code") : "",
            onLogOut: { cliSync.logOut(account) }
        )
    }

    /// Where the login came from, the one thing that still differs between accounts
    private func sourceLabel(_ account: Account) -> String {
        if account.credentialSource.isCLISynced { return L.ClaudeAccount.sourceCLI("Claude Code") }
        // Browser logins store an OAuth refresh token. Keys pasted in older versions are sk-ant-sid
        return account.sessionKey.hasPrefix("sk-ant-ort01-")
            ? L.ClaudeAccount.sourceBrowser
            : L.Welcome.sessionKey
    }
}
