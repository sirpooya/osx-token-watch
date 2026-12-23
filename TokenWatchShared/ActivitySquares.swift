//
//  ActivitySquares.swift
//  TokenWatch, in the app and in its widgets
//

import SwiftUI

/// As many of the last weeks as fit, today at the end
struct ActivitySquares: View {
    let weeks: [[Int]]
    let gap: CGFloat

    static func color(_ level: Int) -> Color {
        level <= 0 ? Color.primary.opacity(0.06) : Color.green.opacity([0.3, 0.5, 0.75, 1][min(level, 4) - 1])
    }

    var body: some View {
        GeometryReader { geometry in
            let pitch = (geometry.size.height + gap) / 7
            let count = min(weeks.count, max(1, Int((geometry.size.width + gap) / pitch)))
            // Whatever is left over goes between the columns, so both edges are used
            let step = count > 1 ? (geometry.size.width - (pitch - gap)) / CGFloat(count - 1) : pitch
            ForEach(Array(weeks.suffix(count).enumerated()), id: \.offset) { column, week in
                ForEach(Array(week.enumerated()), id: \.offset) { row, level in
                    RoundedRectangle(cornerRadius: (pitch - gap) * 0.22, style: .continuous)
                        .fill(Self.color(level))
                        .frame(width: pitch - gap, height: pitch - gap)
                        .offset(x: CGFloat(column) * step, y: CGFloat(row) * pitch)
                }
            }
        }
    }
}
