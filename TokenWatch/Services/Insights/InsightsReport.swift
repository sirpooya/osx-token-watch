//
//  InsightsReport.swift
//  TokenWatch
//

import Foundation

/// Tokens by kind, and what they would cost at API prices
nonisolated struct UsageAmount {
    var cost: Double { parts.total }
    var parts = TokenCost()
    var input = 0
    var output = 0
    var cacheRead = 0
    var cacheWrite = 0
    /// Tokens of models without a known price. They are in the counts and not in `cost`.
    var unpriced = 0

    var tokens: Int { input + output + cacheRead + cacheWrite }

    /// Of everything sent to the model, the part that was already in its cache and so cost a tenth or less
    var cacheShare: Double { Double(cacheRead) / Double(max(1, input + cacheRead + cacheWrite)) }

    mutating func add(_ call: UsageCall, cost: TokenCost?) {
        input += Int(call.input)
        output += Int(call.output)
        cacheRead += Int(call.cacheRead)
        cacheWrite += Int(call.cacheWrite5m) + Int(call.cacheWrite1h)
        if let cost {
            parts += cost
        } else {
            unpriced += Int(call.input) + Int(call.output) + Int(call.cacheRead) + Int(call.cacheWrite5m) + Int(call.cacheWrite1h)
        }
    }

    static func + (one: UsageAmount, other: UsageAmount) -> UsageAmount {
        var sum = one
        sum.parts += other.parts
        sum.input += other.input
        sum.output += other.output
        sum.cacheRead += other.cacheRead
        sum.cacheWrite += other.cacheWrite
        sum.unpriced += other.unpriced
        return sum
    }
}

nonisolated struct UsageGroup: Identifiable {
    var id: String
    var name: String
    /// The project, under a branch
    var detail = ""
    /// What each provider spent of it. One project can be worked on with both.
    var costs: [ProviderType: Double] = [:]
    var amount = UsageAmount()

    /// The one that spent most of it, for a model the only one
    var provider: ProviderType { (costs[.codex] ?? -1) > (costs[.claude] ?? -1) ? .codex : .claude }

    mutating func add(_ call: UsageCall, provider: ProviderType, cost: TokenCost?) {
        amount.add(call, cost: cost)
        costs[provider, default: 0] += cost?.total ?? 0
    }
}

/// One provider's bar in one column of the chart: a day, or an hour of today
nonisolated struct UsageDay: Identifiable {
    var id: String { "\(provider.rawValue)\(date.timeIntervalSince1970)" }
    var date: Date
    var provider: ProviderType
    var cost: Double
    /// The same cost by model, as in `InsightsReport.models`
    var models: [String: Double] = [:]
}

nonisolated struct UsageSession: Identifiable {
    var id: String
    var provider: ProviderType
    var title = ""
    var project = ""
    var start = Double.infinity
    var end = 0.0
    var replies = 0
    var amount = UsageAmount()
    /// The part spent by its subagents
    var subagentCost = 0.0
    var models: [String: UsageAmount] = [:]
    var branches: Set<String> = []
    /// By `WorkKind.name`
    var kinds: [String: Double] = [:]
    /// Its files, for the prompts
    var paths: [String] = []
    /// When its prompts came, those of a subagent left out
    var promptTimes: [Double] = []
    /// Cost of each reply over time
    var timeline: [(time: Double, cost: Double)] = []

    /// The timeline in equal steps from the first reply to the last
    func steps(_ count: Int) -> [Double] {
        var steps = [Double](repeating: 0, count: count)
        let length = max(1, end - start)
        for reply in timeline {
            steps[min(count - 1, max(0, Int((reply.time - start) / length * Double(count))))] += reply.cost
        }
        return steps
    }

    /// Each prompt with everything spent until the next one, subagents included
    var prompts: [(time: Double, cost: Double)] {
        var prompts = promptTimes.sorted().map { (time: $0, cost: 0.0) }
        guard !prompts.isEmpty else { return [] }
        var place = 0
        for reply in timeline.sorted(by: { $0.time < $1.time }) {
            while place + 1 < prompts.count, prompts[place + 1].time <= reply.time { place += 1 }
            prompts[place].cost += reply.cost
        }
        return prompts
    }
}

/// How often a tool or a program was used
nonisolated struct UsageCount: Identifiable {
    var id: String
    var name: String
    /// "MCP" for a server
    var detail = ""
    var counts: [ProviderType: Int] = [:]

    var total: Int { counts.values.reduce(0, +) }
}

/// How the work went, from the prompts and the edits that followed
nonisolated struct WorkStats {
    struct EditedFile: Identifiable {
        var id: String { path }
        var path: String
        var edits = 0
        var sessions: Set<String> = []
    }

    var prompts = 0
    /// Prompts that led to edits, and those where no file had to be changed again after a check
    var edited = 0
    var firstTry = 0
    /// Spent between a check and the end of the edits that had to follow it
    var redone = 0.0
    /// Seconds from a session's first prompt to its first edit, the middle one of all sessions
    var firstEdit: Double?
    var commits = 0
    /// In the most sessions first
    var files: [EditedFile] = []
}

nonisolated struct SimpleWork {
    static let kinds: Set<String> = [WorkKind.chat.name, WorkKind.git.name, WorkKind.research.name]

    var cost = 0.0
    var cheaper = 0.0
    var models: Set<String> = []
}

/// Against the same stretch of time just before
nonisolated struct UsageComparison {
    struct Change: Identifiable {
        var id: String
        var name: String
        var before: Double
        var now: Double

        var difference: Double { now - before }
    }

    var cost: Double
    /// The biggest differences first
    var projects: [Change]
    var models: [Change]

    /// Whether the logs reach back to `start` for everyone used since. Claude Code deletes its old sessions,
    /// and against a month with half of them gone everything would seem to have grown.
    static func isPossible(_ index: UsageLogIndex, from start: Date, for providers: Set<ProviderType>) -> Bool {
        if providers.contains(.claude), start < index.claudeIsCompleteSince() { return false }
        return providers.allSatisfy { provider in
            index.files.lazy.filter { $0.provider == provider && ($0.calls.first?.time ?? .infinity) < start.timeIntervalSince1970 }.prefix(3).count == 3
        }
    }

    init(now: InsightsReport, before: InsightsReport) {
        cost = before.total.cost
        projects = Self.changes(now.projects, before.projects)
        models = Self.changes(now.models, before.models)
    }

    private static func changes(_ now: [UsageGroup], _ before: [UsageGroup]) -> [Change] {
        var changes = Dictionary(before.map { ($0.id, Change(id: $0.id, name: $0.name, before: $0.amount.cost, now: 0)) }, uniquingKeysWith: { a, _ in a })
        for group in now { changes[group.id, default: Change(id: group.id, name: group.name, before: 0, now: 0)].now = group.amount.cost }
        return changes.values.filter { abs($0.difference) >= 0.01 }
            .sorted { (abs($0.difference), $0.id) > (abs($1.difference), $1.id) }
    }
}

/// Everything the Insights tab shows for one period, of every project or of one
nonisolated struct InsightsReport {
    var total = UsageAmount()
    var days: [UsageDay] = []
    var projects: [UsageGroup] = []
    var branches: [UsageGroup] = []
    var models: [UsageGroup] = []
    var replies = 0
    /// Most expensive first
    var sessions: [UsageSession] = []
    /// By `WorkKind.name`
    var kinds: [UsageGroup] = []
    /// By type, "" for those that have none
    var agents: [UsageGroup] = []
    /// What each model was used for, by `WorkKind.name`
    var modelKinds: [String: [String: Double]] = [:]
    /// From model to project
    var flow: [String: [String: Double]] = [:]
    /// Chat, Git and research on the big models, and the same tokens on the smaller ones named here
    var simple = SimpleWork()
    var tools: [UsageCount] = []
    var skills: [UsageCount] = []
    var commands: [UsageCount] = []
    /// Cost by weekday, Sunday first, and hour
    var hours = [[Double]](repeating: [Double](repeating: 0, count: 24), count: 7)
    var work = WorkStats()
    /// The first reply in all the logs, so an average does not count days nothing is known about
    var reach: Date?
    /// Nil when the logs do not go back far enough
    var comparison: UsageComparison?

    init() {}

    init(index: UsageLogIndex, since: Date, until: Date = .distantFuture, byHour: Bool = false, project only: String? = nil, calendar: Calendar = .current) {
        let start = since.timeIntervalSince1970
        let end = until.timeIntervalSince1970
        var resolver = ProjectResolver()
        var seen = Set<UInt64>()
        var days: [Int: [ProviderType: [String: Double]]] = [:]
        var agents: [String: UsageGroup] = [:]
        var alternatives: [String: (model: String, prices: ModelPrices)?] = [:]
        var projects: [String: UsageGroup] = [:]
        var branches: [String: UsageGroup] = [:]
        var models: [String: UsageGroup] = [:]
        var sessions: [String: UsageSession] = [:]
        var prices: [String: ModelPrices?] = [:]
        var kinds: [String: UsageGroup] = [:]
        var counter = ToolCounter()
        var firstEdits: [Double] = []
        var firstPrompts: [String: Double] = [:]
        var editedSessions = Set<String>()

        // Oldest file first: a reply that a resumed session copied counts for the one that made it
        let files = index.files.sorted { ($0.created, $0.path) < ($1.created, $1.path) }

        reach = files.compactMap { $0.calls.first?.time }.min().map(Date.init(timeIntervalSince1970:))

        // Subagents can work in another folder. Their usage still belongs to the session's project.
        var folders: [String: String] = [:]
        var titles = index.codexTitles
        for file in files where !file.isSubagent {
            if !file.folder.isEmpty, folders[file.session] == nil { folders[file.session] = file.folder }
            let title = file.title.isEmpty ? file.firstPrompt : file.title
            if !title.isEmpty, titles[file.session] == nil { titles[file.session] = title }
        }

        // One midnight (or full hour) per column is looked up, not one per reply
        var dayStart = 0.0
        var dayEnd = 0.0
        var hourStart = 0.0
        var weekday = 0
        var hour = 0

        for file in files {
            let key = file.session.isEmpty ? file.path : file.session
            let project = resolver.project(of: folders[file.session] ?? file.folder)
            // Taken out while it grows: changed in place in the dictionary, its timeline was copied for every reply
            var session = sessions.removeValue(forKey: key)
                ?? UsageSession(id: key, provider: file.provider, title: titles[key] ?? "", project: ProjectResolver.name(project))
            let turns = file.turns.isEmpty || file.turns[0].firstCall > 0
                ? [UsageTurn(time: file.calls.first?.time ?? 0, firstCall: 0, firstTool: 0)] + file.turns : file.turns
            let isOurs = only == nil || only == project
            var place = 0
            var kind = ""
            var isTurnNew = false
            var redone: [(from: Double, to: Double)] = []
            if !file.isSubagent { session.paths.append(file.path) }
            func open(_ turn: Int) {
                place = turn
                isTurnNew = true
                redone = []
                kind = turns[turn].kind(file.toolsUsed(in: turns, at: turn)).name
            }
            open(0)
            // Other projects are still gone through: a reply they made first is not this one's
            for (number, call) in file.calls.enumerated() where seen.insert(call.id).inserted {
                var turn = place
                while turn + 1 < turns.count, turns[turn + 1].firstCall <= number { turn += 1 }
                if turn != place { open(turn) }
                // A prompt counts with its first reply that is not a copy
                if isTurnNew {
                    isTurnNew = false
                    if !file.isSubagent, isOurs, turn > 0 || turns.count == file.turns.count {
                        let time = turns[turn].time
                        if firstPrompts[key] == nil { firstPrompts[key] = time }
                        if time >= start, time < end { session.promptTimes.append(time) }
                        let edit = file.edits(in: turns, at: turn)
                        redone = edit.redone
                        if let first = edit.first, editedSessions.insert(key).inserted, time >= start, time < end {
                            firstEdits.append(max(0, first - (firstPrompts[key] ?? first)))
                        }
                        if time >= start, time < end {
                            work.prompts += 1
                            if edit.first != nil {
                                work.edited += 1
                                if edit.redone.isEmpty { work.firstTry += 1 }
                            }
                        }
                    }
                }
                guard call.time >= start, call.time < end, isOurs else { continue }
                let model = ModelPrices.baseName(file.strings[Int(call.model)])
                if prices[model] == nil { prices[model] = .some(ModelPrices.of(model)) }
                let cost = (prices[model] ?? nil)?.cost(of: call)
                let branch = file.strings[Int(call.branch)]
                total.add(call, cost: cost)

                if call.time < dayStart || call.time >= dayEnd {
                    let column = calendar.dateInterval(of: byHour ? .hour : .day, for: Date(timeIntervalSince1970: call.time))
                    dayStart = column?.start.timeIntervalSince1970 ?? call.time
                    dayEnd = column?.end.timeIntervalSince1970 ?? call.time
                }
                let price = cost?.total ?? 0
                days[Int(dayStart), default: [:]][file.provider, default: [:]][model, default: 0] += price

                if call.time < hourStart || call.time >= hourStart + 3600 {
                    let parts = calendar.dateComponents([.weekday, .hour, .minute, .second], from: Date(timeIntervalSince1970: call.time))
                    weekday = (parts.weekday ?? 1) - 1
                    hour = parts.hour ?? 0
                    hourStart = call.time.rounded(.down) - Double((parts.minute ?? 0) * 60 + (parts.second ?? 0))
                }
                hours[weekday][hour] += price
                if redone.contains(where: { call.time > $0.from && call.time <= $0.to }) { work.redone += price }
                modelKinds[model, default: [:]][kind, default: 0] += price
                flow[model, default: [:]][project, default: 0] += price
                if SimpleWork.kinds.contains(kind) {
                    if alternatives[model] == nil {
                        alternatives[model] = .some(ModelPrices.cheaper(than: model).flatMap { name in ModelPrices.of(name).map { (name, $0) } })
                    }
                    if let other = alternatives[model] ?? nil {
                        simple.cost += price
                        simple.cheaper += other.prices.cost(of: call).total
                        simple.models.insert(other.model)
                    }
                }
                if file.isSubagent {
                    let agent = file.agent ?? ""
                    agents[agent, default: UsageGroup(id: agent, name: agent)].add(call, provider: file.provider, cost: cost)
                }
                kinds[kind, default: UsageGroup(id: kind, name: kind)].add(call, provider: file.provider, cost: cost)

                projects[project, default: UsageGroup(id: project, name: ProjectResolver.name(project))]
                    .add(call, provider: file.provider, cost: cost)
                models[model, default: UsageGroup(id: model, name: ModelPrices.displayName(model))]
                    .add(call, provider: file.provider, cost: cost)
                // A folder that is not a git repo has no branch to show
                if !branch.isEmpty, branch != "HEAD" {
                    branches["\(project)\n\(branch)", default: UsageGroup(
                        id: "\(project)\n\(branch)", name: branch, detail: ProjectResolver.name(project)
                    )].add(call, provider: file.provider, cost: cost)
                }

                session.start = min(session.start, call.time)
                session.end = max(session.end, call.time)
                session.replies += 1
                replies += 1
                if cost != nil { session.timeline.append((call.time, price)) }
                session.kinds[kind, default: 0] += price
                session.amount.add(call, cost: cost)
                session.models[model, default: UsageAmount()].add(call, cost: cost)
                if file.isSubagent { session.subagentCost += price }
                if !branch.isEmpty, branch != "HEAD" { session.branches.insert(branch) }
            }
            if session.replies > 0 { sessions[key] = session }
            counter.count(file, session: key, from: start, to: end, isShown: isOurs)
        }

        self.kinds = Self.ranked(kinds)
        self.agents = Self.ranked(agents)
        skills = UsageCount.ranked(counter.skills)
        tools = UsageCount.ranked(counter.tools)
        commands = UsageCount.ranked(counter.commands)
        work.commits = counter.commits
        work.files = counter.files.values.sorted { ($0.sessions.count, $0.edits, $0.path) > ($1.sessions.count, $1.edits, $1.path) }
        if !firstEdits.isEmpty { work.firstEdit = firstEdits.sorted()[firstEdits.count / 2] }

        self.days = days.flatMap { day, costs in
            costs.map { provider, models in
                UsageDay(date: Date(timeIntervalSince1970: Double(day)), provider: provider, cost: models.values.reduce(0, +), models: models)
            }
        }.sorted { ($0.date, $0.provider.rawValue) < ($1.date, $1.provider.rawValue) }
        self.projects = Self.ranked(projects)
        self.branches = Self.ranked(branches)
        self.models = Self.ranked(models)
        self.sessions = sessions.values.sorted { ($0.amount.cost, $0.amount.tokens, $0.id) > ($1.amount.cost, $1.amount.tokens, $1.id) }
    }

    private static func ranked(_ groups: [String: UsageGroup]) -> [UsageGroup] {
        groups.values.sorted { ($0.amount.cost, $0.amount.tokens, $0.id) > ($1.amount.cost, $1.amount.tokens, $1.id) }
    }
}

private nonisolated struct ToolCounter {
    var tools: [String: UsageCount] = [:]
    var commands: [String: UsageCount] = [:]
    var skills: [String: UsageCount] = [:]
    var files: [String: WorkStats.EditedFile] = [:]
    var commits = 0
    private var seen = Set<UInt64>()

    /// Files have to come oldest first, copies are left out like those of a reply
    mutating func count(_ file: UsageLogFile, session: String, from start: Double, to end: Double, isShown: Bool) {
        // Numbers first and names after: a file has thousands of events and a few dozen names
        var counts: [Int: Int] = [:]
        for event in file.tools {
            guard event.kind != .compact, event.kind != .command, event.kind != .check, seen.insert(event.id).inserted,
                  isShown, event.time >= start, event.time < end else { continue }
            counts[Int(event.name) << 9 | Int(event.kind.rawValue) << 1 | (event.kind == .edit && event.part == 1 ? 1 : 0), default: 0] += 1
        }
        for (key, count) in counts {
            let name = file.strings[key >> 9]
            switch UsageToolEvent.Kind(rawValue: UInt8(key >> 1 & 0xFF)) {
            case .read: add(count, "Read", file.provider)
            case .skill:
                add(count, "Skill", file.provider)
                skills[name, default: UsageCount(id: name, name: name)].counts[file.provider, default: 0] += count
            case .agent: add(count, "Agent", file.provider)
            case .toolSearch: add(count, "ToolSearch", file.provider)
            case .tool: add(count, name, file.provider)
            case .mcp: add(count, UsageCount.server(of: name), file.provider, detail: "MCP")
            case .shell: commands[name, default: UsageCount(id: name, name: name)].counts[file.provider, default: 0] += count
            case .commit: commits += count
            case .edit:
                add(count, key & 1 == 1 ? "Write" : "Edit", file.provider)
                files[name, default: WorkStats.EditedFile(path: name)].edits += count
                files[name]?.sessions.insert(session)
            case .check, .compact, .command, nil: break
            }
        }
    }

    private mutating func add(_ count: Int, _ name: String, _ provider: ProviderType, detail: String = "") {
        let id = detail + "/" + name
        tools[id, default: UsageCount(id: id, name: name, detail: detail)].counts[provider, default: 0] += count
    }
}

nonisolated extension UsageCount {
    static func ranked(_ counts: [String: UsageCount]) -> [UsageCount] {
        counts.values.sorted { ($0.total, $1.id) > ($1.total, $0.id) }
    }

    /// "Figma" of "mcp__claude_ai_Figma__use_figma"
    static func server(of tool: String) -> String {
        let server = tool.components(separatedBy: "__").dropFirst().first ?? tool
        // Claude's desktop app gives some of its connectors only an id
        if UUID(uuidString: server) != nil { return "Connector" }
        return (server.hasPrefix("claude_ai_") ? String(server.dropFirst(10)) : server).replacingOccurrences(of: "_", with: " ")
    }
}

nonisolated extension UsageLogFile {
    private func events(in turns: [UsageTurn], at turn: Int) -> ArraySlice<UsageToolEvent> {
        let end = turn + 1 < turns.count ? Int(turns[turn + 1].firstTool) : tools.count
        return tools[Int(turns[turn].firstTool)..<max(end, Int(turns[turn].firstTool))]
    }

    func toolsUsed(in turns: [UsageTurn], at turn: Int) -> ToolsUsed {
        var used: ToolsUsed = []
        for event in events(in: turns, at: turn) {
            switch event.kind {
            case .read: used.insert(.read)
            case .edit: used.insert(.edit)
            case .mcp: used.insert(.mcp)
            case .agent: used.insert(.agent)
            case .toolSearch: used.insert(.search)
            case .tool: used.formUnion(.of(strings[Int(event.name)]))
            case .skill, .command, .compact, .shell, .check, .commit: break
            }
        }
        return used
    }

    /// When the first edit came, and each stretch from an edit to the next one of the same file after
    /// something was run
    func edits(in turns: [UsageTurn], at turn: Int) -> (first: Double?, redone: [(from: Double, to: Double)]) {
        var first: Double?
        var redone: [(from: Double, to: Double)] = []
        var checks = 0
        var lastEdit: [Int32: (checks: Int, time: Double)] = [:]
        for event in events(in: turns, at: turn) {
            if event.kind == .check { checks += 1 }
            guard event.kind == .edit else { continue }
            if first == nil { first = event.time }
            if let last = lastEdit.updateValue((checks, event.time), forKey: event.name), last.checks < checks {
                redone.append((last.time, event.time))
            }
        }
        return (first, redone)
    }
}

/// From the folder a session ran in to its project. A git worktree counts for its main repo.
nonisolated struct ProjectResolver {
    private var known: [String: String] = [:]

    mutating func project(of folder: String) -> String {
        if let project = known[folder] { return project }
        let project = Self.resolve(folder)
        known[folder] = project
        return project
    }

    static func name(_ project: String) -> String {
        if project.isEmpty { return "" }
        return project == NSHomeDirectory() ? "~" : (project as NSString).lastPathComponent
    }

    private static func resolve(_ folder: String) -> String {
        // Claude Code's own worktrees, which are usually gone by now
        if let range = folder.range(of: "/.claude/worktrees/") { return String(folder[..<range.lowerBound]) }
        // In a worktree .git is a file that points at the main repo
        guard let link = try? String(contentsOfFile: folder + "/.git", encoding: .utf8),
              link.hasPrefix("gitdir: "), let range = link.range(of: "/.git/worktrees/") else { return folder }
        return String(link[link.index(link.startIndex, offsetBy: 8)..<range.lowerBound])
    }
}
