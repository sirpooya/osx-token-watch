//
//  ToolbarButton.swift
//  TokenWatch
//
//  Created by Claude Code on 2025-12-02.
//

import SwiftUI

/// One settings tab item: glyph over a caption, for `SettingsTabBar`, which draws the selection pill.
///
/// The
/// selected item is primary, not accent-tinted: the grey pill already marks it, the same way
/// `SettingSegments` does, and blue on grey said it twice. All items share one fixed width so the pills line up evenly; 76pt fits the longest
/// localized label at 11pt with a little air either side.
struct ToolbarButton: View {
    let icon: String
    let title: String
    let isSelected: Bool
    let action: () -> Void

    static let width: CGFloat = 76
    static let pill = RoundedRectangle(cornerRadius: 9, style: .continuous)

    var body: some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Image(systemName: icon)
                    .font(.system(size: 18))
                    .symbolRenderingMode(.monochrome)  // hierarchical drew some glyphs in two tones and others in one
                    .frame(height: 20)
                Text(title)
                    .font(.system(size: 11))
                    .lineLimit(1)
            }
            .foregroundStyle(isSelected ? Color.primary : .secondary)
            .frame(width: Self.width)
            .padding(.vertical, 4)
            // A .frame alone is not hit-testable; the gap around the glyph would swallow clicks.
            .contentShape(Self.pill)
        }
        .buttonStyle(.plain)
        .focusable(false)
    }
}
