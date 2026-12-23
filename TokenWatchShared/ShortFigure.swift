//
//  ShortFigure.swift
//  TokenWatch, in the app and in its widgets
//

import Foundation

/// Money and tokens, written the same everywhere
nonisolated enum ShortFigure {
    static func cost(_ value: Double, isAxis: Bool = false) -> String {
        if value > 0, value < 0.01 { return "<$0.01" }
        let digits = value >= 100 || (isAxis && value == value.rounded()) ? 0 : 2
        return "$" + value.formatted(.number.precision(.fractionLength(digits)).locale(Locale(identifier: "en_US")))
    }

    /// "1.3B", "25M", "812"
    static func tokens(_ value: Int) -> String {
        for (size, unit) in [(1e9, "B"), (1e6, "M"), (1e3, "K")] where Double(value) >= size {
            let short = Double(value) / size
            return String(format: short < 10 ? "%.1f" : "%.0f", locale: Locale(identifier: "en_US"), short) + unit
        }
        return "\(value)"
    }
}
