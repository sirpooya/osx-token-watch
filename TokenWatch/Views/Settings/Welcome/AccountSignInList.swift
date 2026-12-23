//
//  AccountSignInList.swift
//  TokenWatch
//

import SwiftUI

/// Claude and Codex, each with its own sign in button, which leads to the login page inside the welcome window.
/// Once signed in, the button makes way for a tick and the account's email. More accounts are added in Settings.
struct AccountSignInList: View {
    let onSignIn: (ProviderType) -> Void
    /// Called when the user is done adding accounts
    let onDone: () -> Void

    @ObservedObject private var settings = UserSettings.shared

    private var signedIn: Int { [settings.accounts, settings.codexAccounts].filter { !$0.isEmpty }.count }

    var body: some View {
        VStack(spacing: 14) {
            VStack(spacing: 0) {
                row(.claude, accounts: settings.accounts)
                SettingSectionDivider().padding(.horizontal, 12)
                row(.codex, accounts: settings.codexAccounts)
            }
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color(nsColor: .labelColor).opacity(0.03)))

            if signedIn > 0 {
                Button(action: onDone) {
                    Text(L.Welcome.track(signedIn)).frame(maxWidth: .infinity)
                }
                .buttonStyle(MainButtonStyle())
                .controlSize(.large)
                .keyboardShortcut(.defaultAction)
            }
        }
    }

    private func row(_ provider: ProviderType, accounts: [Account]) -> some View {
        HStack(spacing: 10) {
            if let mark = provider == .claude ? ImageHelper.createClaudeMark(size: 18) : ImageHelper.createCodexMark(size: 18) {
                Image(nsImage: mark).resizable().frame(width: 18, height: 18)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(provider.displayName).font(.system(size: 13, weight: .medium))
                Text(accounts.isEmpty ? L.Welcome.opensBrowser : accounts.map(\.displayName).joined(separator: ", "))
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer(minLength: 0)
            if accounts.isEmpty {
                Button(L.Welcome.signIn) { onSignIn(provider) }
                    .buttonStyle(.bordered)
                    .fixedSize()
            } else {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 16))
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 46)
    }
}
