//
//  CodexOAuthLoginView.swift
//  TokenWatch
//

import SwiftUI

/// Codex OAuth login progress window
///
/// The authentication itself happens in the default browser and this window only shows progress and the result.
/// That fully sidesteps WKWebView's block on Google's embedded login, and the fact that passkeys and WebAuthn
/// do not work in an embedded WebView.
struct CodexOAuthLoginView: View {
    @StateObject private var coordinator: CodexOAuthCoordinator
    var onAccountCreated: ((Account) -> Void)?
    /// Set when it is a page inside the welcome window instead of a window of its own. Called after a login.
    var onFinished: (() -> Void)?

    @MainActor init(
        coordinator: CodexOAuthCoordinator? = nil,
        onAccountCreated: ((Account) -> Void)? = nil,
        onFinished: (() -> Void)? = nil
    ) {
        _coordinator = StateObject(wrappedValue: coordinator ?? CodexOAuthCoordinator())
        self.onAccountCreated = onAccountCreated
        self.onFinished = onFinished
    }

    var body: some View {
        VStack(spacing: 18) {
            content
        }
        .padding(onFinished == nil ? 32 : 0)
        .frame(width: onFinished == nil ? 440 : nil, height: onFinished == nil ? 300 : nil)
        .onAppear { coordinator.start(onAccountCreated: onAccountCreated) }
        .onDisappear { coordinator.cancel() }
        .onChange(of: coordinator.loginState) { state in
            if case .success = state {
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                    if let onFinished { onFinished() } else { WebLoginWindowManager.shared.closeCodexLoginWindow() }
                }
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        switch coordinator.loginState {
        case .starting:
            spinner(L.WebLogin.codexOAuthPreparing)

        case .waitingForBrowser:
            VStack(spacing: 14) {
                Image(systemName: "safari")
                    .font(.system(size: 44))
                    .foregroundColor(.secondary.opacity(0.65))
                Text(L.WebLogin.codexOAuthWaitingBrowser)
                    .font(.headline)
                    .multilineTextAlignment(.center)
                Text(L.WebLogin.codexOAuthWaitingHint)
                    .font(.callout)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                LoginLinkButtons(url: coordinator.authorizeURL) { coordinator.reopenBrowser() }
            }

        case .exchanging:
            spinner(L.WebLogin.codexOAuthExchanging)

        case .success(let name):
            VStack(spacing: 12) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 44))
                    .foregroundColor(.green)
                VStack(spacing: 4) {
                    Text(L.WebLogin.successTitle)
                        .font(.headline)
                    Text(name)
                        .font(.callout)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }

        case .failed(let message):
            VStack(spacing: 14) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 44))
                    .foregroundColor(.orange)
                Text(message)
                    .font(.callout)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                Button(L.WebLogin.codexOAuthRetry) {
                    coordinator.start(onAccountCreated: onAccountCreated)
                }
                .keyboardShortcut(.defaultAction)
            }
        }
    }

    private func spinner(_ text: String) -> some View {
        VStack(spacing: 16) {
            ProgressView().scaleEffect(1.2)
            Text(text)
                .font(.callout)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
        }
    }
}
