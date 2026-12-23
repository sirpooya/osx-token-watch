//
//  WidgetViews.swift
//  TokenWatchWidget
//
//  Every colour here follows light and dark mode, and the tinted look macOS gives widgets behind windows.
//

import AppIntents
import SwiftUI
import WidgetKit

// MARK: - Limits

/// One limit as a ring, with when it resets
struct LimitView: View {
    let snapshot: WidgetSnapshot
    let date: Date
    let id: String?

    var body: some View {
        if let limit = snapshot.limits.first(where: { $0.id == id }) ?? snapshot.limits.first {
            VStack(spacing: 0) {
                WidgetTitle(provider: limit.provider)
                Spacer(minLength: 4)
                RingView(limit: limit, percentage: snapshot.percentage(of: limit, at: date))
                    .frame(width: 80, height: 80)
                Spacer(minLength: 4)
                Text([limit.title, snapshot.timeLeft(of: limit, at: date)].compactMap { $0 }.joined(separator: " · "))
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
        } else {
            WidgetEmpty(text: snapshot.words.empty)
        }
    }
}

/// One account's limits as bars, or several accounts next to each other when none was chosen
struct LimitsView: View {
    let snapshot: WidgetSnapshot
    let date: Date
    let account: String?
    @Environment(\.widgetFamily) private var family

    var body: some View {
        let accounts = snapshot.shown(account, atMost: family == .systemSmall ? 1 : family == .systemMedium ? 2 : 4)
        if accounts.isEmpty {
            WidgetEmpty(text: snapshot.words.empty)
        } else if accounts.count == 1 || (family == .systemLarge && accounts.count == 2) {
            // Room for the whole width each, with the time left
            VStack(spacing: 28) {
                ForEach(accounts) {
                    AccountLimits(snapshot: snapshot, date: date, account: $0, isWide: family != .systemSmall,
                                  rows: family == .systemLarge && accounts.count == 1 ? 6 : 3)
                }
                if family == .systemLarge { totals(account == nil ? nil : accounts[0].provider) }
            }
        } else {
            // Two next to each other, and under them the next two
            VStack(spacing: 20) {
                ForEach(Array(stride(from: 0, to: accounts.count, by: 2)), id: \.self) { row in
                    let pair = accounts[row..<min(row + 2, accounts.count)]
                    // The shorter list gets empty rows, so that the same limits are at the same height
                    let slots = min(3, pair.map { snapshot.limits(of: $0).count }.max() ?? 0)
                    HStack(alignment: .top, spacing: 22) {
                        ForEach(pair) {
                            AccountLimits(snapshot: snapshot, date: date, account: $0, isWide: false, rows: 3, slots: slots)
                        }
                        // The last of three stays as wide as the others
                        if pair.count == 1 { Color.clear }
                    }
                }
                if family == .systemLarge { totals(account == nil ? nil : accounts[0].provider) }
            }
        }
    }
    @ViewBuilder
    private func totals(_ provider: String?) -> some View {
        Spacer(minLength: 0)
        if snapshot.usage != nil {
            VStack(spacing: 7) {
                SpendLine(snapshot: snapshot, title: snapshot.words.today, spend: snapshot.spend(days: 1, provider: provider, at: date))
                SpendLine(snapshot: snapshot, title: snapshot.words.days30, spend: snapshot.spend(days: 30, provider: provider, at: date))
            }
        }
    }
}

private struct AccountLimits: View {
    let snapshot: WidgetSnapshot
    let date: Date
    let account: WidgetSnapshot.Account
    /// Room for the time left beside the title
    let isWide: Bool
    let rows: Int
    var slots = 0
    @Environment(\.widgetFamily) private var family

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            WidgetTitle(provider: account.provider, detail: account.detail)
            // The small and the medium one fill their height
            if family == .systemLarge { Color.clear.frame(height: 12) } else { Spacer(minLength: 8) }
            LimitBars(snapshot: snapshot, date: date, limits: snapshot.limits(of: account), isWide: isWide, rows: rows, slots: slots)
        }
        .frame(maxWidth: .infinity)
    }
}

private struct LimitBars: View {
    let snapshot: WidgetSnapshot
    let date: Date
    let limits: [WidgetSnapshot.Limit]
    let isWide: Bool
    let rows: Int
    var slots = 0

    var body: some View {
        VStack(spacing: isWide ? 12 : 10) {
            ForEach(limits.prefix(rows)) { bar($0) }
            if let any = limits.first {
                ForEach(min(limits.count, rows)..<max(slots, min(limits.count, rows)), id: \.self) { _ in bar(any).hidden() }
            }
        }
    }

    private func bar(_ limit: WidgetSnapshot.Limit) -> some View {
        let percentage = snapshot.percentage(of: limit, at: date)
        return VStack(spacing: 4) {
            HStack(spacing: 4) {
                Text(limit.title).fontWeight(.medium).layoutPriority(1)
                if isWide, let left = snapshot.timeLeft(of: limit, at: date) { Text("· " + left).foregroundStyle(.secondary) }
                Spacer(minLength: 2)
                Text("\(Int(percentage))%").foregroundStyle(.secondary).monospacedDigit().layoutPriority(2)
            }
            .font(.system(size: 11.5))
            .lineLimit(1)
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.primary.opacity(0.1))
                    Capsule().fill(limit.tint)
                        .frame(width: percentage > 0 ? max(5, geometry.size.width * percentage / 100) : 0)
                        .widgetAccentable()
                }
            }
            .frame(height: 5)
        }
    }
}

/// One account, with a button for each of the others
struct SwitcherView: View {
    let snapshot: WidgetSnapshot
    let date: Date
    let selected: String?
    @Environment(\.widgetFamily) private var family

    var body: some View {
        // More buttons than this do not fit beside the name
        let accounts = Array(snapshot.accounts.prefix(family == .systemSmall ? 3 : 5))
        if let account = accounts.first(where: { $0.id == selected }) ?? accounts.first {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 8) {
                    if family == .systemSmall {
                        // The buttons say which one it is too, and with three of them only they do
                        if accounts.count < 3 {
                            Text(verbatim: WidgetTitle.name(account.provider)).font(.system(size: 12, weight: .semibold)).lineLimit(1)
                        }
                        Spacer(minLength: 0)
                    } else {
                        WidgetTitle(provider: account.provider, detail: account.detail)
                    }
                    if accounts.count > 1 { buttons(accounts, selected: account) }
                }
                Spacer(minLength: 8)
                LimitBars(snapshot: snapshot, date: date, limits: snapshot.limits(of: account), isWide: family != .systemSmall,
                          rows: family == .systemMedium ? 2 : family == .systemSmall ? 3 : 4)
                if family != .systemSmall, snapshot.usage != nil { spend(account) }
            }
        } else {
            WidgetEmpty(text: snapshot.words.empty)
        }
    }

    private func buttons(_ accounts: [WidgetSnapshot.Account], selected: WidgetSnapshot.Account) -> some View {
        HStack(spacing: 0) {
            ForEach(accounts) { account in
                Button(intent: SwitchAccount(account: account.id)) {
                    ProviderMark(provider: account.provider, size: 13)
                        .opacity(account.id == selected.id ? 1 : 0.55)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 4)
                        .background { if account.id == selected.id { Capsule().fill(Color.primary.opacity(0.12)) } }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(account.name)
            }
        }
        .padding(2)
        .background(Capsule().fill(Color.primary.opacity(0.06)))
    }

    /// What the logs say is about the provider: they do not know which account it was
    @ViewBuilder
    private func spend(_ account: WidgetSnapshot.Account) -> some View {
        Spacer(minLength: 10)
        if family == .systemLarge {
            CostColumns(snapshot: snapshot, date: date, provider: account.provider).frame(maxHeight: 110)
            Spacer(minLength: 12)
        }
        VStack(spacing: 5) {
            SpendLine(snapshot: snapshot, title: snapshot.words.today, spend: snapshot.spend(days: 1, provider: account.provider, at: date))
            if family == .systemLarge {
                SpendLine(snapshot: snapshot, title: snapshot.words.days30, spend: snapshot.spend(days: 30, provider: account.provider, at: date))
            }
        }
    }
}

// MARK: - Cost

/// One figure in large
struct CostView: View {
    let snapshot: WidgetSnapshot
    let date: Date
    let figure: FigureChoice
    let provider: String?

    var body: some View {
        if figure == .credits {
            let credits = provider.map { snapshot.credits[$0] } ?? snapshot.credits["codex"] ?? snapshot.credits["claude"]
            // With both to choose from, whose they are
            let owner = provider ?? (snapshot.credits["codex"] == nil && credits != nil ? "claude" : "codex")
            card(title: WidgetTitle.name(owner), figure: credits ?? "-", lines: [snapshot.words.creditsLeft])
        } else if let usage = snapshot.usage {
            let isToday = figure == .today
            let spend = snapshot.spend(days: isToday ? 1 : 30, provider: provider, at: date)
            // Yesterday's sessions are not today's
            let sessions = isToday && Calendar.current.isDate(usage.day, inSameDayAs: date) ? usage.sessions[provider ?? "all"] : nil
            card(title: [isToday ? snapshot.words.today : snapshot.words.days30, provider.map(WidgetTitle.name)].compactMap { $0 }.joined(separator: " · "),
                 figure: ShortFigure.cost(spend.cost),
                 lines: [String(format: snapshot.words.tokens, ShortFigure.tokens(spend.tokens)), sessions].compactMap { $0 })
        } else {
            WidgetEmpty(text: snapshot.words.empty)
        }
    }

    private func card(title: String, figure: String, lines: [String]) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.system(size: 12, weight: .semibold))
            Spacer(minLength: 0)
            Text(figure)
                .font(.system(size: 28, weight: .semibold))
                .monospacedDigit()
                .minimumScaleFactor(0.6)
            ForEach(lines, id: \.self) { Text($0).font(.system(size: 12)).foregroundStyle(.secondary) }
        }
        .lineLimit(1)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

/// The last 30 days as columns, with their totals
struct HistoryView: View {
    let snapshot: WidgetSnapshot
    let date: Date
    let provider: String?
    @Environment(\.widgetFamily) private var family

    var body: some View {
        if snapshot.usage == nil {
            WidgetEmpty(text: snapshot.words.empty)
        } else {
            let isLarge = family == .systemLarge
            let words = snapshot.words
            VStack(alignment: .leading, spacing: 0) {
                if let provider {
                    WidgetTitle(provider: provider)
                    Spacer(minLength: 10)
                }
                CostColumns(snapshot: snapshot, date: date, provider: provider)
                Spacer(minLength: 10)
                VStack(spacing: isLarge ? 7 : 4) {
                    line(words.today, days: 1)
                    if isLarge { line(words.days7, days: 7) }
                    line(words.days30, days: 30)
                    if isLarge, provider == nil {
                        Rectangle().fill(Color.primary.opacity(0.08)).frame(height: 1).padding(.vertical, 3)
                        ForEach(["claude", "codex"], id: \.self) { provider in
                            SpendLine(snapshot: snapshot, title: WidgetTitle.name(provider), dot: CostColumns.color(provider, in: snapshot),
                                      spend: snapshot.spend(days: 30, provider: provider, at: date))
                        }
                    }
                }
            }
        }
    }

    private func line(_ title: String, days: Int) -> some View {
        SpendLine(snapshot: snapshot, title: title, spend: snapshot.spend(days: days, provider: provider, at: date))
    }
}

/// "Today   $12.90 · 31M tokens"
private struct SpendLine: View {
    let snapshot: WidgetSnapshot
    let title: String
    var dot: Color?
    let spend: WidgetSnapshot.Spend

    var body: some View {
        HStack(spacing: 6) {
            if let dot { Circle().fill(dot).frame(width: 7, height: 7).widgetAccentable() }
            Text(title).foregroundStyle(.secondary)
            Spacer(minLength: 4)
            Text(ShortFigure.cost(spend.cost)).fontWeight(.medium)
                + Text(" · " + String(format: snapshot.words.tokens, ShortFigure.tokens(spend.tokens))).foregroundStyle(.secondary)
        }
        .font(.system(size: 11.5).monospacedDigit())
        .lineLimit(1)
    }
}

/// A column per day, Codex on Claude, cut to one round top
private struct CostColumns: View {
    let snapshot: WidgetSnapshot
    let date: Date
    let provider: String?

    /// As in the panel's Usage tab: brand orange and system blue, two greys in Monochrome
    static func color(_ provider: String, in snapshot: WidgetSnapshot) -> Color {
        if snapshot.isMonochrome { return .primary.opacity(provider == "codex" ? 0.35 : 0.75) }
        return provider == "codex" ? .blue : Color(.displayP3, red: 0.851, green: 0.467, blue: 0.341)
    }

    var body: some View {
        let days = snapshot.days(30, at: date)
        let most = max(days.map { $0.spend(provider).cost }.max() ?? 0, 0.01)
        GeometryReader { geometry in
            HStack(alignment: .bottom, spacing: 3) {
                ForEach(Array(days.enumerated()), id: \.offset) { _, day in
                    let claude = provider == "codex" ? 0 : day.claude.cost / most * geometry.size.height
                    let codex = provider == "claude" ? 0 : day.codex.cost / most * geometry.size.height
                    VStack(spacing: 0) {
                        if codex > 0 { Self.color("codex", in: snapshot).frame(height: codex) }
                        if claude > 0 { Self.color("claude", in: snapshot).frame(height: claude) }
                        // A day without usage keeps a thin line
                        if claude + codex < 1.5 { Color.primary.opacity(0.15).frame(height: 1.5) }
                    }
                    .frame(maxWidth: .infinity)
                    .clipShape(UnevenRoundedRectangle(topLeadingRadius: 2, topTrailingRadius: 2))
                    .widgetAccentable()
                }
            }
            .frame(maxHeight: .infinity, alignment: .bottom)
        }
    }
}

// MARK: - Pace

/// A limit against an even pace, which would use it up exactly at the reset. It only shows what was, no forecast.
struct PaceView: View {
    let snapshot: WidgetSnapshot
    let date: Date
    let id: String?

    var body: some View {
        let paced = snapshot.limits.filter { $0.window != nil }
        if let limit = paced.first(where: { $0.id == id }) ?? paced.first {
            HStack(spacing: 18) {
                VStack(alignment: .leading, spacing: 0) {
                    WidgetTitle(provider: limit.provider)
                    Spacer(minLength: 4)
                    Text("\(Int(snapshot.percentage(of: limit, at: date)))%")
                        .font(.system(size: 28, weight: .semibold))
                        .monospacedDigit()
                    if let pace = snapshot.pace(of: limit, at: date) { Text(snapshot.paceText(pace)).font(.system(size: 12, weight: .medium)) }
                    Text([limit.title, snapshot.timeLeft(of: limit, at: date)].compactMap { $0 }.joined(separator: " · "))
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                        .padding(.top, 2)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, alignment: .leading)
                PaceChart(snapshot: snapshot, date: date, limit: limit).frame(maxWidth: .infinity)
            }
        } else {
            WidgetEmpty(text: snapshot.words.empty)
        }
    }
}

/// The first two limits of an account, each with its chart
struct PacesView: View {
    let snapshot: WidgetSnapshot
    let date: Date
    let account: String?

    var body: some View {
        let account = snapshot.shown(account, atMost: 1).first
        let limits = account.map { snapshot.limits(of: $0).filter { $0.window != nil } } ?? []
        if let account, !limits.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                WidgetTitle(provider: account.provider, detail: account.detail)
                ForEach(limits.prefix(2)) { limit in
                    HStack(spacing: 18) {
                        VStack(alignment: .leading, spacing: 1) {
                            HStack(spacing: 4) {
                                Text(limit.title).fontWeight(.medium)
                                Spacer(minLength: 2)
                                Text("\(Int(snapshot.percentage(of: limit, at: date)))%").fontWeight(.medium).monospacedDigit().layoutPriority(1)
                            }
                            .font(.system(size: 12))
                            // Without a pace yet, when it resets
                            Text(snapshot.pace(of: limit, at: date).map(snapshot.paceText) ?? snapshot.timeLeft(of: limit, at: date) ?? " ")
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                        }
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        PaceChart(snapshot: snapshot, date: date, limit: limit).frame(maxWidth: .infinity)
                    }
                    .frame(maxHeight: .infinity)
                }
            }
        } else {
            WidgetEmpty(text: snapshot.words.empty)
        }
    }
}

private struct PaceChart: View {
    let snapshot: WidgetSnapshot
    let date: Date
    let limit: WidgetSnapshot.Limit

    var body: some View {
        let pace = snapshot.pace(of: limit, at: date)
        GeometryReader { geometry in
            // Room for the dot at the edges. What is left runs from full to empty, like the figures.
            let dot: CGFloat = 7
            let size = CGSize(width: geometry.size.width - dot, height: geometry.size.height - dot)
            let place = { (point: CGPoint) in
                CGPoint(x: dot / 2 + point.x * size.width, y: dot / 2 + (snapshot.showsRemaining ? point.y : 1 - point.y) * size.height)
            }
            let floor = dot / 2 + size.height

            Path { $0.addLines([CGPoint(x: dot / 2, y: floor), CGPoint(x: dot / 2 + size.width, y: floor)]) }
                .stroke(Color.primary.opacity(0.12), lineWidth: 1)
            Path { $0.addLines([place(.zero), place(CGPoint(x: 1, y: 1))]) }
                .stroke(Color.primary.opacity(0.3), style: StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: [3, 4]))

            if let course = pace?.course.map(place), let now = course.last {
                Path { path in
                    path.addLines([CGPoint(x: course[0].x, y: floor)] + course + [CGPoint(x: now.x, y: floor)])
                    path.closeSubpath()
                }
                .fill(LinearGradient(colors: [limit.tint.opacity(0.28), limit.tint.opacity(0.04)], startPoint: .top, endPoint: .bottom))
                Path { $0.addLines(course) }
                    .stroke(limit.tint, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                    .widgetAccentable()
                Circle().fill(limit.tint).frame(width: dot, height: dot).position(now).widgetAccentable()
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Token Activity

struct ActivityView: View {
    let snapshot: WidgetSnapshot

    var body: some View {
        if let usage = snapshot.usage {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(snapshot.words.activity).fontWeight(.semibold)
                    Spacer()
                    if let streak = usage.streak { Text(streak).foregroundStyle(.secondary) }
                }
                .font(.system(size: 12))
                .lineLimit(1)
                ActivitySquares(weeks: usage.activity, gap: 3)
            }
        } else {
            WidgetEmpty(text: snapshot.words.empty)
        }
    }
}

// MARK: - Pieces

private struct ProviderMark: View {
    let provider: String
    let size: CGFloat

    var body: some View {
        Image(provider == "codex" ? "CodexMark" : "ClaudeMark").resizable().frame(width: size, height: size)
    }
}

private struct WidgetTitle: View {
    let provider: String
    var detail: String?

    /// Brand names
    static func name(_ provider: String) -> String { provider == "codex" ? "Codex" : "Claude" }

    var body: some View {
        HStack(spacing: 6) {
            ProviderMark(provider: provider, size: 15)
            Text(verbatim: Self.name(provider)).font(.system(size: 12, weight: .semibold)).layoutPriority(1)
            if let detail { Text(detail).font(.system(size: 11)).foregroundStyle(.secondary) }
            Spacer(minLength: 0)
        }
        .lineLimit(1)
    }
}

private struct WidgetEmpty: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 12))
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// The menu bar's ring, larger. A weekly one has its track cut into seven days.
private struct RingView: View {
    let limit: WidgetSnapshot.Limit
    let percentage: Double

    var body: some View {
        ZStack {
            if limit.isWeekly {
                ForEach(0..<7) { day in
                    Circle().trim(from: (Double(day) + 0.09) / 7, to: (Double(day) + 0.91) / 7)
                        .stroke(Color.primary.opacity(0.14), lineWidth: 5)
                }
            } else {
                Circle().stroke(Color.primary.opacity(0.14), lineWidth: 5)
            }
            Circle().trim(from: 0, to: percentage / 100)
                .stroke(limit.tint, style: StrokeStyle(lineWidth: 8, lineCap: percentage >= 100 ? .butt : .round))
                .widgetAccentable()
        }
        .rotationEffect(.degrees(-90))
        .overlay { Text("\(Int(percentage))%").font(.system(size: 20, weight: .semibold)).monospacedDigit() }
        .padding(4)
    }
}

private extension WidgetSnapshot {
    func limits(of account: Account) -> [Limit] { limits.filter { $0.account == account.id } }

    /// The chosen account, or the first ones that have figures: one of each provider before a second one of the same
    func shown(_ id: String?, atMost count: Int) -> [Account] {
        if let chosen = accounts.first(where: { $0.id == id }) { return [chosen] }
        let all = accounts.filter { !limits(of: $0).isEmpty }
        let first = ["claude", "codex"].compactMap { provider in all.first { $0.provider == provider } }
        return Array((first + all.filter { account in !first.contains { $0.id == account.id } }).prefix(count))
    }
}

private extension WidgetSnapshot.Limit {
    var tint: Color {
        guard let color, let value = Int(color, radix: 16) else { return .primary.opacity(0.75) }
        return Color(.sRGB, red: Double(value >> 16 & 255) / 255, green: Double(value >> 8 & 255) / 255, blue: Double(value & 255) / 255)
    }
}
