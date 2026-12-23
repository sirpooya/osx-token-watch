//
//  TokenWatchWidgets.swift
//  TokenWatchWidget
//

import AppIntents
import SwiftUI
import WidgetKit

@main
struct TokenWatchWidgets: WidgetBundle {
    var body: some Widget {
        LimitWidget()
        LimitsWidget()
        SwitcherWidget()
        CostWidget()
        HistoryWidget()
        PaceWidget()
        PacesWidget()
        ActivityWidget()
    }
}

// MARK: - Timeline

struct UsageEntry<Choice>: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot
    let choice: Choice
}

/// One for every widget: they all draw the same file and differ in what can be chosen
struct UsageProvider<Choice: WidgetConfigurationIntent>: AppIntentTimelineProvider {
    /// Whether what is in the logs is shown, which the app reads only when a widget asks
    var needsUsage = false

    func placeholder(in context: Context) -> UsageEntry<Choice> {
        UsageEntry(date: Date(), snapshot: .sample, choice: Choice())
    }

    func snapshot(for configuration: Choice, in context: Context) async -> UsageEntry<Choice> {
        var snapshot = WidgetSnapshot.load() ?? .sample
        if context.isPreview {
            // The gallery has something to show for every widget
            if snapshot.limits.isEmpty { (snapshot.accounts, snapshot.limits) = (WidgetSnapshot.sample.accounts, WidgetSnapshot.sample.limits) }
            if snapshot.usage == nil { snapshot.usage = WidgetSnapshot.sample.usage }
        }
        return UsageEntry(date: Date(), snapshot: snapshot, choice: configuration)
    }

    /// The app has the widgets drawn again when a figure changes. In between only the time left moves, and
    /// that is worked out for the next two hours here.
    func timeline(for configuration: Choice, in context: Context) async -> Timeline<UsageEntry<Choice>> {
        // The large Limits has the cost under them
        if needsUsage || context.family == .systemLarge {
            CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                                 CFNotificationName(WidgetSnapshot.usageWanted as CFString), nil, nil, true)
        }
        let snapshot = WidgetSnapshot.load() ?? .nothing
        let now = Date()
        let end = now.addingTimeInterval(7200)
        let steps = stride(from: 0, to: 7200, by: 300).map { now.addingTimeInterval($0) }
        // Right at a reset too, when a limit is empty again
        let resets = snapshot.limits.compactMap(\.resetsAt).filter { $0 > now && $0 < end }
        let entries = (steps + resets).sorted().map { UsageEntry(date: $0, snapshot: snapshot, choice: configuration) }
        return Timeline(entries: entries, policy: .after(now.addingTimeInterval(900)))
    }
}

// MARK: - The Widgets

struct LimitWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "limit", intent: ChooseLimit.self, provider: UsageProvider()) { entry in
            LimitView(snapshot: entry.snapshot, date: entry.date, id: entry.choice.limit?.id).widgetBackground()
        }
        .configurationDisplayName("Limit")
        .description("One limit as a ring.")
        .supportedFamilies([.systemSmall])
    }
}

struct LimitsWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "limits", intent: ChooseAccount.self, provider: UsageProvider()) { entry in
            LimitsView(snapshot: entry.snapshot, date: entry.date, account: entry.choice.account?.id).widgetBackground()
        }
        .configurationDisplayName("Limits")
        .description("The limits of one account or of all.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

/// The only one with buttons, and so without anything to choose under Edit Widget
struct SwitcherWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "switcher", intent: NoChoice.self, provider: UsageProvider(needsUsage: true)) { entry in
            SwitcherView(snapshot: entry.snapshot, date: entry.date, selected: SwitchAccount.selected).widgetBackground()
        }
        .configurationDisplayName("Switcher")
        .description("One account at a time, with buttons to switch.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

struct NoChoice: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Switcher"
}

struct CostWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "today", intent: ChooseFigure.self, provider: UsageProvider(needsUsage: true)) { entry in
            CostView(snapshot: entry.snapshot, date: entry.date, figure: entry.choice.figure, provider: entry.choice.provider.provider)
                .widgetBackground()
        }
        .configurationDisplayName("Cost")
        .description("Today, the last 30 days or the credits left.")
        .supportedFamilies([.systemSmall])
    }
}

struct HistoryWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "history", intent: ChooseProvider.self, provider: UsageProvider(needsUsage: true)) { entry in
            HistoryView(snapshot: entry.snapshot, date: entry.date, provider: entry.choice.provider.provider).widgetBackground()
        }
        .configurationDisplayName("Cost History")
        .description("What every day cost, with totals.")
        .supportedFamilies([.systemMedium, .systemLarge])
    }
}

struct PaceWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "pace", intent: ChoosePacedLimit.self, provider: UsageProvider()) { entry in
            PaceView(snapshot: entry.snapshot, date: entry.date, id: entry.choice.limit?.id).widgetBackground()
        }
        .configurationDisplayName("Pace")
        .description("A limit next to an even pace.")
        .supportedFamilies([.systemMedium])
    }
}

struct PacesWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "paces", intent: ChooseAccount.self, provider: UsageProvider()) { entry in
            PacesView(snapshot: entry.snapshot, date: entry.date, account: entry.choice.account?.id).widgetBackground()
        }
        .configurationDisplayName("Pace of Two Limits")
        .description("Both limits of an account next to an even pace.")
        .supportedFamilies([.systemMedium])
    }
}

struct ActivityWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "activity", intent: NoChoice.self, provider: UsageProvider(needsUsage: true)) { entry in
            ActivityView(snapshot: entry.snapshot).widgetBackground()
        }
        .configurationDisplayName("Token Activity")
        .description("How busy every day was.")
        .supportedFamilies([.systemMedium])
    }
}

private extension View {
    func widgetBackground() -> some View { containerBackground(.background, for: .widget) }
}

extension WidgetSnapshot {
    /// The app was never opened
    static var nothing: WidgetSnapshot {
        WidgetSnapshot(accounts: [], limits: [], usage: nil, credits: [:], showsRemaining: false, words: sample.words)
    }
}
