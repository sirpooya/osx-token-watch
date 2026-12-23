//
//  ToolLoginView.swift
//  TokenWatch
//

import Combine
import OSLog
import SwiftUI

/// Signs in to Cursor or GitHub Copilot with a page in the browser, any browser
@MainActor
final class ToolLoginCoordinator: ObservableObject {
    enum LoginState: Equatable {
        case starting
        /// The page is open somewhere. GitHub wants a code typed on it.
        case waiting(page: URL, code: String?)
        case finishing
        case success(accountName: String)
        case failed
    }

    @Published private(set) var state: LoginState = .starting
    /// Whether the user ever got something to sign in on
    private(set) var hadPage = false
    private var task: Task<Void, Never>?
    private var onChange: () -> Void = {}

    func start(_ tool: Tool, copiesLink: Bool, onChange: @escaping () -> Void) {
        self.onChange = onChange
        task = Task { [weak self] in
            do {
                try await self?.signIn(tool, copiesLink: copiesLink)
            } catch {
                guard !Task.isCancelled else { return }
                // Not the whole error: one about the connection quotes the address, which has the secret of this login
                let reason = (error as? ToolError).map { String(describing: $0) } ?? "\((error as NSError).domain) \((error as NSError).code)"
                Logger.settings.error("\(tool.displayName) sign in failed: \(reason)")
                self?.change(to: .failed)
            }
        }
    }

    func cancel() { task?.cancel() }

    /// Opens the page or copies its link once more
    /// - Returns: false when no page is waiting
    func handOut(copiesLink: Bool) -> Bool {
        guard case .waiting(let page, _) = state else { return false }
        if copiesLink { LoginBrowser.copy(page) } else { LoginBrowser.open(page) }
        return true
    }

    #if DEBUG
    /// Shows one state and does nothing else, for `scripts/demo.sh --shots`
    static func preview(_ state: LoginState) -> ToolLoginCoordinator {
        let coordinator = ToolLoginCoordinator()
        coordinator.state = state
        return coordinator
    }
    #endif

    private func change(to state: LoginState) {
        self.state = state
        onChange()
    }

    private func signIn(_ tool: Tool, copiesLink: Bool) async throws {
        let signIn = DemoRun.isOn ? .demo(tool) : try await ToolSignIn.start(tool)
        try Task.checkCancellation()
        hadPage = true
        state = .waiting(page: signIn.page, code: signIn.code)
        _ = handOut(copiesLink: copiesLink)
        onChange()

        let token = try await signIn.token()
        try Task.checkCancellation()
        change(to: .finishing)
        // Says whose account it is, and that it really works
        let usage = DemoRun.isOn ? tool.demoUsage(account: "browser@example.com") : try await tool.client(token: token).fetch()
        try Task.checkCancellation()
        ToolsStore.shared.add(tool, token: token, usage: usage)
        change(to: .success(accountName: usage.account ?? tool.displayName))
    }
}

private extension ToolSignIn {
    /// The demo has no network: a made-up account comes back after a moment
    static func demo(_ tool: Tool) -> ToolSignIn {
        ToolSignIn(page: URL(string: "https://example.com/login")!, code: tool == .copilot ? "AB12-CD34" : nil, interval: 4, lifetime: 60) {
            .token("fake-browser")
        }
    }
}

/// The code GitHub's page asks for, the one thing about a login that has to be on screen
struct ToolCodeView: View {
    static let size = CGSize(width: 340, height: 180)

    @ObservedObject var login: ToolLoginCoordinator
    @State private var isCopied = false

    var body: some View {
        VStack(spacing: 14) { content }
            .padding(24)
            .frame(width: Self.size.width, height: Self.size.height)
    }

    @ViewBuilder
    private var content: some View {
        switch login.state {
        case .waiting(_, let code):
            Text(L.WebLogin.codeHint)
                .font(.headline)
                .multilineTextAlignment(.center)
            Text(code ?? "")
                .font(.system(size: 28, weight: .semibold, design: .monospaced))
                .textSelection(.enabled)
            Button(isCopied ? L.WebLogin.linkCopied : L.WebLogin.copyCode) {
                LoginBrowser.copy(code ?? "")
                isCopied = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 2) { isCopied = false }
            }
            .buttonStyle(.bordered)

        case .starting, .finishing, .failed:
            ProgressView()

        case .success(let name):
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
    }
}
