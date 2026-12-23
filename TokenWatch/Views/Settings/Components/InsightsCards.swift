//
//  InsightsCards.swift
//  TokenWatch
//
//  The smaller cards of the Insights tab: what the tokens cost, which model worked on what, what changed,
//  the busy hours, and the Results page.
//

import SwiftUI

// MARK: - What changed

/// The biggest differences with the time before, as bars to either side of the middle
struct ChangesCard: View {
    let changes: [UsageComparison.Change]

    private static let shown = 5
    private static let half: CGFloat = 56

    var body: some View {
        let shown = changes.prefix(Self.shown)
        let largest = max(shown.map { abs($0.difference) }.max() ?? 0, .leastNonzeroMagnitude)
        VStack(spacing: 9) {
            ForEach(shown) { change in
                HStack(spacing: 10) {
                    Text(InsightsFormat.project(change.name))
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer(minLength: 8)
                    bar(change.difference / largest)
                    Text(InsightsFormat.difference(change.difference))
                        .monospacedDigit()
                        .foregroundColor(.secondary)
                        .frame(width: 64, alignment: .trailing)
                }
                .help("\(InsightsFormat.cost(change.before)) → \(InsightsFormat.cost(change.now))")
            }
        }
        .font(.system(size: 12))
    }

    private func bar(_ share: Double) -> some View {
        let width = max(2, Self.half * abs(share))
        return ZStack {
            Rectangle().fill(Color.settingLine).frame(width: 1)
            Capsule()
                .fill(Color.primary.opacity(share > 0 ? 0.55 : 0.22))
                .frame(width: width, height: 5)
                .offset(x: (share > 0 ? 1 : -1) * (width / 2 + 2))
        }
        .frame(width: Self.half * 2 + 4, height: 13)
        .accessibilityHidden(true)
    }
}

// MARK: - What the tokens cost

/// The whole cost as one bar, by kind of token
struct TokenCostCard: View {
    let amount: UsageAmount

    private struct Part: Identifiable {
        var id: String { name }
        var name: String
        var cost: Double
        var tokens: Int
        var opacity: Double
    }

    private var parts: [Part] {
        [Part(name: L.Insights.cacheRead, cost: amount.parts.cacheRead, tokens: amount.cacheRead, opacity: 0.7),
         Part(name: L.Insights.cacheWrite, cost: amount.parts.cacheWrite, tokens: amount.cacheWrite, opacity: 0.45),
         Part(name: L.Insights.output, cost: amount.parts.output, tokens: amount.output, opacity: 0.28),
         Part(name: L.Insights.input, cost: amount.parts.input, tokens: amount.input, opacity: 0.14)]
    }

    var body: some View {
        GeometryReader { proxy in
            HStack(spacing: 2) {
                ForEach(parts.filter { $0.cost / amount.cost > 0.005 }) { part in
                    Rectangle()
                        .fill(Color.primary.opacity(part.opacity))
                        .frame(width: max(2, (proxy.size.width - 6) * part.cost / amount.cost))
                }
            }
            .clipShape(Capsule())
        }
        .frame(height: 8)
        .accessibilityHidden(true)
        HStack(spacing: 8) {
            ForEach(parts) { part in
                LegendTile(color: .primary.opacity(part.opacity), name: part.name, value: InsightsFormat.cost(part.cost),
                           detail: L.Insights.tokens(InsightsFormat.tokens(part.tokens)))
            }
        }
    }
}

// MARK: - Which model worked on what

/// Bands from the models on the left to the projects on the right, as wide as their cost
struct FlowCard: View {
    private struct Node: Identifiable {
        var id: String
        var name: String
        var cost: Double
        var color: Color
        var frame = CGRect.zero
    }

    private struct Band {
        var from: String
        var to: String
        var path: Path
        var color: Color
    }

    private enum Side { case model, project }

    let report: InsightsReport
    @State private var hovered: (side: Side, id: String)?

    private static let models = 4
    private static let projects = 5
    private static let other = "\n"
    private static let height: CGFloat = 190
    private static let labels: CGFloat = 116
    private static let gap: CGFloat = 12
    private static let node: CGFloat = 4
    /// A label is taller than the thinnest node next to it
    private static let edge: CGFloat = 5

    var body: some View {
        GeometryReader { geometry in
            let (models, projects, bands) = layout(width: geometry.size.width)
            Canvas { context, _ in
                for band in bands {
                    context.fill(band.path, with: .color(band.color.opacity(isMarked(band) ? 0.32 : 0.07)))
                }
                for (nodes, isLeft) in [(models, true), (projects, false)] {
                    for node in nodes {
                        context.fill(Path(roundedRect: node.frame, cornerRadius: Self.node / 2), with: .color(node.color))
                        draw(node, isLeft: isLeft, in: context)
                    }
                }
            }
            .contentShape(Rectangle())
            .onContinuousHover { phase in
                guard case .active(let point) = phase else { hovered = nil; return }
                let isLeft = point.x < geometry.size.width / 2
                let nearest = (isLeft ? models : projects).min { abs($0.frame.midY - point.y) < abs($1.frame.midY - point.y) }
                hovered = nearest.map { (isLeft ? .model : .project, $0.id) }
            }
            .accessibilityElement()
            .accessibilityLabel(L.Insights.flow)
        }
        .frame(height: Self.height)
    }

    private func isMarked(_ band: Band) -> Bool {
        guard let hovered else { return true }
        return hovered.side == .model ? band.from == hovered.id : band.to == hovered.id
    }

    private func draw(_ node: Node, isLeft: Bool, in context: GraphicsContext) {
        let edge = isLeft ? node.frame.minX - 8 : node.frame.maxX + 8
        let box = CGRect(x: isLeft ? 0 : edge, y: node.frame.midY - 14, width: Self.labels - 8, height: 28)
        var name = context.resolve(Text(node.name).font(.system(size: 11)).foregroundColor(.primary))
        // A long name is cut like everywhere else in the tab
        var short = node.name
        while name.measure(in: CGSize(width: 1_000, height: 20)).width > box.width, short.count > 2 {
            short.removeLast()
            name = context.resolve(Text(short + "…").font(.system(size: 11)).foregroundColor(.primary))
        }
        let cost = context.resolve(Text(InsightsFormat.cost(node.cost)).font(.system(size: 10).monospacedDigit()).foregroundColor(.secondary))
        context.draw(name, at: CGPoint(x: edge, y: box.minY + 7), anchor: isLeft ? .trailing : .leading)
        context.draw(cost, at: CGPoint(x: edge, y: box.minY + 21), anchor: isLeft ? .trailing : .leading)
    }

    /// The most expensive ones by name, the others together
    private func nodes(_ groups: [UsageGroup], most: Int, color: (UsageGroup) -> Color) -> [Node] {
        let priced = groups.filter { $0.amount.cost > 0 }
        var nodes = priced.prefix(most).map { Node(id: $0.id, name: InsightsFormat.project($0.name), cost: $0.amount.cost, color: color($0)) }
        let rest = priced.dropFirst(most).reduce(0) { $0 + $1.amount.cost }
        if rest > 0 { nodes.append(Node(id: Self.other, name: L.Insights.other, cost: rest, color: .primary.opacity(0.35))) }
        return nodes
    }

    private func layout(width: CGFloat) -> (models: [Node], projects: [Node], bands: [Band]) {
        var models = nodes(report.models, most: Self.models) { InsightsFormat.color($0.provider) }
        var projects = nodes(report.projects, most: Self.projects) { _ in .primary.opacity(0.35) }
        let total = max(models.reduce(0) { $0 + $1.cost }, .leastNonzeroMagnitude)
        // Two lines of text need their room even next to a thin node
        func place(_ nodes: inout [Node], x: CGFloat) {
            let scale = (Self.height - 2 * Self.edge - CGFloat(nodes.count - 1) * Self.gap) / total
            var rooms = nodes.map { max(18, $0.cost * scale) }
            let excess = rooms.reduce(0, +) - total * scale
            // Taken from the large ones
            let large = rooms.filter { $0 > 18 }.reduce(0) { $0 + $1 - 18 }
            if excess > 0, large > 0 { rooms = rooms.map { $0 > 18 ? 18 + ($0 - 18) * (1 - excess / large) : $0 } }
            var y = Self.edge
            for number in nodes.indices {
                nodes[number].frame = CGRect(x: x, y: y, width: Self.node, height: rooms[number])
                y += rooms[number] + Self.gap
            }
        }
        place(&models, x: Self.labels)
        place(&projects, x: width - Self.labels - Self.node)

        let named = (models: Set(models.map(\.id)), projects: Set(projects.map(\.id)))
        var costs: [String: [String: Double]] = [:]
        for (model, targets) in report.flow {
            for (project, cost) in targets where cost > 0 {
                costs[named.models.contains(model) ? model : Self.other, default: [:]][named.projects.contains(project) ? project : Self.other, default: 0] += cost
            }
        }
        var bands: [Band] = []
        var used: [String: CGFloat] = [:]
        for model in models {
            var left = model.frame.minY
            for project in projects {
                guard let cost = costs[model.id]?[project.id] else { continue }
                let from = model.frame.height * cost / model.cost
                let to = project.frame.height * cost / project.cost
                let right = project.frame.minY + used[project.id, default: 0]
                bands.append(Band(from: model.id, to: project.id,
                                  path: Self.band(x: model.frame.maxX, left...(left + from), to: project.frame.minX, right...(right + to)), color: model.color))
                left += from
                used[project.id, default: 0] += to
            }
        }
        return (models, projects, bands)
    }

    private static func band(x start: CGFloat, _ left: ClosedRange<CGFloat>, to end: CGFloat, _ right: ClosedRange<CGFloat>) -> Path {
        let middle = (start + end) / 2
        return Path { path in
            path.move(to: CGPoint(x: start, y: left.lowerBound))
            path.addCurve(to: CGPoint(x: end, y: right.lowerBound),
                          control1: CGPoint(x: middle, y: left.lowerBound), control2: CGPoint(x: middle, y: right.lowerBound))
            path.addLine(to: CGPoint(x: end, y: right.upperBound))
            path.addCurve(to: CGPoint(x: start, y: left.upperBound),
                          control1: CGPoint(x: middle, y: right.upperBound), control2: CGPoint(x: middle, y: left.upperBound))
            path.closeSubpath()
        }
    }
}

// MARK: - Results

/// How the work went and what became of it
struct ResultsPage: View {
    let report: InsightsReport
    /// The longest one there is
    let history: InsightsReport?
    let outcomes: [String: SessionOutcome]

    var body: some View {
        let notes = report.notes(history: history)
        let ends = report.outcomes(outcomes)
        if report.total.tokens == 0 {
            InsightsEmpty(text: L.Insights.noUsage)
        } else {
            SettingSection(icon: "", title: L.Insights.work) { WorkCard(report: report) }
            if !notes.isEmpty {
                SettingSection(icon: "", title: L.Insights.notes) {
                    ForEach(notes.indices, id: \.self) { number in
                        if number > 0 { SettingSectionDivider() }
                        Text(InsightsFormat.text(notes[number]))
                            .font(.system(size: 12))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            if !ends.isEmpty {
                let largest = ends.map(\.group.amount.cost).max() ?? 0
                SettingSection(icon: "", title: L.Insights.outcomes) {
                    ForEach(ends, id: \.outcome) { end in
                        VStack(spacing: 5) {
                            HStack(spacing: 5) {
                                Text(L.Insights.outcome(end.outcome.rawValue))
                                Text(L.Insights.sessionCount(end.sessions)).foregroundColor(.secondary)
                                Spacer(minLength: 8)
                                Text(InsightsFormat.cost(end.group.amount.cost)).monospacedDigit().foregroundColor(.secondary)
                            }
                            .font(.system(size: 12))
                            .lineLimit(1)
                            ProviderBar(fraction: end.group.amount.cost / max(largest, .leastNonzeroMagnitude), amounts: end.group.costs)
                        }
                        .help(L.Insights.outcomeHelp(end.outcome.rawValue))
                    }
                }
            }
        }
    }
}

private struct WorkCard: View {
    let report: InsightsReport

    private var work: WorkStats { report.work }

    /// Those that keep coming back. A file of one session says nothing.
    private var files: [WorkStats.EditedFile] {
        Array(work.files.filter { $0.sessions.count > 1 }.prefix(5))
    }

    var body: some View {
        HStack(spacing: 0) {
            if let grade = report.grade {
                Text(grade)
                    .font(.system(size: 30, weight: .semibold, design: .rounded))
                    .frame(width: 72, alignment: .leading)
                    .help(L.Insights.gradeHelp)
            }
            StatTile(name: L.Insights.firstTry, value: work.edited == 0 ? "-" : InsightsFormat.percent(Double(work.firstTry) / Double(work.edited)))
                .help(L.Insights.firstTryHelp)
            StatTile(name: L.Insights.fromCache, value: InsightsFormat.percent(report.total.cacheShare))
            StatTile(name: L.Insights.redone, value: InsightsFormat.cost(work.redone))
                .help(L.Insights.redoneHelp)
        }
        SettingSectionDivider()
        HStack(spacing: 0) {
            StatTile(name: L.Insights.perPrompt, value: work.prompts == 0 ? "-" : InsightsFormat.cost(report.total.cost / Double(work.prompts)))
            StatTile(name: L.Insights.perCommit, value: work.commits == 0 ? "-" : InsightsFormat.cost(report.total.cost / Double(work.commits)))
                .help(L.Insights.perCommitHelp(work.commits))
            StatTile(name: L.Insights.firstEdit, value: work.firstEdit.map(InsightsFormat.duration) ?? "-")
                .help(L.Insights.firstEditHelp)
        }
        if !files.isEmpty {
            SettingSectionDivider()
            VStack(alignment: .leading, spacing: 7) {
                Text(L.Insights.mostEdited)
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
                ForEach(files) { file in
                    HStack {
                        Text((file.path as NSString).lastPathComponent)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Spacer(minLength: 8)
                        Text(L.Insights.fileEdits(file.edits, sessions: file.sessions.count))
                            .monospacedDigit()
                            .foregroundColor(.secondary)
                            .fixedSize()
                    }
                    .help((file.path as NSString).abbreviatingWithTildeInPath)
                }
            }
            .font(.system(size: 12))
        }
    }
}

// MARK: - Busy hours

/// Cost by weekday and hour. The headline is the busiest hour until the pointer picks another.
struct BusyHours: View {
    private struct Spot: Equatable { var weekday: Int; var hour: Int }

    /// Sunday first, 24 hours each
    let hours: [[Double]]
    @State private var hovered: Spot?

    private static let gap: CGFloat = 3
    private static let labels: CGFloat = 34
    private static let rowHeight: CGFloat = 15
    private static let hourHeight: CGFloat = 16

    /// In the order the user's calendar has them
    private var weekdays: [Int] { (0..<7).map { ($0 + Calendar.current.firstWeekday - 1) % 7 } }

    var body: some View {
        let shown = hovered ?? busiest
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(InsightsFormat.cost(hours[shown.weekday][shown.hour]))
                    .font(.system(size: 15, weight: .medium).monospacedDigit())
                Text("\(Calendar.current.shortWeekdaySymbols[shown.weekday]) \(Self.label(shown.hour))")
                    .font(.system(size: 12))
                    .foregroundColor(.secondary)
            }
            GeometryReader { geometry in
                let pitch = (geometry.size.width - Self.labels + Self.gap) / 24
                Canvas { context, _ in draw(in: context, pitch: pitch, marked: shown) }
                    .contentShape(Rectangle())
                    .onContinuousHover { phase in
                        if case .active(let point) = phase { hovered = spot(at: point, pitch: pitch) } else { hovered = nil }
                    }
            }
            .frame(height: Self.rowHeight * 7 + Self.hourHeight)
            .accessibilityElement()
            .accessibilityLabel(L.Insights.busyHours)
        }
    }

    private var busiest: Spot {
        var best = Spot(weekday: 0, hour: 0)
        for weekday in 0..<7 {
            for hour in 0..<24 where hours[weekday][hour] > hours[best.weekday][best.hour] { best = Spot(weekday: weekday, hour: hour) }
        }
        return best
    }

    private func spot(at point: CGPoint, pitch: CGFloat) -> Spot? {
        let hour = Int((point.x - Self.labels) / pitch)
        let row = Int(point.y / Self.rowHeight)
        guard point.x >= Self.labels, point.y >= 0, (0..<24).contains(hour), (0..<7).contains(row) else { return nil }
        return Spot(weekday: weekdays[row], hour: hour)
    }

    private func draw(in context: GraphicsContext, pitch: CGFloat, marked: Spot) {
        // By rank like Token Activity, or one expensive hour leaves all the others pale
        let ranked = hours.joined().filter { $0 > 0 }.sorted()
        let steps = [1, 2, 3].map { ranked.isEmpty ? 0 : ranked[ranked.count * $0 / 4] }
        for (row, weekday) in weekdays.enumerated() {
            let y = CGFloat(row) * Self.rowHeight
            let side = Self.rowHeight - Self.gap
            context.draw(Text(Calendar.current.shortWeekdaySymbols[weekday]).font(.system(size: 10)).foregroundColor(.secondary),
                         at: CGPoint(x: 0, y: y + side / 2), anchor: .leading)
            for hour in 0..<24 {
                let cost = hours[weekday][hour]
                let path = Path(roundedRect: CGRect(x: Self.labels + CGFloat(hour) * pitch, y: y, width: pitch - Self.gap, height: side),
                                cornerRadius: 2.5, style: .continuous)
                context.fill(path, with: .color(ActivityHeatmap.color(cost > 0 ? 1 + steps.filter { cost > $0 }.count : 0)))
                if marked == Spot(weekday: weekday, hour: hour) { context.stroke(path, with: .color(.primary.opacity(0.5)), lineWidth: 1) }
            }
        }
        for hour in stride(from: 0, to: 24, by: 6) {
            context.draw(Text(Self.label(hour)).font(.system(size: 10)).foregroundColor(.secondary),
                         at: CGPoint(x: Self.labels + CGFloat(hour) * pitch, y: Self.rowHeight * 7 + 2), anchor: .topLeading)
        }
    }

    private static func label(_ hour: Int) -> String {
        (Calendar.current.date(bySettingHour: hour, minute: 0, second: 0, of: Date()) ?? Date()).formatted(.dateTime.hour())
    }
}
