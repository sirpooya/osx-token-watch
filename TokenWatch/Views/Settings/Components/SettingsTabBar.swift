//
//  SettingsTabBar.swift
//  TokenWatch
//

import SwiftUI

/// The row of tabs at the top of the settings window, with one pill that slides to the selected tab. No hover look.
struct SettingsTabBar: View {
    @Binding var selection: Int

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let spacing: CGFloat = 2
    private static var step: CGFloat { ToolbarButton.width + spacing }

    private var tabs: [(icon: String, title: String)] {
        [
            ("gearshape.fill", L.SettingsTab.general),
            ("person.crop.circle.fill", L.SettingsTab.auth),
            ("chart.pie.fill", L.SettingsTab.insights),
            ("info.circle.fill", L.SettingsTab.about)
        ]
    }

    var body: some View {
        HStack(spacing: Self.spacing) {
            ForEach(Array(tabs.enumerated()), id: \.offset) { index, tab in
                ToolbarButton(icon: tab.icon, title: tab.title, isSelected: selection == index) {
                    selection = index
                }
            }
        }
        // One pill behind all the tabs: one drawn inside each tab would fade instead of sliding
        .background(alignment: .leading) {
            ToolbarButton.pill
                .fill(Color.primary.opacity(0.05))
                .frame(width: ToolbarButton.width)
                .offset(x: CGFloat(selection) * Self.step)
                .animation(reduceMotion ? nil : .spring(response: 0.34, dampingFraction: 0.82), value: selection)
        }
    }
}
