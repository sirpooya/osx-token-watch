//
//  WidgetSnapshot.swift
//  TokenWatch, in the app and in its widgets
//

import CoreGraphics
import Foundation

/// Everything the desktop widgets show. The app writes it to a file and the widgets only read it: they make
/// no request, open no log and know no login. The words come along in the language the app is set to.
nonisolated struct WidgetSnapshot: Codable, Equatable, Sendable {
    struct Limit: Codable, Equatable, Sendable, Identifiable {
        /// The account and the kind of limit
        var id: String
        /// "claude" or "codex"
        var provider: String
        /// "5-Hour Limit"
        var title: String
        /// The title with whose it is, for the list of limits to choose from
        var name: String
        var used: Double
        /// Six hex digits, nil in the Monochrome theme
        var color: String?
        /// Drawn as seven parts, like in the menu bar
        var isWeekly: Bool
        var resetsAt: Date?
        /// How long the whole window is. nil for extra usage, which has none.
        var window: TimeInterval?
        /// How it got here in this window, for the pace. Only the moments it changed, empty for Codex.
        var course: [Point] = []

        var account: String { id.components(separatedBy: "/")[0] }
    }

    struct Point: Codable, Equatable, Sendable {
        var time: Date
        var used: Double
    }

    struct Account: Codable, Equatable, Sendable, Identifiable {
        var id: String
        var provider: String
        /// "Claude (work@example.com)", for the list to choose from
        var name: String
        /// The email, only when there are several of one provider
        var detail: String?
    }

    /// From the logs on this Mac, kept up to date only while a widget asks for it
    struct Usage: Codable, Equatable, Sendable {
        /// The day it is about
        var day: Date
        /// "6 sessions" on that day, by provider and under "all"
        var sessions: [String: String]
        /// The last 30, oldest first, that day at the end
        var days: [Day]
        /// A column per week with a level (0 to 4) per day
        var activity: [[Int]]
        var streak: String?
    }

    struct Day: Codable, Equatable, Sendable {
        var claude = Spend()
        var codex = Spend()

        func spend(_ provider: String?) -> Spend {
            switch provider {
            case "claude": return claude
            case "codex": return codex
            default: return Spend(cost: claude.cost + codex.cost, tokens: claude.tokens + codex.tokens)
            }
        }
    }

    struct Spend: Codable, Equatable, Sendable {
        var cost = 0.0
        var tokens = 0
    }

    struct Words: Codable, Equatable, Sendable {
        var minutesLeft: String
        var hoursMinutesLeft: String
        var hoursLeft: String
        var daysLeft: String
        var today: String
        var days7: String
        var days30: String
        /// "%@ tokens"
        var tokens: String
        var creditsLeft: String
        var overPace: String
        var underPace: String
        var onPace: String
        var activity: String
        var empty: String
    }

    var accounts: [Account]
    var limits: [Limit]
    var usage: Usage?
    /// What is left of paid credits, by provider
    var credits: [String: String]
    var showsRemaining: Bool
    /// The Monochrome theme
    var isMonochrome = false
    var words: Words

    // MARK: - The File

    /// Posted by a widget that shows what is in the logs, since they are not read for nothing
    static let usageWanted = "in.pooya.tokenwatch.widget.usage"

    /// The widget's own home is a folder inside its sandbox, so the real one is asked for
    static var file: URL {
        let home = getpwuid(getuid()).flatMap { $0.pointee.pw_dir }.map { String(cString: $0) } ?? NSHomeDirectory()
        return URL(fileURLWithPath: home).appendingPathComponent("Library/Application Support/in.pooya.tokenwatch/widget.json")
    }

    static func load(from file: URL = file) -> WidgetSnapshot? {
        (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode(WidgetSnapshot.self, from: $0) }
    }

    func save(to file: URL) throws {
        try JSONEncoder().encode(self).write(to: file, options: .atomic)
    }

    // MARK: - At a Moment

    /// What a limit reads at some time. After its reset it is empty again, also when the Mac slept through it.
    func percentage(of limit: Limit, at date: Date) -> Double {
        let used = limit.resetsAt.map { $0 <= date } ?? false ? 0 : min(100, max(0, limit.used))
        return showsRemaining ? 100 - used : used
    }

    /// "2h left", one unit coarser the longer it is, like in the panel
    func timeLeft(of limit: Limit, at date: Date) -> String? {
        guard let reset = limit.resetsAt, reset > date else { return nil }
        let minutes = Int(ceil(reset.timeIntervalSince(date) / 60))
        if minutes < 60 { return String(format: words.minutesLeft, minutes) }
        if minutes < 120 { return String(format: words.hoursMinutesLeft, minutes / 60, minutes % 60) }
        if minutes < 1440 { return String(format: words.hoursLeft, minutes / 60) }
        return String(format: words.daysLeft, minutes / 1440)
    }

    /// The last days up to that moment. The app may not have written since yesterday, and then today is still empty.
    func days(_ count: Int, at date: Date, calendar: Calendar = .current) -> [Day] {
        guard let usage else { return [] }
        let missed = max(0, calendar.dateComponents([.day], from: usage.day, to: calendar.startOfDay(for: date)).day ?? 0)
        return Array((usage.days + Array(repeating: Day(), count: min(missed, count))).suffix(count))
    }

    func spend(days count: Int, provider: String?, at date: Date) -> Spend {
        days(count, at: date).map { $0.spend(provider) }.reduce(into: Spend()) {
            $0.cost += $1.cost
            $0.tokens += $1.tokens
        }
    }

    /// How far a limit is next to an even pace, which uses it up exactly at the reset
    struct Pace: Equatable {
        /// 0 to 1
        var elapsed: Double
        var used: Double
        /// From the start of the window to now, both 0 to 1
        var course: [CGPoint]

        /// In percentage points, more than 0 when it is used faster
        var difference: Int { Int((used - elapsed * 100).rounded()) }
    }

    /// nil without a window, and between the reset and the first use of the next one
    func pace(of limit: Limit, at date: Date) -> Pace? {
        guard let window = limit.window, window > 0, let reset = limit.resetsAt, reset > date else { return nil }
        let start = reset.addingTimeInterval(-window)
        let elapsed = date.timeIntervalSince(start) / window
        guard elapsed >= 0 else { return nil }
        let used = min(100, max(0, limit.used))
        let points = limit.course.filter { $0.time > start && $0.time < date }
            .map { CGPoint(x: $0.time.timeIntervalSince(start) / window, y: min(1, max(0, $0.used / 100))) }
        return Pace(elapsed: elapsed, used: used, course: [.zero] + points + [CGPoint(x: elapsed, y: used / 100)])
    }

    func paceText(_ pace: Pace) -> String {
        if pace.difference == 0 { return words.onPace }
        return String(format: pace.difference > 0 ? words.overPace : words.underPace, abs(pace.difference))
    }

    /// In the gallery, before the app has written anything
    static var sample: WidgetSnapshot {
        let now = Date()
        let hour: TimeInterval = 3600
        func limit(_ provider: String, _ title: String, _ used: Double, _ color: String, weekly: Bool, hours: Double, _ course: [Double] = []) -> Limit {
            let window = weekly ? 168 * hour : 5 * hour
            let reset = now.addingTimeInterval(hours * hour + 60)
            let start = reset.addingTimeInterval(-window)
            let step = now.timeIntervalSince(start) / Double(course.count + 1)
            return Limit(id: provider + "/" + title, provider: provider, title: title, name: title, used: used, color: color, isWeekly: weekly,
                         resetsAt: reset, window: window,
                         course: course.enumerated().map { Point(time: start.addingTimeInterval(Double($0.offset + 1) * step), used: $0.element) })
        }
        let shape = [0.7, 0.9, 0.3, 0.2, 1.1, 1.0, 0.8, 0.5, 1.3, 0.6, 0.2]
        let days = (0..<30).map { day -> Day in
            let size = day == 29 ? 0.6 : shape[day % shape.count] * (0.6 + Double(day) / 60)
            return Day(claude: Spend(cost: 15 * size, tokens: Int(36e6 * size)), codex: Spend(cost: 6.5 * size, tokens: Int(15e6 * size)))
        }
        return WidgetSnapshot(
            accounts: [Account(id: "claude", provider: "claude", name: "Claude"), Account(id: "codex", provider: "codex", name: "Codex")],
            limits: [limit("claude", "5-Hour Limit", 42, "34C759", weekly: false, hours: 2, [6, 11, 24, 30, 33]),
                     limit("claude", "Weekly", 78, "C084FC", weekly: true, hours: 72, [8, 19, 27, 27, 44, 58, 61, 70]),
                     limit("codex", "5-Hour Limit", 56, "2DD4BF", weekly: false, hours: 3), limit("codex", "Weekly", 31, "60A5FA", weekly: true, hours: 120)],
            usage: Usage(day: Calendar.current.startOfDay(for: now), sessions: ["all": "6 sessions", "claude": "4 sessions", "codex": "2 sessions"], days: days,
                         activity: (0..<22).map { week in (0..<7).map { day in (week * 5 + day * 3 + week * day) % 5 } }, streak: "12 day streak"),
            credits: ["codex": "1,240"],
            showsRemaining: false,
            words: Words(minutesLeft: "%dm left", hoursMinutesLeft: "%dh %dm left", hoursLeft: "%dh left", daysLeft: "%dd left", today: "Today",
                         days7: "7 Days", days30: "30 Days", tokens: "%@ tokens", creditsLeft: "Credits Left", overPace: "%d%% over pace",
                         underPace: "%d%% under pace", onPace: "On pace", activity: "Token Activity", empty: "Open TokenWatch")
        )
    }
}
