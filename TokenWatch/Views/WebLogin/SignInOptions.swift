//
//  SignInOptions.swift
//  TokenWatch
//

import SwiftUI

/// The signed out offer for one provider, shared by the popover and Settings.
///
/// The button takes the login Claude Code or Codex already has on this Mac, since that needs nothing
/// from the user, and opens the browser when there is none. With such a login present, a small link
/// still leads to the browser for a different account.
struct SignInOptions: View {
    var provider: ProviderType = .claude
    var controlSize: ControlSize = .large
    /// Called once an account is stored, whichever way it came in
    var onSignedIn: () -> Void = {}

    @ObservedObject private var cliSync = ClaudeCodeSyncService.shared
    @State private var codexLoginFound = false

    var body: some View {
        VStack(spacing: 8) {
            Button(action: signIn) {
                Text(provider == .claude ? L.ClaudeAccount.signInClaude : L.ClaudeAccount.signInCodex)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(InsightsFormat.color(provider))
            .disabled(provider == .claude && cliSync.isSyncing)

            if provider == .claude ? cliSync.isAvailable : codexLoginFound {
                Button(L.ClaudeAccount.useAnother, action: openBrowser)
                    .buttonStyle(.plain)
                    .font(.caption)
                    .foregroundColor(.primary)
                    .controlSize(.small)
                    .padding(.top, 2)
            }
        }
        .controlSize(controlSize)
        .onAppear {
            cliSync.refreshEntries()
            codexLoginFound = CodexCLILogin.isAvailable
        }
    }

    // MARK: - Actions

    /// A local login that turns out unusable falls through to the browser: not the user's problem
    private func signIn() {
        switch provider {
        case .claude where cliSync.isAvailable:
            Task {
                if await cliSync.sync() { onSignedIn() } else { openBrowser() }
            }
        case .codex where CodexCLILogin.signIn():
            onSignedIn()
        default:
            openBrowser()
        }
    }

    private func openBrowser() {
        switch provider {
        case .claude: WebLoginWindowManager.shared.showLoginWindow { _ in onSignedIn() }
        case .codex: WebLoginWindowManager.shared.showCodexLoginWindow { _ in onSignedIn() }
        }
    }
}
