//
//  ServiceStatusLine.swift
//  TokenWatch
//

import SwiftUI

/// "Claude Code is slow, since 9:12", under a service's title in the panel
struct ServiceStatusLine: View {
    static let height: CGFloat = 31

    let problem: ServiceStatus

    var body: some View {
        HStack(spacing: 7) {
            Circle()
                .fill(problem.level == .down ? Color.red : .orange)
                .frame(width: 7, height: 7)
            Text(problem.level == .down ? L.ServiceStatus.down(problem.service) : L.ServiceStatus.slow(problem.service))
                .layoutPriority(1)
            HStack(spacing: 4) {
                if let since = problem.since {
                    Text(L.ServiceStatus.since(Calendar.current.isDateInToday(since)
                        ? TimeFormatHelper.formatTimeOnly(since) : TimeFormatHelper.formatDateTime(since, dateTemplate: "Md")))
                }
                Image(systemName: "chevron.right").font(.system(size: 9, weight: .medium))
            }
            .foregroundColor(.secondary)
            // No spacer, its own spacing on both sides was enough to cut the time off
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .font(.system(size: 12))
        .lineLimit(1)
        .padding(.horizontal, 10)
        .frame(height: Self.height)
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.primary.opacity(0.05)))
        .contentShape(Rectangle())
    }
}
