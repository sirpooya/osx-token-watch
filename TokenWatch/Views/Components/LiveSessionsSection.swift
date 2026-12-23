//
//  LiveSessionsSection.swift
//  TokenWatch
//

import SwiftUI

/// The panel's Sessions tab: every open Claude Code and Codex session, and whether it works, waits for you or
/// is done. A click brings its window to the front.
struct LiveSessionsSection: View {
    @ObservedObject var store: LiveSessionsStore

    var body: some View {
        VStack(spacing: 0) {
            ForEach(store.rows) { row in
                LiveSessionRow(row: row) { store.open(row) }
            }
        }
        .padding(.horizontal, 8)
    }
}

private struct LiveSessionRow: View {
    let row: LiveSessionsStore.Row
    let open: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: open) {
            HStack(spacing: 9) {
                if let mark = row.session.provider == .claude ? ImageHelper.createClaudeMark(size: 15) : ImageHelper.createCodexMark(size: 15) {
                    Image(nsImage: mark).resizable().frame(width: 15, height: 15)
                }

                VStack(alignment: .leading, spacing: 0) {
                    Text(row.session.title)
                        .font(.system(size: 12, weight: .medium))
                    // The time moves on by itself while the panel stays open
                    TimelineView(.periodic(from: .now, by: 30)) { _ in
                        Text(details).font(.system(size: 11)).foregroundColor(.secondary)
                    }
                }
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)

                HStack(spacing: 5) {
                    Circle().fill(color).frame(width: 6, height: 6)
                    Text(state).font(.system(size: 12)).foregroundColor(.secondary)
                }
                .fixedSize()
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.primary.opacity(isHovered && row.app != nil ? 0.05 : 0)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusable(false)
        .disabled(row.app == nil)
        .onHover { isHovered = $0 }
        .help(row.session.title)
    }

    /// "shop-api · Terminal · 4m"
    private var details: String {
        let project = row.session.project == row.session.title ? nil : row.session.project
        return [project, row.app?.name, time].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
    }

    /// How long it has been in this state, one unit is enough
    private var time: String {
        let minutes = max(0, Int(Date().timeIntervalSince(row.session.since) / 60))
        if minutes < 60 { return L.LiveSessions.minutes(minutes) }
        return minutes < 1440 ? L.LiveSessions.hours(minutes / 60) : L.LiveSessions.days(minutes / 1440)
    }

    private var state: String {
        switch row.session.state {
        case .waiting: return L.LiveSessions.waiting
        case .working: return L.LiveSessions.working
        case .idle: return L.LiveSessions.idle
        }
    }

    private var color: Color {
        switch row.session.state {
        case .waiting: return .orange
        case .working: return .green
        case .idle: return .primary.opacity(0.2)
        }
    }
}
