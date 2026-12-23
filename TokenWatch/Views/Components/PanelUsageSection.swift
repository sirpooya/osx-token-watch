//
//  PanelUsageSection.swift
//  TokenWatch
//

import SwiftUI

/// The panel's Usage tab: what today, yesterday or the last 30 days cost, and which sessions the next message
/// is still cheap in
struct PanelUsageSection: View {
    private enum Period: CaseIterable { case today, yesterday, days30 }

    @ObservedObject var store: PanelUsageStore
    @ObservedObject private var settings = UserSettings.shared
    /// Everything in the tab is about this provider only, both when nil
    @State private var only: ProviderType?
    @State private var period = Period.today
    @State private var hovered: Date?
    @State private var showsAllCaches = false

    private static let chartHeight: CGFloat = 56
    private static let models = 3
    private static let caches = 5

    var body: some View {
        Group {
            if let usage = store.usage {
                VStack(alignment: .leading, spacing: 16) {
                    spend(usage)
                    let caches = usage.caches.filter { shows($0.provider) }
                    if !caches.isEmpty { cacheList(caches) }
                }
            } else {
                VStack(spacing: 10) {
                    ProgressView().controlSize(.small)
                    Text(L.Insights.reading).font(.system(size: 12)).foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity, minHeight: 180)
            }
        }
        .padding(.horizontal, 16)
        .onAppear { store.start() }
        .onDisappear { store.stop() }
    }

    // MARK: - Cost

    private func title(of period: Period) -> String {
        switch period {
        case .today: return L.Insights.today
        case .yesterday: return L.PanelUsage.yesterday
        case .days30: return L.History.range30d
        }
    }

    private func days(of usage: PanelUsage) -> [PanelUsage.Day] {
        switch period {
        case .today: return usage.days.suffix(1)
        case .yesterday: return Array(usage.days.suffix(2).prefix(1))
        case .days30: return usage.days
        }
    }

    private func shows(_ provider: ProviderType) -> Bool { only == nil || only == provider }

    private func cost(_ day: PanelUsage.Day, _ provider: ProviderType) -> Double { shows(provider) ? day.cost(provider) : 0 }

    @ViewBuilder
    private func spend(_ usage: PanelUsage) -> some View {
        let columns = period == .days30 ? usage.days : Array(usage.days.suffix(7))
        let pointed = columns.first { $0.date == hovered }
        let chosen = days(of: usage)
        let total = PanelUsage.total(of: pointed.map { [$0] } ?? chosen)
        let sum = total.filter { shows($0.key.provider) }.values.reduce(UsageAmount(), +)

        VStack(alignment: .leading, spacing: 12) {
            let day = pointed.map { $0.date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day().locale(settings.appLocale)) }
            let hasBoth = Set(PanelUsage.total(of: usage.days).keys.map(\.provider)).count > 1
            // A large sum leaves no room for the tokens beside the two menus
            ViewThatFits(in: .horizontal) {
                headline(sum, note: day ?? L.Insights.tokens(InsightsFormat.tokens(sum.tokens)), hasBoth: hasBoth)
                headline(sum, note: day ?? InsightsFormat.tokens(sum.tokens), hasBoth: hasBoth)
                headline(sum, note: nil, hasBoth: hasBoth)
            }

            chart(columns, highlighted: pointed.map { [$0.date] } ?? Set(chosen.map(\.date)))
            // The days are not part of the breakdown, so it stays put while the pointer moves over them
            breakdown(PanelUsage.total(of: chosen).filter { shows($0.key.provider) })

            Text(L.Insights.priceHint)
                .font(.system(size: 10))
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func headline(_ sum: UsageAmount, note: String?, hasBoth: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(InsightsFormat.cost(sum.cost))
                .font(.system(size: 24, weight: .semibold, design: .rounded).monospacedDigit())
            if let note {
                Text(note).font(.system(size: 12)).foregroundColor(.secondary)
            }
            Spacer(minLength: 4)
            if hasBoth {
                SettingMenu(title: only.map(InsightsFormat.name) ?? L.PanelUsage.all, selection: $only) {
                    Text(L.PanelUsage.all).tag(ProviderType?.none)
                    ForEach([ProviderType.claude, .codex], id: \.self) { Text(InsightsFormat.name($0)).tag(ProviderType?.some($0)) }
                }
                // A menu hangs over its trailing edge, which is meant for the end of a row
                .padding(.trailing, 3)
            }
            SettingMenu(title: title(of: period), selection: $period) {
                ForEach(Period.allCases, id: \.self) { Text(title(of: $0)).tag($0) }
            }
        }
        .lineLimit(1)
    }

    /// Grey like every other bar of the panel in Monochrome
    private func color(_ provider: ProviderType) -> Color {
        guard settings.iconStyleMode == .monochrome else { return InsightsFormat.color(provider) }
        return provider == .claude ? UsageLimitBar.monochromeFill : .primary.opacity(0.35)
    }

    private func chart(_ days: [PanelUsage.Day], highlighted: Set<Date>) -> some View {
        let most = max(days.map { cost($0, .claude) + cost($0, .codex) }.max() ?? 0, 0.01)
        let isWeek = days.count <= 7
        let radius: CGFloat = isWeek ? 4 : 2

        return HStack(alignment: .bottom, spacing: 0) {
            ForEach(days) { day in
                let claude = cost(day, .claude) / most * Self.chartHeight
                let codex = cost(day, .codex) / most * Self.chartHeight
                VStack(spacing: 5) {
                    // Codex on Claude, cut to one round top. A day without usage keeps a thin line.
                    VStack(spacing: 0) {
                        if codex > 0 { color(.codex).frame(height: codex) }
                        if claude > 0 { color(.claude).frame(height: claude) }
                        if claude + codex <= 0 { Color.primary.opacity(0.15).frame(height: 2) }
                    }
                    .frame(width: isWeek ? 24 : 5)
                    .clipShape(UnevenRoundedRectangle(topLeadingRadius: radius, topTrailingRadius: radius))
                    .opacity(highlighted.contains(day.date) ? 1 : 0.35)
                    .frame(height: Self.chartHeight, alignment: .bottom)

                    if isWeek {
                        Text(day.date.formatted(.dateTime.weekday(.abbreviated).locale(settings.appLocale)))
                            .font(.system(size: 10))
                            .foregroundColor(highlighted.contains(day.date) ? .primary : .secondary)
                    }
                }
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle())
                .onHover { inside in hovered = inside ? day.date : (hovered == day.date ? nil : hovered) }
                .accessibilityElement()
                .accessibilityLabel(day.date.formatted(date: .abbreviated, time: .omitted))
                .accessibilityValue(InsightsFormat.cost(cost(day, .claude) + cost(day, .codex)))
            }
        }
        .animation(.easeOut(duration: 0.12), value: highlighted)
    }

    /// Each provider with its models, the most expensive first
    @ViewBuilder
    private func breakdown(_ total: [PanelUsage.Model: UsageAmount]) -> some View {
        if total.isEmpty {
            Text(L.Insights.noUsage).font(.system(size: 12)).foregroundColor(.secondary)
        } else {
            VStack(alignment: .leading, spacing: 10) {
                ForEach([ProviderType.claude, .codex], id: \.self) { provider in
                    let models = total.filter { $0.key.provider == provider }
                        .sorted { ($0.value.cost, $0.value.tokens, $0.key.id) > ($1.value.cost, $1.value.tokens, $1.key.id) }
                    if !models.isEmpty {
                        let cost = models.reduce(0) { $0 + $1.value.cost }
                        let rest = models.dropFirst(Self.models).map(\.value)
                        VStack(spacing: 5) {
                            // With one provider its name and cost are already at the top
                            if only == nil {
                                HStack(spacing: 6) {
                                    Circle().fill(color(provider)).frame(width: 7, height: 7)
                                    Text(InsightsFormat.name(provider))
                                    Spacer(minLength: 0)
                                    Text(InsightsFormat.cost(cost)).monospacedDigit()
                                }
                                .font(.system(size: 12, weight: .medium))
                            }
                            ForEach(models.prefix(Self.models), id: \.key) { model, amount in
                                line(ModelPrices.displayName(model.id), amount, of: cost)
                            }
                            if !rest.isEmpty { line(L.Insights.other, rest.reduce(UsageAmount(), +), of: cost) }
                        }
                    }
                }
            }
        }
    }

    private func line(_ name: String, _ amount: UsageAmount, of cost: Double) -> some View {
        // A model without a known price has tokens and no cost
        let isPriced = amount.cost > 0
        return HStack(spacing: 8) {
            Text(name)
            Spacer(minLength: 0)
            if isPriced { Text(InsightsFormat.percent(amount.cost / cost)) }
            Text(isPriced ? InsightsFormat.cost(amount.cost) : L.Insights.tokens(InsightsFormat.tokens(amount.tokens)))
                .frame(minWidth: 52, alignment: .trailing)
        }
        .font(.system(size: 12).monospacedDigit())
        .foregroundColor(.secondary)
        .lineLimit(1)
        .padding(.leading, only == nil ? 13 : 0)
    }

    // MARK: - Cache

    private func cacheList(_ caches: [SessionCache]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Rectangle().fill(Color.primary.opacity(0.08)).frame(height: 1)

            Text(L.PanelUsage.cache)
                .font(.system(size: 12, weight: .medium))
                .padding(.top, 4)
                .help(L.PanelUsage.cacheHint)

            // A session goes cold by itself while the panel stays open
            TimelineView(.periodic(from: .now, by: 15)) { context in
                VStack(spacing: 9) {
                    ForEach(showsAllCaches ? caches : Array(caches.prefix(Self.caches))) { row($0, now: context.date) }
                }
            }
            if caches.count > Self.caches {
                Button(showsAllCaches ? L.Insights.showLess : L.Insights.showAll(caches.count)) { showsAllCaches.toggle() }
                    .buttonStyle(.plain)
                    .focusable(false)
                    .font(.system(size: 12))
                    .foregroundColor(.secondary)
            }
        }
    }

    private func row(_ cache: SessionCache, now: Date) -> some View {
        let isWarm = cache.isWarm(now: now)
        return HStack(spacing: 9) {
            if let mark = cache.provider == .claude ? ImageHelper.createClaudeMark(size: 15) : ImageHelper.createCodexMark(size: 15) {
                Image(nsImage: mark).resizable().frame(width: 15, height: 15)
            }
            VStack(alignment: .leading, spacing: 0) {
                Text(cache.title.isEmpty ? L.Insights.untitled : cache.title)
                    .font(.system(size: 12, weight: .medium))
                Text(state(of: cache, isWarm: isWarm))
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)

            // Nothing for Codex, whose cache nobody can look into
            if cache.expires != nil {
                Image(systemName: isWarm ? "flame.fill" : "snowflake")
                    .font(.system(size: 12))
                    .foregroundColor(isWarm ? .orange : .secondary)
                    .accessibilityHidden(true)
            }
        }
        .help([cache.title, InsightsFormat.project(cache.project), L.PanelUsage.cacheHint].filter { !$0.isEmpty }.joined(separator: "\n"))
    }

    private func state(of cache: SessionCache, isWarm: Bool) -> String {
        guard let expires = cache.expires else { return L.PanelUsage.fromCache(InsightsFormat.percent(cache.share)) }
        return isWarm ? L.PanelUsage.warm(until: TimeFormatHelper.formatTimeOnly(expires))
            : L.PanelUsage.cold(InsightsFormat.tokens(cache.tokens))
    }
}
