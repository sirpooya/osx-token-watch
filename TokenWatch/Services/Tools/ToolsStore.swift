//
//  ToolsStore.swift
//  TokenWatch
//

import Combine
import Foundation
import OSLog

/// Cursor, Gemini and GitHub Copilot: which of them are on, and their last figures. Off until the user switches one
/// on, and polled from `DataRefreshManager`'s timer like the accounts. A tool can have several accounts: the one it is
/// signed in with on this Mac, and those added in the browser. Each has its own error and its own 429 pause.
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
        static let localOff = "tools.localOff"
        static func usage(_ source: ToolSource) -> String { "tools.usage.\(source.id)" }
    }

    /// The ones switched on, always in the same order
    @Published private(set) var tracked: [Tool]
    @Published private(set) var states: [ToolSource: State] = [:]
    /// Added in the browser
    @Published private(set) var logins: [ToolLogin]
    /// The login on this Mac was logged out of here. Only counts beside others, or the tool would have none.
    @Published private var localOff: Set<Tool>
    /// Signed in on this Mac
    @Published private(set) var found: Set<Tool> = []
    /// Unticked in Visible Limits, which only counts in Custom
    @Published private(set) var hidden: Set<ToolLimit.Kind>

    private let defaults = UserDefaults.standard
    private var pauses: [ToolSource: Pause] = [:]

    private init() {
        let on = Set((defaults.stringArray(forKey: Key.tracked) ?? []).compactMap(Tool.init))
        tracked = Tool.allCases.filter(on.contains)
        hidden = Set((defaults.stringArray(forKey: Key.hidden) ?? []).compactMap(ToolLimit.Kind.init))
        logins = KeychainManager.shared.loadToolLogins()
        localOff = Set((defaults.stringArray(forKey: Key.localOff) ?? []).compactMap(Tool.init))
        found = Set(Tool.allCases.filter { tool in logins.contains { $0.tool == tool } && (DemoRun.isOn || tool.client.isFound) })
        for source in tracked.flatMap(fetched) {
            guard let data = defaults.data(forKey: Key.usage(source)),
                  let saved = try? JSONDecoder().decode(Saved.self, from: data) else { continue }
            states[source] = State(usage: saved.usage, updatedAt: saved.updatedAt)
        }
    }

    // MARK: - Accounts

    /// The accounts on show, the one on this Mac first
    func sources(of tool: Tool) -> [ToolSource] {
        let all = fetched(tool)
        let local = ToolSource(tool: tool)
        // The same account from both would be shown twice
        guard let name = states[local]?.usage?.account, logins.contains(where: { $0.tool == tool && $0.name == name }) else { return all }
        return all.filter { $0 != local }
    }

    /// The same with a double one, which has to be asked too: the tool can be signed in to another account any time
    private func fetched(_ tool: Tool) -> [ToolSource] {
        let added = logins.filter { $0.tool == tool }.map { ToolSource(tool: tool, loginID: $0.id) }
        let usesLocal = added.isEmpty || (found.contains(tool) && !localOff.contains(tool))
        return (usesLocal ? [ToolSource(tool: tool)] : []) + added
    }

    func hasLogins(_ tool: Tool) -> Bool { logins.contains { $0.tool == tool } }

    /// Whether the login on this Mac is one of the accounts
    func usesLocal(_ tool: Tool) -> Bool {
        found.contains(tool) && tracked.contains(tool) && fetched(tool).contains(ToolSource(tool: tool))
    }

    /// The email or user name of an account
    func name(of source: ToolSource) -> String? {
        [states[source]?.usage?.account, logins.first { $0.id == source.loginID }?.name].compactMap { $0 }.first { !$0.isEmpty }
    }

    /// Keeps a login made in the browser. The same account again only gets its new token.
    func add(_ tool: Tool, token: String, usage: ToolUsage) {
        refreshFound()
        let source: ToolSource
        if let name = usage.account, let index = logins.firstIndex(where: { $0.tool == tool && $0.name == name }) {
            logins[index].token = token
            source = ToolSource(tool: tool, loginID: logins[index].id)
        } else {
            let login = ToolLogin(id: UUID(), tool: tool, token: token, name: usage.account)
            // A tool that was off comes on with the account that was just added, not with one nobody asked for
            if !tracked.contains(tool), !hasLogins(tool), found.contains(tool) { setLocalOff(tool, true) }
            logins.append(login)
            source = ToolSource(tool: tool, loginID: login.id)
        }
        KeychainManager.shared.saveToolLogins(logins)
        finish(source, .success(usage))
        setTracked(tool, true)
    }

    func logOut(_ source: ToolSource) {
        let tool = source.tool
        refreshFound()
        if let id = source.loginID {
            logins.removeAll { $0.id == id }
            KeychainManager.shared.saveToolLogins(logins)
        } else {
            setLocalOff(tool, true)
        }
        forget(source)
        guard !hasLogins(tool) else { return }
        // It was the last one added, so only the login on this Mac is left, if there is one that is wanted
        let localIsWanted = found.contains(tool) && !localOff.contains(tool)
        setLocalOff(tool, false)
        if localIsWanted {
            if tracked.contains(tool) { fetch(ToolSource(tool: tool)) }
        } else {
            setTracked(tool, false)
            UserSettings.shared.keepSomethingOn()
        }
    }

    /// Takes the login on this Mac, for the first time or again after it was logged out of here
    func useLocal(_ tool: Tool) {
        setLocalOff(tool, false)
        if tracked.contains(tool) { fetch(ToolSource(tool: tool)) } else { setTracked(tool, true) }
    }

    private func setLocalOff(_ tool: Tool, _ isOff: Bool) {
        guard isOff != localOff.contains(tool) else { return }
        if isOff { localOff.insert(tool) } else { localOff.remove(tool) }
        defaults.set(localOff.map(\.rawValue).sorted(), forKey: Key.localOff)
    }

    private func forget(_ source: ToolSource) {
        states[source] = nil
        pauses[source] = nil
        defaults.removeObject(forKey: Key.usage(source))
    }

    // MARK: - Choices

    /// Looks for logins, without the network and without a prompt
    static func findLogins() -> [Tool] {
        Tool.allCases.filter { DemoRun.isOn || $0.client.isFound }
    }

    func refreshFound() {
        let now = Set(Self.findLogins())
        if now != found { found = now }
    }

    func setTracked(_ tool: Tool, _ isOn: Bool) {
        guard isOn != tracked.contains(tool) else { return }
        tracked = Tool.allCases.filter { $0 == tool ? isOn : tracked.contains($0) }
        defaults.set(tracked.map(\.rawValue), forKey: Key.tracked)
        let all = [ToolSource(tool: tool)] + logins.filter { $0.tool == tool }.map { ToolSource(tool: tool, loginID: $0.id) }
        if isOn {
            all.forEach { pauses[$0] = nil }
            // One that was just added has its figures already
            fetched(tool).filter { (states[$0]?.updatedAt ?? .distantPast).timeIntervalSinceNow < -30 }.forEach { fetch($0) }
        } else {
            all.forEach(forget)
        }
    }

    func toggleVisible(_ kind: ToolLimit.Kind) {
        hidden.formSymmetricDifference([kind])
        defaults.set(hidden.map(\.rawValue).sorted(), forKey: Key.hidden)
    }

    /// What there is to tick: what the login really has, or everything while that is not known yet
    func kinds(of tool: Tool) -> [ToolLimit.Kind] {
        let real = Set(sources(of: tool).flatMap { states[$0]?.usage?.limits ?? [] }.map(\.kind))
        return ToolLimit.Kind.allCases.filter { real.isEmpty ? $0.tool == tool : real.contains($0) }
    }

    /// The limits the panel lists: all of them in Smart, the ticked ones in Custom
    func limits(of source: ToolSource) -> [ToolLimit] {
        let all = states[source]?.usage?.limits ?? []
        return UserSettings.shared.displayMode(of: .tool(source.tool)) == .custom ? all.filter { !hidden.contains($0.kind) } : all
    }

    /// The menu bar's groups, one per account. Smart leaves out what is still at 0%, like everywhere else.
    var menuBarGroups: [[ToolLimit]] {
        tracked.flatMap(sources)
            .map { source in
                let hasFailed = states[source]?.error != nil
                return limits(of: source).filter { limit in
                    // Reset since the last answer that came through: the figure is wrong, and the panel says why
                    if hasFailed, let reset = limit.resetsAt, reset < Date() { return false }
                    return !UserSettings.shared.isLeftOutOfMenuBar(percentage: limit.percentage, of: .tool(source.tool))
                }
            }
            .filter { !$0.isEmpty }
    }

    /// One figure that moves whenever any tool is used, for the smart refresh of somebody who only tracks tools
    var activity: Double {
        tracked.flatMap(sources).flatMap { states[$0]?.usage?.limits ?? [] }.reduce(0) { $0 + $1.percentage }
    }

    // MARK: - Fetching

    /// - Parameter force: the user asked, so a 429 pause is ignored
    func refresh(force: Bool = false) {
        // A tool can be signed in or out on this Mac at any time, which decides whether that account is one of several
        if tracked.contains(where: hasLogins) { refreshFound() }
        tracked.flatMap(fetched).forEach { fetch($0, force: force) }
    }

    private func fetch(_ source: ToolSource, force: Bool = false) {
        guard states[source]?.isFetching != true else { return }
        if !force, let pause = pauses[source], pause.until > Date() { return }
        states[source, default: State()].isFetching = true
        let tool = source.tool
        let login = logins.first { $0.id == source.loginID }

        Task { [weak self] in
            let result: Result<ToolUsage, Error>
            do {
                if DemoRun.isOn { result = .success(tool.demoUsage(account: login?.name)) } else { result = .success(try await tool.client(token: login?.token).fetch()) }
            } catch {
                result = .failure(error)
            }
            // Switched off or logged out while the request was on its way
            guard let self, self.tracked.contains(tool), self.fetched(tool).contains(source) else { return }
            // Signed in again meanwhile: this answer is about the old login
            if login?.token != self.logins.first(where: { $0.id == source.loginID })?.token {
                self.states[source]?.isFetching = false
                return
            }
            self.finish(source, result)
        }
    }

    private func finish(_ source: ToolSource, _ result: Result<ToolUsage, Error>) {
        var state = states[source] ?? State()
        state.isFetching = false
        switch result {
        case .success(let usage):
            let before = state.usage
            state.usage = usage
            state.error = nil
            state.updatedAt = Date()
            pauses[source] = nil
            if let data = try? JSONEncoder().encode(Saved(usage: usage, updatedAt: Date())) {
                defaults.set(data, forKey: Key.usage(source))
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
                var pause = pauses[source] ?? Pause()
                pause.inARow += 1
                // 5 min, doubling, capped at 30: the same steps as for the accounts
                pause.until = Date().addingTimeInterval(min(5 * 60 * pow(2, Double(pause.inARow - 1)), 30 * 60))
                pauses[source] = pause
            }
            Logger.menuBar.info("\(source.tool.displayName) fetch failed: \(String(describing: failure))")
        }
        states[source] = state
    }
}

extension Tool {
    /// Figures for the demo copy, which never uses the network
    func demoUsage(account: String? = nil) -> ToolUsage {
        func limit(_ kind: ToolLimit.Kind, in time: TimeInterval, of window: TimeInterval) -> ToolLimit {
            ToolLimit(kind: kind, percentage: kind.samplePercentage, resetsAt: Date().addingTimeInterval(time), window: window)
        }
        let day: TimeInterval = 86400
        switch self {
        case .cursor:
            return ToolUsage(limits: [limit(.cursorPlan, in: 12 * day, of: 30 * day), limit(.cursorOnDemand, in: 12 * day, of: 30 * day)],
                             plan: "Pro", account: account ?? "work@example.com")
        case .gemini:
            return ToolUsage(limits: [limit(.geminiPro, in: 9 * 3600, of: day), limit(.geminiFlash, in: 9 * 3600, of: day)],
                             plan: nil, account: "home@example.com")
        case .copilot:
            return ToolUsage(limits: [limit(.copilotPremium, in: 8 * day, of: 31 * day)], plan: "Business", account: account ?? "octocat")
        }
    }
}
