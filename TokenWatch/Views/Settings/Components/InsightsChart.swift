//
//  InsightsChart.swift
//  TokenWatch
//
//  The chart at the top of the Insights tab.
//

import Charts
import SwiftUI

/// The period's cost over its days, or over the hours of today, by provider or by model. The headline and
/// the figures under it follow the pointer, and a click opens the sessions of that day.
struct UsageChart: View {
    private enum Split: Hashable { case provider, model }

    /// One colour of the chart
    private struct Series: Identifiable {
        var id: String
        var name: String
        var color: Color
    }

    private struct Column: Identifiable {
        var id: Date { date }
        let date: Date
        var costs: [String: Double] = [:]
        var total: Double { costs.values.reduce(0, +) }
    }

    private struct Part: Identifiable {
        var id: String
        var color: Color
        var from: Double
        var to: Double
        var isTop: Bool
    }

    let report: InsightsReport
    let period: InsightsPeriod
    let open: (DateInterval) -> Void
    @State private var hovered: Date?
    @State private var split = Split.provider

    private static let height: CGFloat = 120
    /// Between two parts of a bar
    private static let gap: CGFloat = 2
    private static let models = 5
    private static let other = "other"
    /// The models of one provider, the most expensive one in its full colour
    private static let shades = [1, 0.62, 0.38, 0.24, 0.16]

    var body: some View {
        let series = series
        let columns = columns(series)
        let shown = columns.first { $0.date == hovered }
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(InsightsFormat.cost(shown?.total ?? report.total.cost))
                    .font(.system(size: 26, weight: .semibold, design: .rounded).monospacedDigit())
                Text(shown.map { period.label($0.date) } ?? summary)
                    .font(.system(size: 12))
                    .foregroundColor(.secondary)
                Spacer()
                if report.models.count > 1 {
                    SettingMenu(title: name(of: split), selection: $split) {
                        ForEach([Split.provider, .model], id: \.self) { Text(name(of: $0)).tag($0) }
                    }
                }
            }
            .lineLimit(1)
            chart(columns, series)
            if series.count > 1 {
                let isWide = series.count <= 4
                LazyVGrid(columns: Array(repeating: GridItem(spacing: isWide ? 8 : 20, alignment: .leading), count: isWide ? series.count : 3), spacing: 6) {
                    ForEach(series) { one in
                        LegendTile(color: one.color, name: one.name, value: InsightsFormat.cost(cost(of: one, in: shown.map { [$0] } ?? columns)), isLine: !isWide)
                    }
                }
            }
        }
    }

    private func name(of split: Split) -> String { split == .provider ? L.Insights.byProvider : L.Insights.byModel }

    /// The tokens, and how the cost compares with the time before
    private var summary: String {
        let tokens = L.Insights.tokens(InsightsFormat.tokens(report.total.tokens))
        guard let before = report.comparison?.cost, before > 0 else { return tokens }
        return "\(tokens) · \(InsightsFormat.change(from: before, to: report.total.cost))"
    }

    // MARK: - Series

    private var series: [Series] {
        switch split {
        case .provider:
            return [ProviderType.claude, .codex].filter { provider in report.days.contains { $0.provider == provider } }
                .map { Series(id: $0.rawValue, name: InsightsFormat.name($0), color: InsightsFormat.color($0)) }
        case .model:
            let priced = report.models.filter { $0.amount.cost > 0 }
            var used: [ProviderType: Int] = [:]
            var all = priced.prefix(Self.models).map { model in
                let provider = model.provider
                defer { used[provider, default: 0] += 1 }
                return Series(id: model.id, name: model.name, color: InsightsFormat.color(provider).opacity(Self.shades[used[provider, default: 0]]))
            }
            // Claude's below Codex's, as with the providers
            let codex = Set(priced.filter { $0.provider == .codex }.map(\.id))
            all = all.filter { !codex.contains($0.id) } + all.filter { codex.contains($0.id) }
            if priced.count > Self.models { all.append(Series(id: Self.other, name: L.Insights.other, color: .primary.opacity(0.2))) }
            return all
        }
    }

    private func columns(_ series: [Series]) -> [Column] {
        let known = Set(series.map(\.id))
        var columns: [Date: Column] = [:]
        for day in report.days {
            var column = columns[day.date] ?? Column(date: day.date)
            if split == .provider {
                column.costs[day.provider.rawValue, default: 0] += day.cost
            } else {
                for (model, cost) in day.models { column.costs[known.contains(model) ? model : Self.other, default: 0] += cost }
            }
            columns[day.date] = column
        }
        return columns.values.sorted { $0.date < $1.date }
    }

    private func cost(of series: Series, in columns: [Column]) -> Double {
        columns.reduce(0) { $0 + ($1.costs[series.id] ?? 0) }
    }

    /// Bottom to top. A part thinner than the gaps is left out, unless the bar would be empty without it.
    private func parts(of column: Column, _ series: [Series], gap: Double) -> [Part] {
        let filled = series.filter { (column.costs[$0.id] ?? 0) > 0 }
        var visible = filled.filter { (column.costs[$0.id] ?? 0) > gap * 2 }
        if visible.isEmpty, let largest = filled.max(by: { (column.costs[$0.id] ?? 0) < (column.costs[$1.id] ?? 0) }) { visible = [largest] }
        // What is left out goes to the last one, so the bar keeps its full height
        let rest = column.total - visible.reduce(0) { $0 + (column.costs[$1.id] ?? 0) }
        var height = 0.0
        var parts: [Part] = []
        for (number, one) in visible.enumerated() {
            let isTop = number == visible.count - 1
            let end = height + (column.costs[one.id] ?? 0) + (isTop ? rest : 0)
            parts.append(Part(id: one.id, color: one.color, from: number == 0 ? 0 : height + gap, to: end, isTop: isTop))
            height = end
        }
        return parts
    }

    // MARK: - Chart

    private func chart(_ columns: [Column], _ series: [Series]) -> some View {
        let gap = (columns.map(\.total).max() ?? 0) * Double(Self.gap / Self.height)
        let radius = period.barRadius
        return Chart(columns) { column in
            ForEach(parts(of: column, series, gap: gap)) { part in
                BarMark(x: .value(L.Insights.started, column.date, unit: period.unit),
                        yStart: .value(L.Insights.usage, part.from), yEnd: .value(L.Insights.usage, part.to), width: .fixed(period.barWidth))
                    .clipShape(UnevenRoundedRectangle(topLeadingRadius: part.isTop ? radius : 0, topTrailingRadius: part.isTop ? radius : 0))
                    .foregroundStyle(part.color.opacity(hovered == nil || hovered == column.date ? 1 : 0.35))
            }
        }
        .insightsAxes(period, values: .automatic(desiredCount: 3)) { InsightsFormat.cost($0, isAxis: true) }
        .chartOverlay { proxy in
            GeometryReader { geometry in
                Rectangle().fill(.clear).contentShape(Rectangle())
                    .onContinuousHover { phase in
                        guard case .active(let point) = phase,
                              let date: Date = proxy.value(atX: point.x - geometry[proxy.plotAreaFrame].minX),
                              let start = Calendar.current.dateInterval(of: period.unit, for: date)?.start,
                              columns.contains(where: { $0.date == start })
                        else {
                            if hovered != nil { NSCursor.arrow.set() }
                            hovered = nil
                            return
                        }
                        NSCursor.pointingHand.set()
                        hovered = start
                    }
                    .onTapGesture {
                        guard let hovered, let column = Calendar.current.dateInterval(of: period.unit, for: hovered) else { return }
                        NSCursor.arrow.set()
                        open(column)
                    }
            }
        }
        .animation(.easeOut(duration: 0.12), value: hovered)
        .frame(height: Self.height)
    }
}

// MARK: - The same for every chart over the period

extension InsightsPeriod {
    /// What one bar stands for
    var unit: Calendar.Component { self == .today ? .hour : .day }

    var barWidth: CGFloat {
        switch self {
        case .today: return 8
        case .days7: return 24
        case .month, .days30: return 7
        case .days90: return 3
        }
    }

    var barRadius: CGFloat { self == .days7 ? 4 : self == .days90 ? 1.5 : 2.5 }

    func label(_ date: Date) -> String {
        self == .today ? date.formatted(.dateTime.hour().minute())
            : date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
    }

    fileprivate var axisStride: Int {
        switch self {
        case .today: return 6
        case .days7: return 1
        case .month, .days30: return 7
        case .days90: return 21
        }
    }

    fileprivate var axisFormat: Date.FormatStyle {
        switch self {
        case .today: return .dateTime.hour()
        case .days7: return .dateTime.weekday(.abbreviated)
        case .month, .days30, .days90: return .dateTime.month(.abbreviated).day()
        }
    }
}

extension View {
    /// The days below and a few quiet lines with their figures on the right
    func insightsAxes(_ period: InsightsPeriod, values: AxisMarkValues, figure: @escaping (Double) -> String) -> some View {
        // The whole period, so a day without usage is a gap and not left out
        chartXScale(domain: period.start()...(Calendar.current.date(byAdding: .day, value: period.days(), to: period.start()) ?? Date()))
            .chartXAxis {
                AxisMarks(values: .stride(by: period.unit, count: period.axisStride)) { _ in
                    AxisValueLabel(format: period.axisFormat, centered: period == .days7)
                        .font(.system(size: 10))
                }
            }
            .chartYAxis {
                AxisMarks(position: .trailing, values: values) { value in
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                        .foregroundStyle(Color.primary.opacity(0.1))
                    AxisValueLabel {
                        if let number = value.as(Double.self), number > 0 {
                            Text(figure(number))
                                .font(.system(size: 10))
                                .foregroundColor(.secondary)
                        }
                    }
                }
            }
    }
}

/// A colour with its name and figures, under what it explains
struct LegendTile: View {
    let color: Color
    let name: String
    let value: String
    var detail = ""
    /// Name and value on one line, when there are too many for one row
    var isLine = false

    var body: some View {
        let layout = isLine ? AnyLayout(HStackLayout(spacing: 6)) : AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
        layout {
            HStack(spacing: 4) {
                Circle().fill(color).frame(width: 7, height: 7)
                Text(name).foregroundColor(.secondary)
            }
            if isLine { Spacer(minLength: 0) }
            Text(value).monospacedDigit()
            if !detail.isEmpty { Text(detail).foregroundColor(.secondary).monospacedDigit() }
        }
        .font(.system(size: 11))
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}
