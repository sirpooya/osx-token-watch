//
//  ModelPrices.swift
//  TokenWatch
//

import Foundation

/// Published API prices in USD per million tokens. A subscription is not billed by token: this is
/// what the same work would cost on the API, and the only fair way to weigh the token kinds.
///
/// As published on 2026-12-22. The Claude ones match the costs Claude Code writes into its own logs.
/// A model that is not listed has no price and is shown as such, never guessed.
nonisolated struct ModelPrices {
    var input: Double
    var output: Double
    /// Kept for 5 minutes. An hour costs twice the input price.
    var cacheWrite: Double
    var cacheRead: Double
    /// Above this many prompt tokens the long prices apply
    var longThreshold = Int.max
    var longInput = 1.0
    var longOutput = 1.0

    private init(_ input: Double, _ output: Double, read: Double, write: Double? = nil) {
        self.input = input
        self.output = output
        cacheWrite = write ?? input * 1.25
        cacheRead = read
    }

    private func long(above threshold: Int, input: Double, output: Double) -> Self {
        var copy = self
        copy.longThreshold = threshold
        copy.longInput = input
        copy.longOutput = output
        return copy
    }

    private static func gpt(_ input: Double, _ output: Double, read: Double) -> Self {
        Self(input, output, read: read).long(above: 272_000, input: 2, output: 1.5)
    }

    private static let table: [String: ModelPrices] = [
        "claude-fable-5-2": .init(8, 40, read: 0.2),
        "claude-fable-5-1": .init(10, 50, read: 0.25),
        "claude-fable-5": .init(10, 50, read: 1),
        "claude-opus-5-6": .init(4, 20, read: 0.2),
        "claude-opus-5-5": .init(4, 20, read: 0.2),
        "claude-opus-5": .init(5, 25, read: 0.5),
        "claude-opus-4-8": .init(5, 25, read: 0.5),
        "claude-opus-4-7": .init(5, 25, read: 0.5),
        "claude-opus-4-6": .init(5, 25, read: 0.5),
        "claude-opus-4-5": .init(5, 25, read: 0.5),
        "claude-sonnet-5-6": .init(2, 10, read: 0.1),
        "claude-sonnet-5-5": .init(2, 10, read: 0.1),
        "claude-sonnet-5": .init(2, 10, read: 0.2),
        "claude-sonnet-4-6": .init(3, 15, read: 0.3),
        "claude-sonnet-4-5": .init(3, 15, read: 0.3),
        "claude-haiku-5-5": Self(0.1, 0.5, read: 0.01).long(above: 100_000, input: 5, output: 5),
        "claude-haiku-4-5": .init(1, 5, read: 0.1),
        "gpt-6.3-astra": .gpt(8, 40, read: 0.4),
        "gpt-6.2-astra": .gpt(8, 40, read: 0.4),
        "gpt-6.2-sol": .gpt(2, 10, read: 0.1),
        "gpt-6.1-sol": .gpt(2, 10, read: 0.1),
        "gpt-6.1-terra": .gpt(1, 5, read: 0.05),
        "gpt-6-astra": .gpt(10, 50, read: 1),
        "gpt-6-sol": .gpt(2, 10, read: 0.2),
        "gpt-6-luna": .gpt(0.1, 0.5, read: 0.01),
        "gpt-5.6-sol": .gpt(5, 30, read: 0.5),
        "gpt-5.6-codex": .gpt(5, 30, read: 0.5),
        "gpt-5.6-luna": .gpt(0.2, 1.2, read: 0.02),
        // Codex's own reviews, which run on GPT-5.6 Luna
        "codex-auto-review": .gpt(0.2, 1.2, read: 0.02)
    ]

    /// Drops what does not change the price: "[1m]" and a date at the end
    static func baseName(_ model: String) -> String {
        model.replacingOccurrences(of: #"(\[.*\]|-20\d{6}|-20\d\d-\d\d-\d\d)$"#, with: "", options: .regularExpression)
    }

    static func of(_ model: String) -> ModelPrices? { table[baseName(model)] }

    /// "Opus 5.6", "GPT-6.2 Sol"
    static func displayName(_ model: String) -> String {
        let name = baseName(model)
        let parts = name.split(separator: "-").map(String.init)
        if parts.first == "claude", parts.count >= 3 {
            return parts[1].capitalized + " " + parts[2...].joined(separator: ".")
        }
        if parts.first == "gpt", parts.count >= 2 {
            return (["GPT-" + parts[1]] + parts.dropFirst(2).map(\.capitalized)).joined(separator: " ")
        }
        return parts.map(\.capitalized).joined(separator: " ")
    }

    func cost(of call: UsageCall) -> TokenCost {
        let isLong = call.prompt > longThreshold
        let rate = (call.isFast ? 2 : 1) / 1_000_000.0
        let prompt = rate * (isLong ? longInput : 1)
        return TokenCost(
            input: Double(call.input) * input * prompt,
            output: Double(call.output) * output * (isLong ? longOutput : 1) * rate,
            cacheRead: Double(call.cacheRead) * cacheRead * prompt,
            cacheWrite: (Double(call.cacheWrite5m) * cacheWrite + Double(call.cacheWrite1h) * input * 2) * prompt
        )
    }

    /// The model of the same maker that does simple work for less, nil when this is not one of the big ones
    static func cheaper(than model: String) -> String? {
        if model.hasPrefix("claude-opus") || model.hasPrefix("claude-fable") { return "claude-sonnet-5-6" }
        return model.hasPrefix("gpt-") && model.hasSuffix("-astra") ? "gpt-6.2-sol" : nil
    }
}

/// What one reply cost, by kind of token
nonisolated struct TokenCost {
    var input = 0.0
    var output = 0.0
    var cacheRead = 0.0
    var cacheWrite = 0.0

    var total: Double { input + output + cacheRead + cacheWrite }

    static func += (cost: inout TokenCost, more: TokenCost) {
        cost.input += more.input
        cost.output += more.output
        cost.cacheRead += more.cacheRead
        cost.cacheWrite += more.cacheWrite
    }
}
