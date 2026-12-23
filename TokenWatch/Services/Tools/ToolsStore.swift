//
//  ToolsStore.swift
//  TokenWatch
//

import Combine
import Foundation
import OSLog

/// Cursor, Gemini and GitHub Copilot: which of them are on, and their last figures. Off until the user switches one
/// on, and polled from `DataRefreshManager`'s timer like the accounts, each with its own error and its own 429 pause.
final class ToolsStore: ObservableObject {
    static let shared = ToolsStore()

    struct State {
        var usage: ToolUsage?
        /// Why the last fetch failed. The figures stay on screen next to it.
        var error: ToolError?
        var updatedAt: Date?
        var isFetching = false
    }

    /// What is kept between launches: percentages, reset times, plan and account name, never a credential
    private struct Saved: Codable {
        var usage: ToolUsage
        var updatedAt: Date
    }

    private struct Pause {
        var until = Date.distantPast
        var inARow = 0
    }

    private enum Key {
        static let tracked = "tools.tracked"
        static let hidden = "tools.hiddenLimits"
        static func usage(_ tool: Tool) -> String { "tools.usage.\(tool.rawValue)" }
    }

    /// The ones switched on, always in the same order
    @Published private(set) var tracked: [Tool]
    @Published private(set) var states: [Tool: State] = [:]
    /// Signed in on this Mac
    @Published private(set) var found: Set<Tool> = []
    /// Unticked in Visible Limits, which only counts in Custom
    @Published private(set) var hidden: Set<ToolLimit.Kind>

    private let defaults = UserDefaults.standard
    private var pauses: [Tool: Pause] = [:]

    private init() {
        let on = Set((defaults.stringArray(forKey: Key.tracked) ?? []).compactMap(Tool.init))
        tracked = Tool.allCases.filter(on.contains)
        hidden = Set((defaults.stringArray(forKey: Key.hidden) ?? []).compactMap(ToolLimit.Kind.init))
        for tool in tracked {
            guard let data = defaults.data(forKey: Key.usage(tool)),
                  let saved = try? JSONDecoder().decode(Saved.self, from: data) else { continue }
            states[tool] = State(usage: saved.usage, updatedAt: saved.updatedAt)
        }
    }

    // MARK: - Choices

    /// Looks for logins, without the network and without a prompt
    static func findLogins() -> [Tool] {
        Tool.allCases.filter { DemoRun.isOn || $0.client.isFound }
    }

    func refreshFound() { found = Set(Self.findLogins()) }

    func setTracked(_ tool: Tool, _ isOn: Bool) {
        guard isOn != tracked.contains(tool) else { return }
        tracked = Tool.allCases.filter { $0 == tool ? isOn : tracked.contains($0) }
        defaults.set(tracked.map(\.rawValue), forKey: Key.tracked)
        pauses[tool] = nil
        if isOn {
            fetch(tool)
        } else {
            states[tool] = nil
            defaults.removeObject(forKey: Key.usage(tool))
        }
    }

    func toggleVisible(_ kind: ToolLimit.Kind) {
        hidden.formSymmetricDifference([kind])
        defaults.set(hidden.map(\.rawValue).sorted(), forKey: Key.hidden)
    }

    /// What there is to tick: what the login really has, or everything while that is not known yet
    func kinds(of tool: Tool) -> [ToolLimit.Kind] {
        let real = states[tool]?.usage?.limits.map(\.kind) ?? []
        return real.isEmpty ? ToolLimit.Kind.allCases.filter { $0.tool == tool } : real
    }

    /// The limits the panel lists: all of them in Smart, the ticked ones in Custom
    func limits(of tool: Tool) -> [ToolLimit] {
        let all = states[tool]?.usage?.limits ?? []
        return UserSettings.shared.displayMode(of: .tool(tool)) == .custom ? all.filter { !hidden.contains($0.kind) } : all
    }

    /// The menu bar's groups, one per tool. Smart leaves out what is still at 0%, like everywhere else.
    var menuBarGroups: [[ToolLimit]] {
        tracked
            .map { tool in
                let hasFailed = states[tool]?.error != nil
                return limits(of: tool).filter { limit in
                    // Reset since the last answer that came through: the figure is wrong, and the panel says why
                    if hasFailed, let reset = limit.resetsAt, reset < Date() { return false }
                    return !UserSettings.shared.isLeftOutOfMenuBar(percentage: limit.percentage, of: .tool(tool))
                }
            }
            .filter { !$0.isEmpty }
    }

    /// One figure that moves whenever any tool is used, for the smart refresh of somebody who only tracks tools
    var activity: Double {
        tracked.flatMap { states[$0]?.usage?.limits ?? [] }.reduce(0) { $0 + $1.percentage }
    }

    // MARK: - Fetching

    /// - Parameter force: the user asked, so a 429 pause is ignored
    func refresh(force: Bool = false) {
        tracked.forEach { fetch($0, force: force) }
    }

    private func fetch(_ tool: Tool, force: Bool = false) {
        guard states[tool]?.isFetching != true else { return }
        if !force, let pause = pauses[tool], pause.until > Date() { return }
        states[tool, default: State()].isFetching = true

        Task { [weak self] in
            let result: Result<ToolUsage, Error>
            do {
                if DemoRun.isOn { result = .success(tool.demoUsage) } else { result = .success(try await tool.client.fetch()) }
            } catch {
                result = .failure(error)
            }
            // Switched off while the request was on its way
            guard let self, self.tracked.contains(tool) else { return }
            self.finish(tool, result)
        }
    }

    private func finish(_ tool: Tool, _ result: Result<ToolUsage, Error>) {
        var state = states[tool] ?? State()
        state.isFetching = false
        switch result {
        case .success(let usage):
            let before = state.usage
            state.usage = usage
            state.error = nil
            state.updatedAt = Date()
            pauses[tool] = nil
            if let data = try? JSONEncoder().encode(Saved(usage: usage, updatedAt: Date())) {
                defaults.set(data, forKey: Key.usage(tool))
            }
            // Being used right now, so the smart refresh looks more often
            if let before, before.limits.map(\.percentage) != usage.limits.map(\.percentage) {
                UserSettings.shared.noteUsageActivity()
            }
        case .failure(let error):
            // No connection and the like. The text on screen is the same for all of them.
            let failure = error as? ToolError ?? .http(0)
            state.error = failure
            if failure == .rateLimited {
                var pause = pauses[tool] ?? Pause()
                pause.inARow += 1
                // 5 min, doubling, capped at 30: the same steps as for the accounts
                pause.until = Date().addingTimeInterval(min(5 * 60 * pow(2, Double(pause.inARow - 1)), 30 * 60))
                pauses[tool] = pause
            }
            Logger.menuBar.info("\(tool.displayName) fetch failed: \(String(describing: failure))")
        }
        states[tool] = state
    }
}

private extension Tool {
    /// Figures for the demo copy, which never uses the network
    var demoUsage: ToolUsage {
        func limit(_ kind: ToolLimit.Kind, in time: TimeInterval, of window: TimeInterval) -> ToolLimit {
            ToolLimit(kind: kind, percentage: kind.samplePercentage, resetsAt: Date().addingTimeInterval(time), window: window)
        }
        let day: TimeInterval = 86400
        switch self {
        case .cursor:
            return ToolUsage(limits: [limit(.cursorPlan, in: 12 * day, of: 30 * day), limit(.cursorOnDemand, in: 12 * day, of: 30 * day)],
                             plan: "Pro", account: "work@example.com")
        case .gemini:
            return ToolUsage(limits: [limit(.geminiPro, in: 9 * 3600, of: day), limit(.geminiFlash, in: 9 * 3600, of: day)],
                             plan: nil, account: "home@example.com")
        case .copilot:
            return ToolUsage(limits: [limit(.copilotPremium, in: 8 * day, of: 31 * day)], plan: "Business", account: "octocat")
        }
    }
}
