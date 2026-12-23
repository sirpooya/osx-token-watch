//
//  ShareCard.swift
//  TokenWatch
//

import SwiftUI
import UniformTypeIdentifiers

/// A picture of the usage to post somewhere. Names of projects, sessions and accounts are never in it.
struct ShareCard: View {
    struct Figures {
        var period: String
        var tokens: Int
        var cost: Double
        /// Largest first, with their share of the tokens
        var models: [(name: String, share: Double)]
        var sessions: Int
        var prompts: Int
        var streak: Int
        var weeks: [[Int]]

        init(report: InsightsReport, period: String, activity: [ActivityLog.Week]) {
            self.period = period
            tokens = report.total.tokens
            cost = report.total.cost
            let total = Double(max(1, report.total.tokens))
            models = report.models.sorted { $0.amount.tokens > $1.amount.tokens }.prefix(4)
                .map { ($0.name, Double($0.amount.tokens) / total) }
            sessions = report.sessions.count
            prompts = report.work.prompts
            streak = ActivityLog.active(in: activity).streak
            weeks = activity.map { $0.days.map(\.level) }
        }
    }

    /// Twice this in pixels, the size links are shown in on most sites
    static let size = CGSize(width: 600, height: 315)

    let figures: Figures
    let showsModels: Bool
    let showsCost: Bool
    let isDark: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 9) {
                if let icon = ImageHelper.createAppIcon(size: 56) {
                    Image(nsImage: icon).resizable().interpolation(.high).frame(width: 28, height: 28)
                }
                Text(verbatim: "TokenWatch").font(.system(size: 15, weight: .semibold))
                Spacer()
                Text(figures.period).font(.system(size: 13)).foregroundStyle(.secondary)
            }

            HStack(alignment: .bottom, spacing: 24) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(InsightsFormat.tokens(figures.tokens))
                        .font(.system(size: 58, weight: .semibold))
                        .kerning(-1.5)
                    Text(showsCost ? "\(L.Share.tokens) · \(L.Share.cost(InsightsFormat.cost(figures.cost)))" : L.Share.tokens)
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                }
                .lineLimit(1)
                Spacer(minLength: 0)
                if showsModels {
                    VStack(spacing: 5) {
                        ForEach(figures.models, id: \.name) { model in
                            HStack {
                                Text(model.name)
                                Spacer(minLength: 12)
                                Text(InsightsFormat.percent(model.share)).foregroundStyle(.secondary).monospacedDigit()
                            }
                        }
                    }
                    .font(.system(size: 12.5))
                    .lineLimit(1)
                    .frame(width: 186)
                }
            }
            .padding(.top, 12)

            ActivitySquares(weeks: figures.weeks, gap: 3).padding(.top, 18)

            HStack(spacing: 18) {
                Text(L.Insights.sessionCount(figures.sessions))
                Text(L.Share.prompts(figures.prompts))
                if figures.streak > 1 { Text(L.Share.streak(figures.streak)) }
            }
            .font(.system(size: 12.5))
            .foregroundStyle(.secondary)
            .padding(.top, 14)
        }
        .padding(.horizontal, 32)
        .padding(.vertical, 26)
        .frame(width: Self.size.width, height: Self.size.height)
        .background(isDark ? Color(red: 0.098, green: 0.098, blue: 0.106) : .white)
        .environment(\.colorScheme, isDark ? .dark : .light)
    }

    func png() -> Data? {
        let renderer = ImageRenderer(content: self)
        renderer.scale = 2
        guard let image = renderer.cgImage else { return nil }
        return NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
    }
}

/// The card with what may be on it, and the two ways to take it along
struct ShareSheet: View {
    let figures: ShareCard.Figures
    @Environment(\.dismiss) private var dismiss
    @AppStorage("share.models") private var showsModels = true
    // Off until asked for: it is the one figure people may not want to post by accident
    @State private var showsCost = false
    @AppStorage("share.dark") private var isDark = false
    @State private var isCopied = false

    private static let scale: CGFloat = 0.74

    private var card: ShareCard { ShareCard(figures: figures, showsModels: showsModels, showsCost: showsCost, isDark: isDark) }

    var body: some View {
        VStack(spacing: 16) {
            card
                .scaleEffect(Self.scale)
                .frame(width: ShareCard.size.width * Self.scale, height: ShareCard.size.height * Self.scale)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.settingLine))

            HStack(spacing: 20) {
                toggle(L.Share.models, $showsModels)
                toggle(L.Share.costOption, $showsCost)
                toggle(L.Share.dark, $isDark)
            }

            HStack {
                Button(L.Share.close) { dismiss() }.keyboardShortcut(.cancelAction)
                Spacer()
                Button(L.Share.save, action: save)
                Button(isCopied ? L.Share.copied : L.Share.copy, action: copy)
                    .buttonStyle(MainButtonStyle())
                    .keyboardShortcut(.defaultAction)
            }
            .capsuleButtons()
        }
        .padding(16)
        .frame(width: ShareCard.size.width * Self.scale + 32)
    }

    private func toggle(_ title: String, _ isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) { Text(title).font(.system(size: 13)) }
            .toggleStyle(.switch)
            .controlSize(.mini)
            .focusable(false)
    }

    private func copy() {
        guard let png = card.png() else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setData(png, forType: .png)
        isCopied = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { isCopied = false }
    }

    private func save() {
        guard let png = card.png() else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png]
        panel.nameFieldStringValue = "TokenWatch.png"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try png.write(to: url)
            dismiss()
        } catch {
            NSAlert(error: error).runModal()
        }
    }
}
