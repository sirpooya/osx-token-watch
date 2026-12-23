//
//  SetupStepView.swift
//  TokenWatch
//
//  Created by Claude Code on 2025-12-02.
//

import SwiftUI

// MARK: - Setup Step (Authentication)
// Split out of WelcomeView.swift to keep single file size manageable
// Sign in to Claude or Codex, with the login already on this Mac or through the browser.
// The layout is the standard welcome window: icon / title / one line pitch / the sign in options.
// Pasting a session key by hand lives in Settings, under Advanced.

struct SetupStepView: View {
    /// Called after a successful login. The account is already written to settings by ClaudeOAuthCoordinator, so this only wraps up.
    let onSignedIn: () -> Void
    /// Logins already on this Mac
    let found: [FoundLogin]
    @State private var page = Page.start
    @State private var isGoingBack = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Everything happens in this one window
    private enum Page: Equatable { case start, accounts, login(ProviderType) }

    /// The title comes from the app's own name, so a rename needs no copy change here
    private var appName: String {
        let info = Bundle.main.infoDictionary
        return (info?["CFBundleDisplayName"] as? String)
            ?? (info?["CFBundleName"] as? String)
            ?? "TokenWatch"
    }

    var body: some View {
        ZStack {
            switch page {
            case .start: start.modifier(slide)
            case .accounts: accounts.modifier(slide)
            case .login(let provider): login(provider).modifier(slide)
            }
        }
        .clipped()
        .overlay(alignment: .topLeading) { if page != .start { backButton.transition(.opacity) } }
    }

    // MARK: - Moving between pages

    private var slide: PageSlide { PageSlide(isGoingBack: isGoingBack, isStill: reduceMotion) }

    /// The page on screen has to know the direction before it leaves, hence the change one turn later
    private func go(to next: Page, back: Bool = false) {
        isGoingBack = back
        DispatchQueue.main.async {
            withAnimation(.spring(response: 0.38, dampingFraction: 1)) { page = next }
        }
    }

    /// Only from the login that is still open: the user may have gone back in the meantime
    private func finishLogin(_ provider: ProviderType) {
        if page == .login(provider) { go(to: accountsPage, back: true) }
    }

    // MARK: - Pages

    /// The logins already on this Mac, or the sign in buttons when there are none
    private var start: some View {
        VStack(spacing: 0) {
            // Only one flexible Spacer in the middle, with fixed spacing above and below:
            // the title sits near the top, the action near the bottom, and the slack collects in the middle.
            Spacer().frame(height: 26)

            appMark

            Spacer().frame(height: 14)

            Text(appName)
                .font(.system(size: 22, weight: .semibold))

            Spacer().frame(height: 5)

            Text(L.Welcome.tagline)
                .font(.subheadline)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 20)

            if found.isEmpty {
                accountList
            } else {
                FoundLogins(logins: found, onSignedIn: onSignedIn) { go(to: .login($0)) }
                Spacer().frame(height: 10)
                Button(L.ClaudeAccount.useAnother) { go(to: .accounts) }
                    .buttonStyle(.plain)
                    .font(.caption)
            }

            Spacer().frame(height: 36)
        }
    }

    /// Signing in by hand, one button per provider
    private var accounts: some View {
        VStack(spacing: 18) {
            Text(L.ClaudeAccount.useAnother)
                .font(.system(size: 17, weight: .semibold))
            accountList
        }
    }

    private var accountList: some View {
        AccountSignInList(onSignIn: { go(to: .login($0)) }, onDone: onSignedIn)
    }

    @ViewBuilder
    private func login(_ provider: ProviderType) -> some View {
        switch provider {
        case .claude: ClaudeOAuthLoginView(onFinished: { finishLogin(.claude) })
        case .codex: CodexOAuthLoginView(onFinished: { finishLogin(.codex) })
        }
    }

    /// With no login on this Mac the first page is the account list itself
    private var accountsPage: Page { found.isEmpty ? .start : .accounts }

    private var backButton: some View {
        Button {
            if case .login = page { go(to: accountsPage, back: true) } else { go(to: .start, back: true) }
        } label: {
            Image(systemName: "chevron.left")
                .font(.system(size: 13, weight: .semibold))
                .frame(width: 28, height: 28)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .keyboardShortcut(.cancelAction)
        .accessibilityLabel(L.Welcome.back)
        .padding(10)
    }

    // MARK: - Sections

    /// The app icon. The AppIcon fallback logic is contained in ImageHelper.namedImage.
    @ViewBuilder
    private var appMark: some View {
        if let icon = ImageHelper.createAppIcon(size: 72) {
            Image(nsImage: icon)
                .resizable()
                .frame(width: 72, height: 72)
        }
    }
}

/// Pages follow each other like in a navigation stack: the next one comes in from the right, going back reverses it
private struct PageSlide: ViewModifier {
    let isGoingBack: Bool
    let isStill: Bool

    func body(content: Content) -> some View {
        content
            .padding(.horizontal, 26)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .transition(isStill ? .opacity : .asymmetric(
                insertion: .move(edge: isGoingBack ? .leading : .trailing).combined(with: .opacity),
                removal: .move(edge: isGoingBack ? .trailing : .leading).combined(with: .opacity)
            ))
    }
}
