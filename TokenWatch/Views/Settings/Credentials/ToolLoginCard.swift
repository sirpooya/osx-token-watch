//
//  ToolLoginCard.swift
//  TokenWatch
//

import SwiftUI

/// The account on the page of Cursor, Gemini or GitHub Copilot. There is nothing to sign in to or log out of here:
/// each uses the login its own app has on this Mac.
struct ToolLoginCard: View {
    let tool: Tool
    @ObservedObject private var store = ToolsStore.shared

    var body: some View {
        let usage = store.states[tool]?.usage
        let status = store.status(of: tool)
        SettingSection(icon: "", title: L.SettingsTab.auth, hint: L.Tools.hint) {
            VStack(alignment: .leading, spacing: 2) {
                if let account = usage?.account, !account.isEmpty {
                    Text(account)
                        .font(.system(size: 13))
                        .lineLimit(1)
                        .truncationMode(.middle)
                    if let plan = usage?.plan, !plan.isEmpty { note(plan) }
                    if status.isProblem { note(status.text, isProblem: true) }
                } else {
                    Text(status.text)
                        .font(.system(size: 13))
                        .foregroundColor(status.isProblem ? .orange : .primary)
                }
            }
        }
    }

    private func note(_ text: String, isProblem: Bool = false) -> some View {
        Text(text)
            .font(.system(size: 11))
            .foregroundColor(isProblem ? .orange : .secondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}

extension ToolsStore {
    /// One line about a tool: what is wrong with it, or who is signed in
    func status(of tool: Tool) -> (text: String, isProblem: Bool) {
        let isOn = tracked.contains(tool)
        if isOn, let error = states[tool]?.error { return (error.message(for: tool), true) }
        if isOn, let usage = states[tool]?.usage {
            let known = [usage.account, usage.plan].compactMap { $0 }.filter { !$0.isEmpty }
            if !known.isEmpty { return (known.joined(separator: " · "), false) }
        }
        return (isOn || found.contains(tool) ? L.Tools.signedIn : L.Tools.notSignedIn, false)
    }
}

extension ToolError {
    @MainActor func message(for tool: Tool) -> String {
        switch self {
        case .notSignedIn: return L.Tools.notSignedIn
        case .loginExpired: return L.Tools.expired(tool.loginName)
        case .rateLimited, .http, .unreadable: return L.Tools.unavailable
        }
    }
}
