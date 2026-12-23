//
//  SettingMenu.swift
//  TokenWatch
//

import SwiftUI

/// The pop-up menu for a `SettingRow`, in System Settings' borderless look: the current value and a
/// small chevron, with a capsule that only appears on hover.
///
/// The stock `.menu` picker draws a permanent grey bezel, which reads as a grey box on a grey card.
/// The menu itself is still the system's, checkmark included.
struct SettingMenu<Value: Hashable, Options: View>: View {
    /// The current choice, as shown in the row
    let title: String
    @Binding var selection: Value
    /// Lets a long title be cut when the row is tight
    var canShrink = false
    /// `Text(...).tag(...)` items, exactly as a `Picker` takes them
    @ViewBuilder var options: Options

    @State private var isHovering = false

    private static var inset: CGFloat { 9 }

    var body: some View {
        Menu {
            Picker("", selection: $selection) { options }
                .pickerStyle(.inline)
                .labelsHidden()
        } label: {
            HStack(spacing: 5) {
                Text(title)
                    .font(.system(size: 13))
                    .lineLimit(1)
                    .truncationMode(.middle)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 9, weight: .semibold))
                    .accessibilityHidden(true)
            }
            .foregroundColor(isHovering ? .primary : .secondary)
            .padding(.horizontal, Self.inset)
            .padding(.vertical, 4)
            .background(Capsule().fill(Color.primary.opacity(isHovering ? 0.07 : 0)))
            .contentShape(Capsule())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .focusable(false)
        .fixedSize(horizontal: !canShrink, vertical: true)
        .onHover { isHovering = $0 }
        .animation(.easeOut(duration: 0.12), value: isHovering)
        // The capsule hangs into the card's inset, so the chevron lines up with the switches
        .padding(.trailing, -Self.inset)
        // Keeps the row the same height as a switch row
        .padding(.vertical, -3)
    }
}
