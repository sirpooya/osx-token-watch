//
//  SettingSection.swift
//  TokenWatch
//
//  Created by Claude Code on 2026-08-22.
//

import SwiftUI

/// The General tab's grouped section:
/// a medium section header sitting *above* a rounded card, with the explanatory hint below it.
///
/// The metrics match `AboutView`'s private pieces, so both read as one system: radius 12 continuous, a `labelColor` 0.03 fill that
/// tracks appearance and the increase-contrast setting, and a 12pt row inset that the header and
/// hint align to rather than to the card's edge.
struct SettingSection<Content: View>: View {
    let icon: String
    let iconColor: Color
    let title: String
    let hint: String
    @ViewBuilder let content: Content

    /// `icon` / `iconColor` are accepted and ignored, exactly as `SettingCard` does, so moving a
    /// call site between the two needs no edit. The header glyphs were dropped from this tab.
    init(
        icon: String,
        iconColor: Color = .blue,
        title: String,
        hint: String = "",
        @ViewBuilder content: () -> Content
    ) {
        self.icon = icon
        self.iconColor = iconColor
        self.title = title
        self.hint = hint
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.system(size: 13, weight: .medium))
                .foregroundColor(.primary)
                .padding(.leading, Self.rowInset)

            VStack(alignment: .leading, spacing: 8) {
                content
            }
            .padding(.horizontal, Self.rowInset)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                // `.continuous` is the squircle curve; at radius 12 it reads as a smooth corner
                // rather than a tight arc.
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color(nsColor: .labelColor).opacity(0.03))
            )

            if !hint.isEmpty {
                Text(hint)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.leading, Self.rowInset)
            }
        }
    }

    /// Horizontal inset shared by the card's content, the header and the hint, so all three
    /// line up on one left edge.
    static var rowInset: CGFloat { 12 }
}

/// Hairline separator for use between rows inside a `SettingSection`.
///
/// A plain rectangle, not `Divider()`: the system separator draws under any overlay tint and its
/// colour cannot be lightened, so the exact hairline is set here instead.
struct SettingSectionDivider: View {
    var axis: Axis = .horizontal

    var body: some View {
        Rectangle()
            .fill(Color.settingLine)
            .frame(width: axis == .vertical ? 1 : nil, height: axis == .horizontal ? 1 : nil)
    }
}

extension View {
    /// The fixed column that General, Accounts and About share, centred in the window, so their
    /// cards are equally wide. Insights uses the full width for its charts.
    func settingColumn() -> some View {
        frame(maxWidth: 380, alignment: .leading)
            .frame(maxWidth: .infinity)
    }
}

extension View {
    /// The soft outline around the preview on the General tab. As wide as the cards and with their corners.
    func previewOutline() -> some View {
        overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.settingLine))
    }
}

extension Color {
    /// The one colour for every line in the settings window: under the tabs, beside the sidebar,
    /// between rows and around cards. They used to be four different greys.
    static let settingLine = Color.primary.opacity(0.08)
}

/// One row inside a `SettingSection`: title on the left, control pinned to the **trailing** edge,
/// with an optional description under the title.
///
/// The trailing edge is the point of this component. The controls used to sit immediately after
/// their labels, so four switches landed at four different x positions depending on how long each
/// label was, leaving a ragged column and a lot of dead space to the right. The same
/// shape as in macOS System Settings.
struct SettingRow<Trailing: View>: View {
    let title: String
    var description: String? = nil
    @ViewBuilder var trailing: Trailing

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 10) {
                // Regular weight, not medium. The section header above the card is 13pt medium,
                // so a medium row title read as a second header: "Notifications" and "Enable
                // Usage Notifications" looked like two stacked headings. Weight is what
                // separates the two levels here, since both sit at 13pt.
                Text(title)
                    .font(.system(size: 13, weight: .regular))
                Spacer(minLength: 10)
                trailing
            }

            if let description, !description.isEmpty {
                Text(description)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// A `SettingRow` whose control is the standard small switch. One component so a screenful of
/// toggles cannot drift into several sizes.
struct SettingToggleRow: View {
    let title: String
    var description: String? = nil
    @Binding var isOn: Bool

    var body: some View {
        SettingRow(title: title, description: description) {
            Toggle("", isOn: $isOn)
                .toggleStyle(.switch)
                .controlSize(.small)
                .labelsHidden()
                .focusable(false)
        }
    }
}
