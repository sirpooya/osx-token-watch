//
//  InsightsSettingsView.swift
//  TokenWatch
//
//  The Insights tab: where the usage went, the most expensive sessions, and what is wasted. All of it
//  comes from the session files on this Mac.
//

import SwiftUI

struct InsightsSettingsView: View {
    private enum Page: Hashable { case usage, sessions, results, waste }

    @ObservedObject private var store = InsightsStore.shared
    @State private var page = Page.usage
    @State private var period = InsightsPeriod.days7
    @State private var isSharing = false

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                header

                if let report = report, page != .waste || store.waste != nil {
                    switch page {
                    case .usage:
                        UsagePage(report: report, period: period, isOneProject: store.project != nil) { column in
                            store.select(column: column)
                            page = .sessions
                        }
                        // Always the whole year, so it sits apart from what the period menu changes. Kept per
                        // day and not per project, so it has nothing to say about one of them.
                        if store.project == nil, store.activity.contains(where: { $0.total > 0 }) {
                            SettingSection(icon: "", title: L.Insights.activity) { ActivityHeatmap(weeks: store.activity) }
                        }
                    case .sessions: SessionsPage(sessions: report.sessions, column: store.column) { store.select(column: nil) }
                    case .results: ResultsPage(report: report, history: reports[.days90], outcomes: store.outcomes)
                    case .waste: WastePage(findings: store.waste ?? [])
                    }
                } else {
                    // A day or a project only takes a moment
                    reading.opacity(store.progress == nil ? 0 : 1)
                }
            }
            .padding()
        }
        .onAppear { store.refresh() }
        .sheet(isPresented: $isSharing) {
            // Always of everything: which project it is about does not belong in a public picture
            if let report = store.reports[period] {
                ShareSheet(figures: ShareCard.Figures(report: report, period: title(of: period), activity: store.activity))
            }
        }
        .onChange(of: period) { _ in store.select(column: nil) }
    }

    /// On one line, or with the menus under the pages where the words are longer (German, French)
    private var header: some View {
        ViewThatFits(in: .horizontal) {
            HStack {
                pages
                if page == .waste {
                    Spacer(minLength: 0)
                    // A shorter look back would call everything unused
                    Text(L.History.range30d)
                        .font(.system(size: 13))
                        .foregroundColor(.secondary)
                } else {
                    // About as wide as "All Projects". The name of a project can be longer and is cut.
                    projectMenu
                        .padding(.trailing, 4)
                        .frame(idealWidth: 88, maxWidth: .infinity, alignment: .trailing)
                    periodMenu
                    shareButton
                }
            }
            .padding(.trailing, SettingSection<EmptyView>.rowInset)
            VStack(alignment: .leading, spacing: 10) {
                pages
                HStack {
                    projectMenu
                    Spacer(minLength: 0)
                    if page != .waste {
                        periodMenu
                        shareButton
                    }
                }
                // The hover capsule of a menu reaches 9 points further out than its text
                .padding(.leading, SettingSection<EmptyView>.rowInset - 9)
                .padding(.trailing, SettingSection<EmptyView>.rowInset)
            }
        }
    }

    private var shareButton: some View {
        Button { isSharing = true } label: {
            Image(systemName: "square.and.arrow.up")
                .font(.system(size: 13))
                .foregroundColor(.secondary)
                .frame(width: 20, height: 20)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusable(false)
        .disabled((store.reports[period]?.total.tokens ?? 0) == 0 || store.activity.isEmpty)
        .help(L.Share.title)
        .accessibilityLabel(L.Share.title)
    }

    private var pages: some View {
        SettingSegments(options: [
            (.usage, L.Insights.usage), (.sessions, L.Insights.sessions), (.results, L.Insights.results), (.waste, L.Insights.waste)
        ], selection: $page)
    }

    @ViewBuilder private var projectMenu: some View {
        if !projects.isEmpty {
            SettingMenu(title: projectTitle, selection: project, canShrink: true) {
                Text(L.Insights.allProjects).tag(String?.none)
                Divider()
                ForEach(projects) { Text(name(of: $0)).tag(String?.some($0.id)) }
            }
            .help(projectTitle)
        }
    }

    private var periodMenu: some View {
        SettingMenu(title: title(of: period), selection: $period) {
            ForEach(InsightsPeriod.allCases, id: \.self) { Text(title(of: $0)).tag($0) }
        }
    }

    /// The waste is about the whole setup and does not wait for a project
    private var report: InsightsReport? {
        if page == .sessions, store.column != nil { return store.columnReport }
        return reports[period]
    }

    private var reports: [InsightsPeriod: InsightsReport] {
        store.project == nil || page == .waste ? store.reports : store.projectReports
    }

    // MARK: - Projects

    /// Those of the longest period, most expensive first
    private var projects: [UsageGroup] {
        (store.reports[.days30]?.projects ?? []).filter { !$0.id.isEmpty }
    }

    private var project: Binding<String?> {
        Binding { store.project } set: { store.select(project: $0) }
    }

    private var projectTitle: String {
        store.project.map { InsightsFormat.project(ProjectResolver.name($0)) } ?? L.Insights.allProjects
    }

    /// With its parent folder when another project has the same name
    private func name(of project: UsageGroup) -> String {
        let name = InsightsFormat.project(project.name)
        guard projects.contains(where: { $0.name == project.name && $0.id != project.id }) else { return name }
        return "\(((project.id as NSString).deletingLastPathComponent as NSString).lastPathComponent)/\(name)"
    }

    private var reading: some View {
        VStack(spacing: 10) {
            ProgressView(value: store.progress ?? 0)
                .frame(width: 180)
            Text(L.Insights.reading)
                .font(.system(size: 12))
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity, minHeight: 280)
    }

    private func title(of period: InsightsPeriod) -> String {
        switch period {
        case .today: return L.Insights.today
        case .days7: return L.History.range7d
        case .month: return L.Insights.month
        case .days30: return L.History.range30d
        case .days90: return L.Insights.days90
        }
    }
}

// MARK: - Usage

private struct UsagePage: View {
    private enum Grouping: Hashable { case project, branch, model, kind, agent }
    private enum Counting: Hashable { case tool, skill, command }

    let report: InsightsReport
    let period: InsightsPeriod
    let isOneProject: Bool
    /// A click on a bar of the chart
    let open: (DateInterval) -> Void
    @State private var grouping = Grouping.project
    @State private var counting = Counting.tool
    @State private var openModel: String?
    @State private var showsAll = false
    @State private var showsAllCounts = false

    private static let preview = 6
    private static let most = 40

    /// One project has no list of projects to show
    private var shownGrouping: Grouping { isOneProject && grouping == .project ? .branch : grouping }

    private var groupings: [(Grouping, String)] {
        let all = [(Grouping.project, L.Insights.project), (.branch, L.Insights.branch), (.model, L.Insights.model),
                   (.kind, L.Insights.kind), (.agent, L.Insights.agents)]
        return isOneProject ? Array(all.dropFirst()) : all
    }

    private var groups: [UsageGroup] {
        switch shownGrouping {
        case .project: return report.projects
        case .branch: return report.branches
        case .model: return report.models
        case .kind: return report.kinds.map { group in
            var group = group
            group.name = L.Insights.kind(group.id)
            return group
        }
        case .agent: return report.agents.map { group in
            var group = group
            if group.name.isEmpty { group.name = L.Insights.agentWithoutType }
            return group
        }
        }
    }

    /// Tools and programs are counted and have no cost of their own
    private var counts: [UsageCount] {
        switch counting {
        case .tool: return report.tools
        case .skill: return report.skills
        case .command: return report.commands
        }
    }

    var body: some View {
        if report.total.tokens == 0 {
            InsightsEmpty(text: L.Insights.noUsage)
            // Recorded by the app itself, so there can be some without any logs
            if !isOneProject { LimitsCard(period: period) }
        } else {
            VStack(alignment: .leading, spacing: 6) {
                AccountCard {
                    UsageChart(report: report, period: period, open: open)
                    SettingSectionDivider()
                    HStack(spacing: 0) {
                        if period != .today {
                            StatTile(name: L.Insights.dailyAverage, value: InsightsFormat.cost(dailyAverage))
                        }
                        StatTile(name: L.Insights.sessions, value: report.sessions.count.formatted())
                        StatTile(name: L.Insights.prompts, value: report.work.prompts.formatted())
                        StatTile(name: L.Insights.replies, value: report.replies.formatted())
                    }
                }
                Text(L.Insights.priceHint)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 12)
            }

            if !isOneProject { LimitsCard(period: period) }

            AccountCard {
                SettingSegments(options: groupings, selection: Binding { shownGrouping } set: { grouping = $0 })

                if groups.isEmpty { nothing(shownGrouping == .branch ? L.Insights.noBranches : L.Insights.noneInPeriod) }
                ForEach(showsAll ? groups : Array(groups.prefix(Self.preview))) { group in
                    if shownGrouping == .model {
                        let isOpen = openModel == group.id
                        Button { openModel = isOpen ? nil : group.id } label: {
                            GroupRow(group: group, largest: groups[0].amount, showsDetail: false, isOpen: isOpen)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .focusable(false)
                        if isOpen { ModelDetails(amount: group.amount, kinds: report.modelKinds[group.id] ?? [:]) }
                    } else {
                        GroupRow(group: group, largest: groups[0].amount, showsDetail: !isOneProject)
                    }
                }
                if groups.count > Self.preview { ShowAllButton(count: groups.count, isOn: $showsAll) }
            }
            .onChange(of: grouping) { _ in showsAll = false }

            if report.total.cost > 0 {
                SettingSection(icon: "", title: L.Insights.tokenCost) { TokenCostCard(amount: report.total) }
            }
            if !isOneProject, report.projects.count > 1 {
                SettingSection(icon: "", title: L.Insights.flow) { FlowCard(report: report) }
            }

            if let comparison = report.comparison {
                let changes = isOneProject ? comparison.models : comparison.projects
                if !changes.isEmpty {
                    SettingSection(icon: "", title: L.Insights.changes, hint: period == .month ? L.Insights.comparedMonth : L.Insights.compared(days: period.days())) {
                        ChangesCard(changes: changes)
                    }
                }
            }
            if !report.tools.isEmpty {
                AccountCard {
                    SettingSegments(options: [
                        (.tool, L.Insights.tools), (.skill, L.Insights.skills), (.command, L.Insights.commands)
                    ], selection: $counting)
                    if counts.isEmpty { nothing(L.Insights.noneInPeriod) }
                    ForEach(counts.prefix(showsAllCounts ? Self.most : Self.preview)) { count in
                        CountRow(count: count, largest: counts[0].total)
                    }
                    if counts.count > Self.preview { ShowAllButton(count: min(counts.count, Self.most), isOn: $showsAllCounts) }
                }
                .onChange(of: counting) { _ in showsAllCounts = false }
            }
            // One day has nothing to compare its hours with, and the chart already shows them
            if period != .today {
                SettingSection(icon: "", title: L.Insights.busyHours) { BusyHours(hours: report.hours) }
            }
        }
    }

    // MARK: - Figures of a day

    private var dailyAverage: Double {
        let start = max(period.start(), Calendar.current.startOfDay(for: report.reach ?? .distantPast))
        let days = Calendar.current.dateComponents([.day], from: start, to: Date()).day ?? 0
        return report.total.cost / Double(days + 1)
    }

    private func nothing(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 12))
            .foregroundColor(.secondary)
    }
}

private struct ShowAllButton: View {
    let count: Int
    @Binding var isOn: Bool

    var body: some View {
        Button(isOn ? L.Insights.showLess : L.Insights.showAll(count)) { isOn.toggle() }
            .buttonStyle(.plain)
            .font(.system(size: 12))
            .foregroundColor(.secondary)
    }
}

/// A name and a figure, in the details of a session or a model
private struct DetailLine: View {
    let name: String
    let value: String

    init(_ name: String, _ value: String) {
        self.name = name
        self.value = value
    }

    var body: some View {
        HStack {
            Text(name).foregroundColor(.secondary)
            Spacer(minLength: 12)
            Text(value).monospacedDigit().lineLimit(1).truncationMode(.middle)
        }
        .font(.system(size: 11))
    }
}

/// The four kinds of token with what they cost, or only their number for a model without a price
private struct TokenLines: View {
    let amount: UsageAmount

    var body: some View {
        line(L.Insights.input, amount.input, amount.parts.input)
        line(L.Insights.output, amount.output, amount.parts.output)
        line(L.Insights.cacheRead, amount.cacheRead, amount.parts.cacheRead)
        // Codex does not report any
        if amount.cacheWrite > 0 { line(L.Insights.cacheWrite, amount.cacheWrite, amount.parts.cacheWrite) }
    }

    private func line(_ name: String, _ tokens: Int, _ cost: Double) -> DetailLine {
        DetailLine(name, InsightsFormat.tokens(tokens) + (amount.cost > 0 ? " · " + InsightsFormat.cost(cost) : ""))
    }
}

/// Under a model that was clicked: its tokens, and what it was used for
private struct ModelDetails: View {
    let amount: UsageAmount
    let kinds: [String: Double]

    var body: some View {
        VStack(spacing: 6) {
            TokenLines(amount: amount)
            let top = kinds.filter { $0.value > 0 }.sorted { ($0.value, $0.key) > ($1.value, $1.key) }.prefix(4)
            if !top.isEmpty {
                SettingSectionDivider()
                ForEach(top, id: \.key) { DetailLine(L.Insights.kind($0.key), InsightsFormat.cost($0.value)) }
            }
        }
        .padding(.leading, 12)
        .padding(.bottom, 4)
    }
}

struct StatTile: View {
    let name: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.system(size: 15, weight: .medium).monospacedDigit())
            Text(name)
                .font(.system(size: 11))
                .foregroundColor(.secondary)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// Name and cost over a bar, against the largest one in the list
private struct GroupRow: View {
    let group: UsageGroup
    let largest: UsageAmount
    let showsDetail: Bool
    /// Nil when there is nothing to open
    var isOpen: Bool?

    /// Without a price the tokens are all there is to compare
    private var fraction: Double {
        if largest.cost > 0 { return group.amount.cost / largest.cost }
        return Double(group.amount.tokens) / Double(max(1, largest.tokens))
    }

    var body: some View {
        VStack(spacing: 5) {
            HStack(spacing: 5) {
                Text(InsightsFormat.project(group.name))
                    .lineLimit(1)
                    .truncationMode(.middle)
                if showsDetail, !group.detail.isEmpty {
                    Text(InsightsFormat.project(group.detail))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .layoutPriority(-1)
                }
                Spacer(minLength: 8)
                AmountText(amount: group.amount)
                if let isOpen { Disclosure(isOpen: isOpen) }
            }
            .font(.system(size: 12))

            ProviderBar(fraction: fraction, amounts: group.costs)
        }
        .help(InsightsFormat.breakdown(group.amount))
    }
}

/// How often a tool or program was used, against the one used most
private struct CountRow: View {
    let count: UsageCount
    let largest: Int

    var body: some View {
        VStack(spacing: 5) {
            HStack(spacing: 5) {
                Text(count.name)
                    .lineLimit(1)
                    .truncationMode(.middle)
                if !count.detail.isEmpty { Text(count.detail).foregroundColor(.secondary) }
                Spacer(minLength: 8)
                Text("\(count.total.formatted())×")
                    .monospacedDigit()
                    .foregroundColor(.secondary)
            }
            .font(.system(size: 12))
            ProviderBar(fraction: Double(count.total) / Double(max(1, largest)), amounts: count.counts.mapValues(Double.init))
        }
    }
}

/// One bar with Claude's part and Codex's next to each other, the one with nothing left out
struct ProviderBar: View {
    let fraction: Double
    let amounts: [ProviderType: Double]

    private var parts: [(provider: ProviderType, share: Double)] {
        let total = amounts.values.reduce(0, +)
        return [ProviderType.claude, .codex].compactMap { provider in
            guard let amount = amounts[provider] else { return nil }
            let share = total > 0 ? amount / total : 1 / Double(amounts.count)
            return share > 0.01 ? (provider, share) : nil
        }
    }

    var body: some View {
        GeometryReader { proxy in
            Capsule().fill(Color.primary.opacity(0.07))
            HStack(spacing: 2) {
                ForEach(parts, id: \.provider) { part in
                    Rectangle()
                        .fill(InsightsFormat.color(part.provider))
                        .frame(width: max(2, proxy.size.width * fraction * part.share - (parts.count > 1 ? 1 : 0)))
                }
            }
            .clipShape(Capsule())
        }
        .frame(height: 5)
    }
}

/// The cost, or the tokens when the model has no known price
private struct AmountText: View {
    let amount: UsageAmount

    var body: some View {
        Text(amount.cost == 0 && amount.unpriced > 0
             ? L.Insights.tokens(InsightsFormat.tokens(amount.tokens)) : InsightsFormat.cost(amount.cost))
            .monospacedDigit()
            .foregroundColor(.secondary)
            .fixedSize()
    }
}

private struct Disclosure: View {
    let isOpen: Bool

    var body: some View {
        Image(systemName: "chevron.right")
            .font(.system(size: 9, weight: .semibold))
            .foregroundColor(.secondary)
            .rotationEffect(.degrees(isOpen ? 90 : 0))
    }
}

// MARK: - Sessions

private struct SessionsPage: View {
    private enum Order: CaseIterable { case cost, newest, tokens, prompts }

    /// Most expensive first
    let sessions: [UsageSession]
    /// Only those of one day or hour
    let column: DateInterval?
    let clear: () -> Void
    @State private var opened: String?
    @State private var search = ""
    @State private var order = Order.cost
    @State private var showsAll = false

    private static let preview = 20

    /// What a session here usually costs, to hold one against
    private var usual: Double {
        let costs = sessions.map(\.amount.cost).filter { $0 > 0 }.sorted()
        return costs.count < 5 ? 0 : costs[costs.count / 2]
    }

    /// Every word has to be in the title, project, branch, model or provider
    private var found: [UsageSession] {
        let words = search.split(whereSeparator: \.isWhitespace)
        let found = words.isEmpty ? sessions : sessions.filter { session in
            let models = session.models.keys.map(ModelPrices.displayName)
            let text = ([title(of: session), InsightsFormat.project(session.project), InsightsFormat.name(session.provider)] + session.branches + models)
                .joined(separator: " ")
            return words.allSatisfy { text.localizedStandardContains($0) }
        }
        switch order {
        case .cost: return found
        case .newest: return found.sorted { ($0.end, $0.id) > ($1.end, $1.id) }
        case .tokens: return found.sorted { ($0.amount.tokens, $0.id) > ($1.amount.tokens, $1.id) }
        case .prompts: return found.sorted { ($0.promptTimes.count, $0.id) > ($1.promptTimes.count, $1.id) }
        }
    }

    var body: some View {
        if let column {
            HStack {
                Button(action: clear) {
                    HStack(spacing: 5) {
                        Text(InsightsFormat.label(column))
                        Image(systemName: "xmark").font(.system(size: 8, weight: .bold)).foregroundColor(.secondary)
                    }
                    .font(.system(size: 12, weight: .medium))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(Color.primary.opacity(0.07)))
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .focusable(false)
                Spacer()
                Text(InsightsFormat.cost(sessions.reduce(0) { $0 + $1.amount.cost }))
                    .font(.system(size: 13).monospacedDigit())
                    .foregroundColor(.secondary)
                    .padding(.trailing, SettingSection<EmptyView>.rowInset)
            }
        }
        if sessions.isEmpty {
            InsightsEmpty(text: L.Insights.noUsage)
        } else {
            HStack(spacing: 12) {
                SearchField(prompt: L.Insights.searchSessions, text: $search)
                SettingMenu(title: name(of: order), selection: $order) {
                    ForEach(Order.allCases, id: \.self) { Text(name(of: $0)).tag($0) }
                }
                .padding(.trailing, SettingSection<EmptyView>.rowInset)
            }
            let found = found
            if found.isEmpty {
                InsightsEmpty(text: L.Insights.noResults)
            } else {
                AccountCard {
                    let shown = showsAll ? found : Array(found.prefix(Self.preview))
                    // Lazy: three months can have a thousand of them
                    LazyVStack(alignment: .leading, spacing: 12) {
                        ForEach(shown) { session in
                            VStack(spacing: 12) {
                                if session.id != shown.first?.id { SettingSectionDivider() }
                                SessionRow(session: session, title: title(of: session), usual: usual, isOpen: opened == session.id) {
                                    opened = opened == session.id ? nil : session.id
                                }
                            }
                        }
                    }
                    if found.count > Self.preview {
                        SettingSectionDivider()
                        ShowAllButton(count: found.count, isOn: $showsAll)
                    }
                }
            }
        }
    }

    private func title(of session: UsageSession) -> String {
        session.title.isEmpty ? L.Insights.untitled : session.title
    }

    private func name(of order: Order) -> String {
        switch order {
        case .cost: return L.Insights.mostExpensive
        case .newest: return L.Insights.newest
        case .tokens: return L.Insights.mostTokens
        case .prompts: return L.Insights.mostPrompts
        }
    }
}

/// A capsule like the segments above it
private struct SearchField: View {
    let prompt: String
    @Binding var text: String

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(.secondary)
                .accessibilityHidden(true)
            TextField(prompt, text: $text)
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .onExitCommand { text = "" }
            if !text.isEmpty {
                Button { text = "" } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                }
                .buttonStyle(.plain)
                .focusable(false)
                .accessibilityLabel(L.Insights.clearSearch)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(Capsule().fill(Color.primary.opacity(0.05)))
    }
}

private struct SessionRow: View {
    let session: UsageSession
    let title: String
    let usual: Double
    let isOpen: Bool
    let toggle: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button(action: toggle) {
                HStack(spacing: 8) {
                    if let mark = session.provider == .codex ? ImageHelper.createCodexMark(size: 14) : ImageHelper.createClaudeMark(size: 14) {
                        Image(nsImage: mark)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title)
                            .font(.system(size: 13))
                            .lineLimit(1)
                        Text([InsightsFormat.project(session.project), day(session.end)].filter { !$0.isEmpty }.joined(separator: " · "))
                            .font(.system(size: 11))
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 8)
                    AmountText(amount: session.amount)
                        .font(.system(size: 13))
                    Disclosure(isOpen: isOpen)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .focusable(false)
            .accessibilityAddTraits(isOpen ? .isSelected : [])

            if isOpen { SessionDetails(session: session, usual: usual).padding(.leading, 22) }
        }
    }

    private func day(_ time: Double) -> String {
        Date(timeIntervalSince1970: time).formatted(.dateTime.month(.abbreviated).day())
    }
}

private struct SessionDetails: View {
    let session: UsageSession
    let usual: Double
    /// The first words of its prompts, read from its file only now
    @State private var texts: [Double: String]?

    private static let shownPrompts = 3

    var body: some View {
        let prompts = session.prompts
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 0) {
                StatTile(name: L.Insights.prompts, value: session.promptTimes.count.formatted())
                StatTile(name: L.Insights.replies, value: session.replies.formatted())
                StatTile(name: L.Insights.duration, value: InsightsFormat.duration(session.end - session.start))
                if usual > 0 { StatTile(name: L.Insights.usual, value: InsightsFormat.times(session.amount.cost / usual)).help(L.Insights.usualHelp) }
            }
            .padding(.bottom, 4)
            if session.timeline.count > 1 { SessionTimeline(session: session).padding(.bottom, 4) }
            if let verdict = session.verdict {
                Text(InsightsFormat.text(verdict))
                    .font(.system(size: 11))
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.bottom, 2)
            }
            if prompts.count > 1 {
                SettingSectionDivider()
                Text(L.Insights.topPrompts).font(.system(size: 11)).foregroundColor(.secondary)
                let top = prompts.enumerated().sorted { $0.element.cost > $1.element.cost }.prefix(Self.shownPrompts).filter { $0.element.cost > 0 }
                ForEach(top, id: \.offset) { place, prompt in
                    let text = texts?[prompt.time] ?? ""
                    HStack(spacing: 6) {
                        Text("\(place + 1)").foregroundColor(.secondary).monospacedDigit()
                        Text(text.isEmpty ? Date(timeIntervalSince1970: prompt.time).formatted(.dateTime.month(.abbreviated).day().hour().minute()) : text)
                            .lineLimit(1)
                            .help(text)
                        Spacer(minLength: 8)
                        Text(InsightsFormat.cost(prompt.cost)).monospacedDigit()
                    }
                    .font(.system(size: 11))
                }
            }
            SettingSectionDivider()
            ForEach(session.models.sorted { $0.value.cost > $1.value.cost }, id: \.key) { model, amount in
                DetailLine(ModelPrices.displayName(model), InsightsFormat.cost(amount.cost))
            }
            if session.subagentCost > 0 { DetailLine(L.Insights.subagents, InsightsFormat.cost(session.subagentCost)) }
            SettingSectionDivider()
            TokenLines(amount: session.amount)
            SettingSectionDivider()
            let kinds = session.kinds.filter { $0.value > 0 }.sorted { ($0.value, $0.key) > ($1.value, $1.key) }.prefix(3)
            if !kinds.isEmpty { DetailLine(L.Insights.kind, kinds.map { L.Insights.kind($0.key) }.joined(separator: ", ")) }
            if !session.branches.isEmpty { DetailLine(L.Insights.branch, session.branches.sorted().joined(separator: ", ")) }
        }
        .task {
            let (paths, provider) = (session.paths, session.provider)
            texts = await Task.detached(priority: .userInitiated) {
                paths.reduce(into: [:]) { $0.merge(UsageLogReader.prompts(in: $1, provider: provider)) { first, _ in first } }
            }.value
        }
    }
}

/// When the session spent its money, from its first reply to its last
private struct SessionTimeline: View {
    let session: UsageSession
    private static let columns = 48

    var body: some View {
        let steps = session.steps(Self.columns)
        let highest = max(steps.max() ?? 0, .leastNonzeroMagnitude)
        VStack(spacing: 4) {
            HStack(alignment: .bottom, spacing: 2) {
                ForEach(steps.indices, id: \.self) { step in
                    // Nothing spent stays a dot, so a break in the session shows as one
                    UnevenRoundedRectangle(topLeadingRadius: 1.5, topTrailingRadius: 1.5)
                        .fill(steps[step] > 0 ? InsightsFormat.color(session.provider) : Color.primary.opacity(0.12))
                        .frame(height: steps[step] > 0 ? max(2, 40 * steps[step] / highest) : 1)
                }
            }
            .frame(height: 40, alignment: .bottom)
            HStack {
                Text(time(session.start))
                Spacer()
                Text(time(session.end))
            }
            .font(.system(size: 10))
            .foregroundColor(.secondary)
        }
        .accessibilityHidden(true)
    }

    private func time(_ time: Double) -> String {
        Date(timeIntervalSince1970: time).formatted(.dateTime.month(.abbreviated).day().hour().minute())
    }
}

// MARK: - Waste

private struct WastePage: View {
    let findings: [WasteFinding]

    var body: some View {
        if findings.isEmpty {
            InsightsEmpty(text: L.Insights.noWaste)
        } else {
            ForEach(findings) { WasteCard(finding: $0) }
        }
    }
}

private struct WasteCard: View {
    let finding: WasteFinding
    @State private var isCopied = false

    private static let preview = 4
    private static let chips = 12

    /// Some findings measure each item, the others only name them
    private var hasCounts: Bool { finding.items.contains { $0.count > 0 } }

    var body: some View {
        AccountCard {
            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text(L.Insights.wasteTitle(finding.kind.rawValue))
                        .font(.system(size: 13, weight: .medium))
                    Spacer(minLength: 8)
                    Text(L.Insights.aboutTokens(InsightsFormat.tokens(finding.tokens)))
                        .font(.system(size: 12).monospacedDigit())
                        .foregroundColor(.secondary)
                }
                Text(L.Insights.wasteDetail(finding.kind.rawValue))
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if hasCounts {
                VStack(spacing: 9) {
                    ForEach(finding.items.prefix(Self.preview)) { bar($0) }
                }
                .font(.system(size: 12))
            } else {
                WrappingRow {
                    ForEach(finding.items.prefix(Self.chips)) { item in
                        Text(item.name)
                            .font(.system(size: 11))
                            .lineLimit(1)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(Color.primary.opacity(0.06)))
                    }
                }
            }

            let hidden = finding.items.dropFirst(hasCounts ? Self.preview : Self.chips)
            if !hidden.isEmpty || !finding.fix.isEmpty {
                HStack {
                    if !hidden.isEmpty {
                        Text(L.Insights.more(hidden.count))
                            .font(.system(size: 11))
                            .foregroundColor(.secondary)
                            .help(hidden.map(\.name).joined(separator: ", "))
                    }
                    Spacer()
                    if !finding.fix.isEmpty {
                        Button(isCopied ? L.WebLogin.linkCopied : (finding.isCommand ? L.Insights.copyCommand : L.Insights.copyPrompt), action: copy)
                            .controlSize(.small)
                            .help(finding.fix)
                    }
                }
            }
        }
    }

    private func bar(_ item: WasteFinding.Item) -> some View {
        VStack(spacing: 5) {
            HStack {
                Text(item.name).lineLimit(1).truncationMode(.middle)
                Spacer(minLength: 8)
                Text(finding.kind == .longInstructions ? L.Insights.tokens(InsightsFormat.tokens(item.count)) : "\(item.count.formatted())×")
                    .monospacedDigit()
                    .foregroundColor(.secondary)
            }
            GeometryReader { proxy in
                Capsule().fill(Color.primary.opacity(0.07))
                Capsule()
                    .fill(InsightsFormat.color(item.provider))
                    .frame(width: max(5, proxy.size.width * Double(item.count) / Double(max(1, finding.items[0].count))))
            }
            .frame(height: 5)
        }
    }

    /// Only copies: what changes on this Mac stays the user's call
    private func copy() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(finding.fix, forType: .string)
        isCopied = true
        Task {
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            isCopied = false
        }
    }
}

/// Items one after another, onto the next line when they no longer fit
private struct WrappingRow: Layout {
    var spacing: CGFloat = 5

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        let frames = frames(subviews, width: width)
        return CGSize(width: proposal.width ?? frames.map(\.maxX).max() ?? 0, height: frames.map(\.maxY).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (subview, frame) in zip(subviews, frames(subviews, width: bounds.width)) {
            subview.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), proposal: ProposedViewSize(frame.size))
        }
    }

    private func frames(_ subviews: Subviews, width: CGFloat) -> [CGRect] {
        var next = CGPoint.zero
        var lineHeight: CGFloat = 0
        return subviews.map { subview in
            var size = subview.sizeThatFits(.unspecified)
            size.width = min(size.width, width)
            if next.x > 0, next.x + size.width > width {
                next = CGPoint(x: 0, y: next.y + lineHeight + spacing)
                lineHeight = 0
            }
            defer { next.x += size.width + spacing }
            lineHeight = max(lineHeight, size.height)
            return CGRect(origin: next, size: size)
        }
    }
}

// MARK: - Shared

struct InsightsEmpty: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 12))
            .foregroundColor(.secondary)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity, minHeight: 200)
    }
}

enum InsightsFormat {
    static func cost(_ value: Double, isAxis: Bool = false) -> String { ShortFigure.cost(value, isAxis: isAxis) }

    /// "+$44.20"
    static func difference(_ value: Double) -> String { (value < 0 ? "-" : "+") + cost(abs(value)) }

    /// "+12%", and "14×" once a percentage says little
    static func change(from before: Double, to now: Double) -> String {
        let ratio = now / before
        if ratio >= 10 { return "\(Int(ratio.rounded()))×" }
        let percent = Int(((ratio - 1) * 100).rounded())
        return "\(percent > 0 ? "+" : "")\(percent)%"
    }

    static func tokens(_ value: Int) -> String { ShortFigure.tokens(value) }

    static func percent(_ share: Double) -> String { "\(Int((share * 100).rounded()))%" }

    /// "3.2×", "14×"
    static func times(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(value < 10 ? 1 : 0)).locale(Locale(identifier: "en_US"))) + "×"
    }

    static func duration(_ seconds: Double) -> String {
        if seconds >= 86_400 { return Duration.seconds(seconds).formatted(.units(allowed: [.days, .hours], width: .narrow)) }
        return seconds < 60 ? Duration.seconds(seconds).formatted(.units(allowed: [.seconds], width: .narrow))
            : Duration.seconds(seconds).formatted(.units(allowed: [.hours, .minutes], width: .narrow))
    }

    /// "Fri, Dec 18", with the time for an hour
    static func label(_ column: DateInterval) -> String {
        let day = column.start.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
        return column.duration > 4_000 ? day : day + ", " + column.start.formatted(.dateTime.hour().minute())
    }

    static func text(_ verdict: SessionVerdict) -> String {
        switch verdict {
        case .onePrompt(let number, let cost, let share): return L.Insights.onePrompt(number, cost: Self.cost(cost), share: percent(share))
        case .rereading(let cost, let share): return L.Insights.rereading(cost: Self.cost(cost), share: percent(share))
        }
    }

    static func text(_ note: InsightsNote) -> String {
        switch note {
        case .busyToday(let times, let weekday):
            return L.Insights.noteToday(times: Self.times(times), day: Calendar.current.weekdaySymbols[weekday - 1])
        case .bigSession(let title, let share): return L.Insights.noteSession(title.isEmpty ? L.Insights.untitled : title, share: percent(share))
        case .littleCache(let share): return L.Insights.noteCache(percent(share))
        case .oftenEditedAgain(let share): return L.Insights.noteEditedAgain(percent(share))
        case .simpleWork(let cost, let cheaper, let models):
            return L.Insights.noteSimple(cost: Self.cost(cost), cheaper: Self.cost(cheaper), models: ListFormatter.localizedString(byJoining: models))
        }
    }

    static func breakdown(_ amount: UsageAmount) -> String {
        [(L.Insights.input, amount.input), (L.Insights.output, amount.output),
         (L.Insights.cacheRead, amount.cacheRead), (L.Insights.cacheWrite, amount.cacheWrite)]
            .map { "\($0): \(tokens($1))" }.joined(separator: "\n")
    }

    /// The colours of the two sign in buttons
    static func color(_ provider: ProviderType) -> Color {
        provider == .codex ? Color(nsColor: .systemBlue) : UsageColorScheme.brand
    }

    /// Sessions opened in the home folder itself have no project name
    static func project(_ name: String) -> String { name == "~" ? L.Insights.homeFolder : name }

    static func name(_ provider: ProviderType) -> String { provider == .codex ? "Codex" : "Claude" }
}
