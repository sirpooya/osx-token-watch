//
//  LoginLinkButtons.swift
//  TokenWatch
//

import AppKit
import SwiftUI

/// Under "waiting for the browser": open the page again, or take the link elsewhere. The default
/// browser signs in with whatever account it already holds, so a second account needs another
/// browser, another profile or a private window. The answer comes back to this Mac's localhost, so
/// any browser on it works.
struct LoginLinkButtons: View {
    let url: URL?
    let onReopen: () -> Void

    @State private var isCopied = false

    var body: some View {
        VStack(spacing: 8) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { buttons }
                VStack(spacing: 8) { buttons }
            }
            .buttonStyle(.bordered)

            Text(L.WebLogin.copyLinkHint)
                .font(.footnote)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder
    private var buttons: some View {
        Button(L.WebLogin.codexOAuthReopenBrowser, action: onReopen)
        Button(isCopied ? L.WebLogin.linkCopied : L.WebLogin.copyLink, action: copy)
            .disabled(url == nil)
    }

    private func copy() {
        guard let url else { return }
        LoginBrowser.copy(url)
        isCopied = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { isCopied = false }
    }
}

enum LoginBrowser {
    static func copy(_ url: URL) { copy(url.absoluteString) }

    static func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    static func open(_ url: URL) {
        #if DEBUG
        // Made-up figures means a demo run: show the window, leave the real browser alone
        if UserSettings.shared.debugModeEnabled { return }
        #endif
        NSWorkspace.shared.open(url)
    }
}
