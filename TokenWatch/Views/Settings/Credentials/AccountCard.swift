//
//  AccountCard.swift
//  TokenWatch
//

import SwiftUI

/// The card every account section is built from
struct AccountCard<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) { content }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            // The General tab's card, so the two pages read as one window
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color(nsColor: .labelColor).opacity(0.03))
            )
    }
}

/// One signed in account, the same for every provider: a dot that says whether the login works, name, plan and
/// team, then Log Out. Where the login came from is only in the tooltip.
struct AccountRow: View {
    let name: String
    /// "Team Premium · Acme"
    var plan = ""
    /// How it was signed in. In the tooltip, and on the row once the login has expired.
    var source = ""
    /// The login stopped working
    var needsSignIn = false
    /// Something else to say about it, in its own words
    var problem: String?
    var logOutHelp = ""
    /// nil when there is nothing to log out of
    let onLogOut: (() -> Void)?

    var body: some View {
        HStack(spacing: 10) {
            Circle()
                .fill(needsSignIn || problem != nil ? Color.orange : .green)
                .frame(width: 8, height: 8)

            VStack(alignment: .leading, spacing: 2) {
                Text(name)
                    .font(.system(size: 13))
                    .lineLimit(1)
                    .truncationMode(.middle)

                if needsSignIn || problem != nil {
                    // Says which login, because that is the one to renew
                    Text(problem ?? (source.isEmpty ? L.ClaudeAccount.signInAgain : L.ClaudeAccount.expired(source)))
                        .font(.system(size: 11))
                        .foregroundColor(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                } else if !plan.isEmpty {
                    Text(plan)
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .help([name, source].filter { !$0.isEmpty }.joined(separator: "\n"))

            if let onLogOut {
                DestructiveTextButton(title: L.ClaudeAccount.logOut, action: onLogOut)
                    .fixedSize()
                    .help(logOutHelp)
            }
        }
    }
}

/// The way to one more account, at the end of a section's title. All ways in are always listed:
/// hiding the local one once it was used read as if the browser were the only way.
struct AddAccountMenu: View {
    enum LocalLogin { case ready, added, missing }

    /// "Claude Code" or "Codex"
    let localName: String
    let local: LocalLogin
    var isBusy = false
    let onLocal: () -> Void
    /// Takes the login on this Mac again, after its own app was signed in to another account
    var onResync: (() -> Void)?
    let onBrowser: () -> Void
    /// The same login without opening the default browser, for an account that is signed in in another one
    /// - Returns: whether there was a link to copy
    let onCopyLink: () -> Bool

    @State private var isHovering = false
    @State private var isCopied = false

    /// The card's own inset, so the capsule ends on the card's edge and the text where the card's contents end
    private static let inset: CGFloat = 12

    var body: some View {
        Menu {
            if local == .added, let onResync {
                Button(L.ClaudeAccount.localResync(localName), action: onResync).disabled(isBusy)
            } else {
                Button(note ?? L.ClaudeAccount.sourceCLI(localName), action: onLocal)
                    .disabled(local != .ready || isBusy)
            }
            Button(L.ClaudeAccount.sourceBrowser, action: onBrowser)
            Button(L.WebLogin.copyLink, action: copyLink)
        } label: {
            // The shape of SettingMenu, in blue: it is the one thing to do on the page
            HStack(spacing: 4) {
                // Nothing else happens on a copy, so the button itself says it for a moment
                if isCopied {
                    Image(systemName: "checkmark")
                        .font(.system(size: 9, weight: .semibold))
                        .accessibilityHidden(true)
                }
                Text(isCopied ? L.WebLogin.linkCopiedTitle : L.Account.addAccount)
                    .font(.system(size: 12))
                if !isCopied {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 9, weight: .semibold))
                        .accessibilityHidden(true)
                }
            }
            .foregroundColor(isCopied ? .green : .blue)
            .padding(.horizontal, Self.inset)
            .padding(.vertical, 4)
            .background(Capsule().fill(Color.blue.opacity(isHovering ? 0.12 : 0)))
            .contentShape(Capsule())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .focusable(false)
        .fixedSize()
        .onHover { isHovering = $0 }
        .animation(.easeOut(duration: 0.12), value: isHovering)
        .padding(.trailing, -Self.inset)
        // Keeps the title row its own height
        .padding(.vertical, -4)
    }

    private func copyLink() {
        guard onCopyLink() else { return }
        isCopied = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { isCopied = false }
    }

    /// Why the local item is off, said by the item itself
    private var note: String? {
        switch local {
        case .ready: return nil
        case .added: return L.ClaudeAccount.localAdded(localName)
        case .missing: return L.ClaudeAccount.localMissing(localName)
        }
    }
}
