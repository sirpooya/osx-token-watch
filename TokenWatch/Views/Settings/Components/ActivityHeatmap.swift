//
//  ActivityHeatmap.swift
//  TokenWatch
//

import SwiftUI

/// The last year in squares, a column per week: every day by how busy it was, or every week as a
/// stack against the busiest one. The headline follows the pointer, like the chart above it.
struct ActivityHeatmap: View {
    private enum Mode: Hashable { case daily, weekly }
    private struct Spot: Equatable { var week: Int; var row: Int }

    let weeks: [ActivityLog.Week]
    @State private var mode = Mode.daily
    @State private var hovered: Spot?
    /// How many weeks back the last column is
    @State private var back = 0

    private static let columns = 28
    private static let gap: CGFloat = 3
    private static let monthHeight: CGFloat = 16

    private var first: Int { max(0, weeks.count - Self.columns - back) }
    private var visible: Range<Int> { first..<min(weeks.count, first + Self.columns) }
    private var firstActive: Int { weeks.firstIndex { $0.total > 0 } ?? weeks.count }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Text(InsightsFormat.tokens(shown.tokens.values.reduce(0, +)))
                    .font(.system(size: 15, weight: .medium).monospacedDigit())
                Text(shown.label)
                    .font(.system(size: 12))
                    .foregroundColor(.secondary)
                Spacer()
                SettingSegments(options: [(.daily, L.Insights.daily), (.weekly, L.Insights.weekly)], selection: $mode)
            }
            .lineLimit(1)

            GeometryReader { geometry in
                let pitch = (geometry.size.width + Self.gap) / CGFloat(Self.columns)
                Canvas { context, _ in draw(in: context, pitch: pitch) }
                    .contentShape(Rectangle())
                    .onContinuousHover { phase in
                        if case .active(let point) = phase { hovered = spot(at: point, pitch: pitch) } else { hovered = nil }
                    }
            }
            .aspectRatio(CGFloat(Self.columns) / 7.8, contentMode: .fit)
            .accessibilityElement()
            .accessibilityLabel("\(InsightsFormat.tokens(weeks.reduce(0) { $0 + $1.total })) \(L.Insights.lastYear)")

            HStack(spacing: 14) {
                pager("chevron.left", isOn: first > firstActive) { back = min(back + Self.columns / 2, weeks.count - Self.columns) }
                pager("chevron.right", isOn: back > 0) { back = max(back - Self.columns / 2, 0) }
                let active = ActivityLog.active(in: weeks)
                Text(([L.Insights.activeDays(active.days)] + (active.streak > 1 ? [L.Insights.streak(active.streak)] : [])).joined(separator: " · "))
                    .lineLimit(1)
                Spacer(minLength: 8)
                if hovered != nil { split } else if mode == .daily { legend }
            }
            .font(.system(size: 11))
            .foregroundColor(.secondary)
            .frame(height: 14)
        }
    }

    // MARK: - Around the squares

    private var shown: (tokens: [ProviderType: Int], label: String) {
        guard let hovered else {
            return (weeks.reduce(into: [:]) { $0.merge($1.tokens, uniquingKeysWith: +) }, L.Insights.lastYear)
        }
        let week = weeks[hovered.week]
        let format = Date.FormatStyle.dateTime.month(.abbreviated).day()
        if mode == .weekly { return (week.tokens, L.Insights.weekOf(week.start.formatted(format))) }
        let day = week.days[hovered.row]
        return (day.tokens, day.date.formatted(format.weekday(.abbreviated)))
    }

    private var split: some View {
        HStack(spacing: 10) {
            ForEach([ProviderType.claude, .codex], id: \.self) { provider in
                if let tokens = shown.tokens[provider], tokens > 0 {
                    HStack(spacing: 4) {
                        Circle().fill(InsightsFormat.color(provider)).frame(width: 7, height: 7)
                        Text("\(InsightsFormat.name(provider)) \(InsightsFormat.tokens(tokens))").monospacedDigit()
                    }
                }
            }
        }
    }

    private var legend: some View {
        HStack(spacing: 3) {
            Text(L.Insights.less).padding(.trailing, 2)
            ForEach(0..<5) { level in
                RoundedRectangle(cornerRadius: 2.5, style: .continuous).fill(Self.color(level)).frame(width: 10, height: 10)
            }
            Text(L.Insights.moreActivity).padding(.leading, 2)
        }
    }

    private func pager(_ symbol: String, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .medium))
                .frame(width: 14, height: 14)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!isOn)
        .opacity(isOn ? 1 : 0.3)
    }

    // MARK: - The squares

    static func color(_ level: Int) -> Color {
        level == 0 ? Color.primary.opacity(0.06) : Color(nsColor: .systemGreen).opacity([0.3, 0.5, 0.75, 1][level - 1])
    }

    private func spot(at point: CGPoint, pitch: CGFloat) -> Spot? {
        let week = first + Int(point.x / pitch)
        let row = Int((point.y - Self.monthHeight) / pitch)
        guard point.y >= Self.monthHeight, visible.contains(week), row < (mode == .daily ? weeks[week].days.count : 7) else { return nil }
        // A whole week is one spot, whichever of its squares the pointer is on
        return Spot(week: week, row: mode == .daily ? row : 0)
    }

    private func draw(in context: GraphicsContext, pitch: CGFloat) {
        let side = pitch - Self.gap
        var labelEnd: CGFloat = 0
        for week in visible {
            let x = CGFloat(week - first) * pitch
            // Over the week the month starts in
            if let start = weeks[week].days.first(where: { Calendar.current.component(.day, from: $0.date) == 1 }) {
                let label = context.resolve(Text(start.date.formatted(.dateTime.month(.abbreviated)))
                    .font(.system(size: 10)).foregroundColor(.secondary))
                let width = label.measure(in: CGSize(width: 100, height: 20)).width
                if x >= labelEnd, x + width <= CGFloat(Self.columns) * pitch {
                    context.draw(label, at: CGPoint(x: x, y: 0), anchor: .topLeading)
                    labelEnd = x + width + 4
                }
            }
            for row in 0..<(mode == .daily ? weeks[week].days.count : 7) {
                let square = CGRect(x: x, y: Self.monthHeight + CGFloat(row) * pitch, width: side, height: side)
                let level = mode == .daily ? weeks[week].days[row].level : (row >= 7 - weeks[week].height ? 3 : 0)
                let path = Path(roundedRect: square, cornerRadius: 2.5, style: .continuous)
                context.fill(path, with: .color(Self.color(level)))
                if let hovered, hovered.week == week, mode == .weekly || hovered.row == row {
                    context.stroke(path, with: .color(.primary.opacity(0.5)), lineWidth: 1)
                }
            }
        }
    }
}
