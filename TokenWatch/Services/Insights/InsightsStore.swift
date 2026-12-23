//
//  InsightsStore.swift
//  TokenWatch
//

import Combine
import Foundation
import OSLog

enum InsightsPeriod: CaseIterable {
    case today, days7, month, days30, days90

    /// How many days it covers, for the month all of them
    nonisolated func days(now: Date = Date(), calendar: Calendar = .current) -> Int {
        switch self {
        case .today: return 1
        case .days7: return 7
        case .month: return calendar.range(of: .day, in: .month, for: now)?.count ?? 30
        case .days30: return 30
        case .days90: return 90
        }
    }

    /// Whole days, today included
    nonisolated func start(now: Date = Date(), calendar: Calendar = .current) -> Date {
        if self == .month { return calendar.dateInterval(of: .month, for: now)?.start ?? now }
        return calendar.date(byAdding: .day, value: 1 - days(now: now, calendar: calendar), to: calendar.startOfDay(for: now)) ?? now
    }

    /// The same stretch of time before it, up to the same time of day: a morning would lose against a whole
    /// yesterday
    nonisolated func before(now: Date = Date(), calendar: Calendar = .current) -> (start: Date, end: Date)? {
        let (unit, count): (Calendar.Component, Int) = self == .month ? (.month, 1) : (.day, days(now: now, calendar: calendar))
        guard let start = calendar.date(byAdding: unit, value: -count, to: start(now: now, calendar: calendar)),
              let end = calendar.date(byAdding: unit, value: -count, to: now) else { return nil }
        return (start, end)
    }
}

/// What the Insights tab shows. The logs are only read while the tab is open, never in the background,
/// and the parsed rows are let go again once the reports are made.
@MainActor
final class InsightsStore: ObservableObject {
    static let shared = InsightsStore()

    /// Of every project
    @Published private(set) var reports: [InsightsPeriod: InsightsReport] = [:]
    /// The one project the tab is narrowed down to, nil for all of them
    @Published private(set) var project: String?
    /// Of that project. Empty for the moment it takes to make them.
    @Published private(set) var projectReports: [InsightsPeriod: InsightsReport] = [:]
    /// One column of the chart, a day or an hour, whose sessions are looked at
    @Published private(set) var column: DateInterval?
    /// Of that column, and of the project if there is one
    @Published private(set) var columnReport: InsightsReport?
    /// What became of each session's work. Empty until git was asked.
    @Published private(set) var outcomes: [String: SessionOutcome] = [:]
    /// Nil until all the logs are read, like the longer periods in `reports`
    @Published private(set) var waste: [WasteFinding]?
    /// The last year, week by week
    @Published private(set) var activity: [ActivityLog.Week] = []
    /// 0 to 1 while reading, nil when idle
    @Published private(set) var progress: Double?

    private var lastRefresh = Date.distantPast
    private static let refreshInterval: TimeInterval = 60
    private nonisolated static let cacheName = "insights.plist"

    private struct Result: Sendable {
        var reports: [InsightsPeriod: InsightsReport]
        var waste: [WasteFinding]?
        var activity: [ActivityLog.Week]
        var outcomes: [String: SessionOutcome]?
    }

    private init() {}

    /// Shows what was saved, then reads what is new since. The very first time there is nothing saved: the
    /// last days are read and shown before the rest.
    func refresh() {
        guard progress == nil, Date().timeIntervalSince(lastRefresh) > Self.refreshInterval else { return }
        progress = 0
        let home = URL(fileURLWithPath: NSHomeDirectory())
        let folder = Self.folder
        Task {
            let isFirst = reports.isEmpty
            let results = AsyncStream<Result> { stream in
                Task.detached(priority: .userInitiated) {
                    Self.read(home: home, folder: folder, showsSaved: isFirst, show: { stream.yield($0) }) { fraction in
                        Task { @MainActor in self.advance(to: fraction) }
                    }
                    stream.finish()
                }
            }
            for await result in results {
                reports = result.reports
                waste = result.waste
                activity = result.activity
                if let found = result.outcomes { outcomes = found }
            }
            lastRefresh = Date()
            progress = nil
            makeProjectReports()
            makeColumnReport()
        }
    }

    func select(project: String?) {
        guard project != self.project else { return }
        self.project = project
        projectReports = [:]
        makeProjectReports()
        select(column: column)
    }

    func select(column: DateInterval?) {
        self.column = column
        columnReport = nil
        makeColumnReport()
    }

    private func makeColumnReport() {
        guard let column else { return }
        let cache = Self.folder.appendingPathComponent(Self.cacheName)
        let project = project
        Task {
            let report = await Task.detached(priority: .userInitiated) {
                InsightsReport(index: Self.savedIndex(cache), since: column.start, until: column.end, byHour: true, project: project)
            }.value
            if self.column == column, self.project == project { columnReport = report }
        }
    }

    /// Today, the last 30 days and the last year for the desktop widgets, without the tab being open. nil while the tab reads by
    /// itself, the widgets ask again.
    func widgetFigures() async -> (today: InsightsReport, days: [PanelUsage.Day], activity: [ActivityLog.Week])? {
        guard progress == nil else { return nil }
        let folder = Self.folder
        return await Task.detached(priority: .utility) {
            let cache = folder.appendingPathComponent(Self.cacheName)
            var index = UsageLogIndex.load(from: cache)
            if index.update(home: URL(fileURLWithPath: NSHomeDirectory()), progress: { _ in }) { try? index.save(to: cache) }
            return (InsightsReport(index: index, since: InsightsPeriod.today.start(), byHour: true),
                    PanelUsage(index: index).days,
                    Self.activity(index, file: folder.appendingPathComponent("activity.json")))
        }.value
    }

    /// For the panel's Usage tab. With `showsSaved` it shows what was saved before reading what is new, and the very
    /// first time the last days before the rest.
    nonisolated static func readPanelUsage(showsSaved: Bool, show: (PanelUsage) -> Void) {
        let cache = folder.appendingPathComponent(cacheName)
        let home = URL(fileURLWithPath: NSHomeDirectory())
        var index = UsageLogIndex.load(from: cache)
        if index.files.isEmpty {
            _ = index.update(home: home, recent: InsightsPeriod.days7.start()) { _ in }
            show(PanelUsage(index: index))
        } else if showsSaved {
            index.readTitles(home: home)
            show(PanelUsage(index: index))
        }
        if index.update(home: home, progress: { _ in }) {
            do {
                try index.save(to: cache)
            } catch {
                Logger.settings.error("InsightsStore: save failed: \(error.localizedDescription)")
            }
        }
        show(PanelUsage(index: index))
    }

    private nonisolated static func savedIndex(_ cache: URL) -> UsageLogIndex {
        var index = UsageLogIndex.load(from: cache)
        index.readTitles(home: URL(fileURLWithPath: NSHomeDirectory()))
        return index
    }

    /// From the saved index, so the rows of every project do not have to stay in memory
    private func makeProjectReports() {
        guard let project else { return }
        let cache = Self.folder.appendingPathComponent(Self.cacheName)
        Task {
            let reports = await Task.detached(priority: .userInitiated) {
                Self.reports(Self.savedIndex(cache), project: project)
            }.value
            // Another one can be chosen by now
            if self.project == project { projectReports = reports }
        }
    }

    private nonisolated static func reports(
        _ index: UsageLogIndex, project: String? = nil, periods: [InsightsPeriod] = InsightsPeriod.allCases, isComplete: Bool = true
    ) -> [InsightsPeriod: InsightsReport] {
        let now = Date()
        let lock = NSLock()
        var reports: [InsightsPeriod: InsightsReport] = [:]
        DispatchQueue.concurrentPerform(iterations: periods.count) { number in
            let period = periods[number]
            let start = period.start(now: now)
            var report = InsightsReport(index: index, since: start, byHour: period == .today, project: project)
            if isComplete, let before = period.before(now: now),
               UsageComparison.isPossible(index, from: before.start, for: Set(report.days.map(\.provider))) {
                report.comparison = UsageComparison(
                    now: report, before: InsightsReport(index: index, since: before.start, until: before.end, project: project))
            }
            lock.lock()
            reports[period] = report
            lock.unlock()
        }
        return reports
    }

    /// Steps of a percent, and never back: the readers finish in any order
    private func advance(to fraction: Double) {
        guard let progress, fraction >= progress + 0.01 else { return }
        self.progress = fraction
    }

    private nonisolated static func read(
        home: URL, folder: URL, showsSaved: Bool, show: (Result) -> Void, progress: @escaping @Sendable (Double) -> Void
    ) {
        let cache = folder.appendingPathComponent(cacheName)
        var index = UsageLogIndex.load(from: cache)
        let activityFile = folder.appendingPathComponent("activity.json")
        if showsSaved, !index.files.isEmpty {
            index.readTitles(home: home)
            show(Result(reports: reports(index), waste: WasteFinder.findings(index: index, home: home), activity: activity(index, file: activityFile)))
        } else if index.files.isEmpty {
            let week = InsightsPeriod.days7.start()
            _ = index.update(home: home, recent: week) { progress($0 / 2) }
            show(Result(reports: reports(index, periods: [.today, .days7], isComplete: false), waste: nil, activity: []))
        }
        if index.update(home: home, progress: progress) {
            do {
                try index.save(to: cache)
            } catch {
                Logger.settings.error("InsightsStore: save failed: \(error.localizedDescription)")
            }
        }
        var result = Result(reports: reports(index), waste: WasteFinder.findings(index: index, home: home), activity: activity(index, file: activityFile))
        show(result)
        // Last: asking git about every repository takes a moment
        result.outcomes = OutcomeFinder.outcomes(index: index, home: home)
        show(result)
    }

    private nonisolated static func activity(_ index: UsageLogIndex, file: URL) -> [ActivityLog.Week] {
        let saved = (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode(ActivityLog.self, from: $0) } ?? ActivityLog()
        var log = saved
        log.merge(index)
        if log != saved {
            do {
                try JSONEncoder().encode(log).write(to: file, options: .atomic)
            } catch {
                Logger.settings.error("InsightsStore: saving the activity failed: \(error.localizedDescription)")
            }
        }
        return log.year()
    }

    private nonisolated static var folder: URL {
        let folder = URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support/in.pooya.tokenwatch")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }
}
