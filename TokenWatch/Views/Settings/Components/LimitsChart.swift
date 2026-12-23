//
//  LimitsChart.swift
//  TokenWatch
//
//  How full Claude's limits got, on the Usage page of the Insights tab.
//

import Charts
import SwiftUI

/// The highest percentage of every day, or of every hour of today, for one limit at a time. Drawn like the
/// cost chart above it. Only Claude's figures are recorded.
struct LimitsCard: View {
    private enum Limit: Hashable {
        case session, weekly
        case model(String)

        var name: String {
            switch self {
            case .session: return L.DetailRow.fiveHour
            case .weekly: return L.DetailRow.sevenDay
            case .model(let name): return L.DetailRow.weeklyModel(name)
            }
        }

        func percentage(in sample: UsageSnapshot) -> Double? {
            switch self {
            case .session: return sample.sessionPercentage
            case .weekly: return sample.weeklyPercentage
            case .model(let name): return sample.modelPercentages[name]
            }
        }
    }

    private struct Column: Identifiable {
        var id: Date { date }
        let date: Date
        var percentage: Double
    }

    let period: InsightsPeriod
    @ObservedObject private var store = UsageHistoryStore.shared
    @ObservedObject private var settings = UserSettings.shared
    @State private var picked = Limit.session
    @State private var pickedAccount: String?
    @State private var hovered: Date?

    private static let height: CGFloat = 90

    var body: some View {
        if !store.history.usage.isEmpty {
            SettingSection(icon: "", title: L.Insights.limits) { card }
        }
    }

    private var card: some View {
        let samples = samples
        let limits = limits(in: samples)
        let limit = limits.contains(picked) ? picked : .session
        let columns = columns(of: limit, in: samples)
        let highest = columns.max { $0.percentage < $1.percentage }
        let shown = columns.first { $0.date == hovered }
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 6) {
                if let column = shown ?? highest {
                    Text(InsightsFormat.percent(column.percentage / 100))
                        .font(.system(size: 15, weight: .medium).monospacedDigit())
                    Text(shown == nil ? "\(L.Insights.highest) · \(period.label(column.date))" : period.label(column.date))
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                        // A long email is cut first, not the date
                        .layoutPriority(1)
                } else {
                    Text(L.Insights.noneInPeriod)
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                }
                Spacer(minLength: 12)
                if settings.accounts.count > 1, let account {
                    SettingMenu(title: account.displayName, selection: Binding { account.historyKey } set: { pickedAccount = $0 }, canShrink: true) {
                        ForEach(settings.accounts) { Text($0.displayName).tag($0.historyKey) }
                    }
                    .help(account.displayName)
                    .padding(.trailing, 6)
                }
                SettingMenu(title: limit.name, selection: Binding { limit } set: { picked = $0 }) {
                    ForEach(limits, id: \.self) { Text($0.name).tag($0) }
                }
            }
            .lineLimit(1)
            if !columns.isEmpty { chart(columns) }
        }
    }

    // MARK: - Figures

    /// The picked account, else the first one
    private var account: Account? {
        settings.accounts.first { $0.historyKey == pickedAccount } ?? settings.accounts.first
    }

    /// Signed out, everything recorded so far is still worth showing
    private var samples: [UsageSnapshot] {
        let start = period.start()
        let key = account?.historyKey
        return store.history.usage.filter { $0.timestamp >= start && (key == nil || $0.account == nil || $0.account == key) }
    }

    private func limits(in samples: [UsageSnapshot]) -> [Limit] {
        let models = samples.reduce(into: Set<String>()) { $0.formUnion($1.modelPercentages.keys) }
        return [.session, .weekly] + models.sorted().map { .model($0) }
    }

    private func columns(of limit: Limit, in samples: [UsageSnapshot]) -> [Column] {
        var columns: [Column] = []
        // The samples are in order, so the calendar is only asked once per column
        var current: DateInterval?
        for sample in samples {
            guard let percentage = limit.percentage(in: sample) else { continue }
            if let current, sample.timestamp >= current.start, sample.timestamp < current.end {
                columns[columns.count - 1].percentage = max(columns[columns.count - 1].percentage, percentage)
            } else if let next = Calendar.current.dateInterval(of: period.unit, for: sample.timestamp) {
                current = next
                columns.append(Column(date: next.start, percentage: percentage))
            }
        }
        return columns
    }

    // MARK: - Chart

    private func chart(_ columns: [Column]) -> some View {
        Chart(columns) { column in
            BarMark(x: .value(L.Insights.started, column.date, unit: period.unit),
                    yStart: .value(L.Insights.usage, 0), yEnd: .value(L.Insights.usage, min(column.percentage, 100)), width: .fixed(period.barWidth))
                .clipShape(UnevenRoundedRectangle(topLeadingRadius: period.barRadius, topTrailingRadius: period.barRadius))
                .foregroundStyle(InsightsFormat.color(.claude).opacity(hovered == nil || hovered == column.date ? 1 : 0.35))
        }
        .chartYScale(domain: 0...100)
        .insightsAxes(period, values: .stride(by: 50)) { "\(Int($0))%" }
        .chartOverlay { proxy in
            GeometryReader { geometry in
                Rectangle().fill(.clear).contentShape(Rectangle())
                    .onContinuousHover { phase in
                        guard case .active(let point) = phase,
                              let date: Date = proxy.value(atX: point.x - geometry[proxy.plotAreaFrame].minX),
                              let start = Calendar.current.dateInterval(of: period.unit, for: date)?.start,
                              columns.contains(where: { $0.date == start })
                        else { return hovered = nil }
                        hovered = start
                    }
            }
        }
        .animation(.easeOut(duration: 0.12), value: hovered)
        .frame(height: Self.height)
    }
}
