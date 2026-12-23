//
//  FoundLogins.swift
//  TokenWatch
//

import SwiftUI

/// A login that is already on this Mac
enum FoundLogin: Hashable {
    case provider(ProviderType)
    case tool(Tool)

    static func all() -> [FoundLogin] {
        ClaudeCodeSyncService.shared.refreshEntries()
        var found: [FoundLogin] = []
        if ClaudeCodeSyncService.shared.isAvailable { found.append(.provider(.claude)) }
        if CodexCLILogin.isAvailable { found.append(.provider(.codex)) }
        return found + ToolsStore.findLogins().map { .tool($0) }
    }

    var name: String {
        switch self {
        case .provider(let provider): return provider.displayName
        case .tool(let tool): return tool.displayName
        }
    }

    /// Where that login comes from
    var app: String {
        switch self {
        case .provider(let provider): return provider == .claude ? "Claude Code" : "Codex CLI"
        case .tool(let tool): return tool.loginName
        }
    }
}

/// The logins Claude Code, Codex and the other tools already have on this Mac, all ticked, and one button that takes them.
struct FoundLogins: View {
    let logins: [FoundLogin]
    /// Called once, after the last of them is stored
    var onSignedIn: () -> Void
    /// This one could not be used: the browser always works
    var onNeedsBrowser: (ProviderType) -> Void

    @State private var left: Set<FoundLogin> = []
    @State private var isWorking = false

    private var chosen: [FoundLogin] { logins.filter { !left.contains($0) } }

    var body: some View {
        VStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                Text(L.Welcome.found(logins.count))
                    .font(.system(size: 12))
                    .foregroundColor(.secondary)
                    .padding(.horizontal, 12)

                VStack(spacing: 0) {
                    ForEach(logins, id: \.self) { login in
                        if login != logins.first { SettingSectionDivider().padding(.horizontal, 12) }
                        row(login)
                    }
                }
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color(nsColor: .labelColor).opacity(0.03)))
            }

            Button(action: signIn) {
                Text(L.Welcome.track(chosen.count)).monospacedDigit().frame(maxWidth: .infinity)
            }
            .buttonStyle(MainButtonStyle())
            .controlSize(.large)
            .keyboardShortcut(.defaultAction)
            .disabled(chosen.isEmpty || isWorking)
        }
    }

    private func row(_ login: FoundLogin) -> some View {
        let isChosen = !left.contains(login)
        return Button {
            if isChosen { left.insert(login) } else { left.remove(login) }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: isChosen ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 16))
                    .foregroundColor(isChosen ? .primary : .secondary.opacity(0.5))
                mark(login)
                VStack(alignment: .leading, spacing: 1) {
                    Text(login.name).font(.system(size: 13, weight: .medium))
                    Text(L.Welcome.signedIn(with: login.app))
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12)
            .frame(height: 46)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusable(false)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }

    @ViewBuilder
    private func mark(_ login: FoundLogin) -> some View {
        switch login {
        case .tool(let tool): ToolMark(tool: tool, size: 18)
        case .provider(let provider):
            if let mark = provider == .claude ? ImageHelper.createClaudeMark(size: 18) : ImageHelper.createCodexMark(size: 18) {
                Image(nsImage: mark).resizable().frame(width: 18, height: 18)
            }
        }
    }

    private func signIn() {
        isWorking = true
        Task {
            var failed: [ProviderType] = []
            for login in chosen {
                switch login {
                case .tool(let tool): ToolsStore.shared.setTracked(tool, true)
                case .provider(let provider):
                    let worked = provider == .claude ? await ClaudeCodeSyncService.shared.sync() : CodexCLILogin.signIn()
                    if !worked { failed.append(provider) }
                }
            }
            isWorking = false
            if let provider = failed.first { onNeedsBrowser(provider) } else { onSignedIn() }
        }
    }
}
