//
//  StatusMarkAnimator.swift
//  TokenWatch
//

import AppKit

/// Pops the mark of a service that is down in and out of the menu bar, like the preview in the settings. A status item only
/// takes a finished image, so every step is drawn as one.
@MainActor
final class StatusMarkAnimator {
    /// How big each mark is right now. 0 is gone and 1 is full size, the spring goes a little past 1 on its way in.
    private(set) var marks: [ProviderType: CGFloat] = [:]
    /// Draw the icon again
    var onFrame: (() -> Void)?

    var isMoving: Bool { timer != nil }

    private struct Move {
        let start = ProcessInfo.processInfo.systemUptime
        let isComing: Bool
        let from: CGFloat
    }

    private var moves: [ProviderType: Move] = [:]
    private var timer: Timer?

    func show(_ down: Set<ProviderType>) {
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else {
            stop()
            moves = [:]
            marks = Dictionary(uniqueKeysWithValues: down.map { ($0, 1) })
            onFrame?()
            return
        }
        for provider in ProviderType.allCases {
            let isComing = down.contains(provider)
            let wasComing = moves[provider]?.isComing ?? (marks[provider] != nil)
            if isComing != wasComing { moves[provider] = Move(isComing: isComing, from: marks[provider] ?? 0) }
        }
        guard !moves.isEmpty, timer == nil else { return }
        let timer = Timer(timeInterval: 1 / 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.step() }
        }
        // Goes on while a menu is open
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func step() {
        for (provider, move) in moves {
            let time = ProcessInfo.processInfo.systemUptime - move.start
            let progress = Self.spring(time)
            if move.isComing {
                let isDone = time > 0.7
                marks[provider] = isDone ? 1 : move.from + (1 - move.from) * progress
                if isDone { moves[provider] = nil }
            } else if progress >= 1 {
                marks[provider] = nil
                moves[provider] = nil
            } else {
                marks[provider] = move.from * (1 - progress)
            }
        }
        // Before the last frame, so that one is drawn as an icon at rest
        if moves.isEmpty { stop() }
        onFrame?()
    }

    private func stop() {
        timer?.invalidate()
        timer = nil
    }

    /// The spring the settings preview uses, from 0 to 1
    static func spring(_ time: TimeInterval, response: Double = 0.38, damping: Double = 0.62) -> CGFloat {
        let speed = 2 * Double.pi / response
        let swing = speed * (1 - damping * damping).squareRoot()
        return CGFloat(1 - exp(-damping * speed * time) * (cos(swing * time) + damping * speed / swing * sin(swing * time)))
    }
}
