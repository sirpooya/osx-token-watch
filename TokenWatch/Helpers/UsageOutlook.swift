//
//  UsageOutlook.swift
//  TokenWatch
//

import Foundation

/// Where a limit ends up if it keeps being used at the pace so far. The detailed list says it in words.
nonisolated enum UsageOutlook: Equatable {
    /// Nothing is left
    case reached
    /// It runs out before it resets, in this many seconds
    case runsOut(in: TimeInterval)
    /// This much is still unused when it resets, in percent
    case left(Int)

    /// Before this much of the window has passed one busy minute would decide the whole figure
    static let minimumElapsedFraction = 0.15

    /// nil when there is nothing sensible to say: unused, too early, or a limit without a window
    static func make(used: Double, resetsAt: Date?, window: TimeInterval?, now: Date = Date()) -> UsageOutlook? {
        if used >= 100 { return .reached }
        guard used > 0, let resetsAt, let window, window > 0 else { return nil }
        let remaining = resetsAt.timeIntervalSince(now)
        let elapsed = window - remaining
        guard remaining > 0, elapsed >= window * minimumElapsedFraction else { return nil }

        let atReset = used * window / elapsed
        if atReset >= 100 { return .runsOut(in: elapsed * (100 - used) / used) }
        return .left(max(1, Int(100 - atReset)))
    }
}
