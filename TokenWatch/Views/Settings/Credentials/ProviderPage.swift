//
//  ProviderPage.swift
//  TokenWatch
//
//  The Accounts tab has a list of providers, and each opens a page with what can be done about it: switch it off,
//  its accounts, how old the figures are, and which limits to show. No versions, sources or figures: the panel and
//  Insights have those, or nobody can do anything with them.
//

import AppKit
import Combine
import SwiftUI

enum ProviderPage: Hashable, Identifiable {
    case claude, codex, tool(Tool)

    static let all: [ProviderPage] = [.claude, .codex] + Tool.allCases.map(ProviderPage.tool)

    var id: String {
        switch self {
        case .claude: return "claude"
        case .codex: return "codex"
        case .tool(let tool): return tool.rawValue
        }
    }

    /// Brand names, not localized
    var name: String {
        switch self {
        case .claude: return ProviderType.claude.displayName
        case .codex: return ProviderType.codex.displayName
        case .tool(let tool): return tool.displayName
        }
    }

    /// nil for the tools, which have no accounts of ours
    var type: ProviderType? {
        switch self {
        case .claude: return .claude
        case .codex: return .codex
        case .tool: return nil
        }
    }
}

extension ProviderType {
    var page: ProviderPage { self == .claude ? .claude : .codex }
}

struct ProviderMark: View {
    let provider: ProviderPage
    let size: CGFloat

    var body: some View {
        switch provider {
        case .claude: mark(ImageHelper.createClaudeMark(size: size))
        case .codex: mark(ImageHelper.createCodexMark(size: size))
        case .tool(let tool): ToolMark(tool: tool, size: size)
        }
    }

    @ViewBuilder
    private func mark(_ image: NSImage?) -> some View {
        if let image {
            Image(nsImage: image)
                .resizable()
                .frame(width: size, height: size)
                .accessibilityHidden(true)
        }
    }
}

/// What the list and the page say about a provider, worked out in one place
@MainActor
private struct ProviderState {
    let isOn: Bool
    let isSignedIn: Bool
    /// The last one on stays on
    let canToggle: Bool
    let text: String
    let isProblem: Bool

    init(_ provider: ProviderPage) {
        let settings = UserSettings.shared
        switch provider {
        case .tool(let tool):
            let store = ToolsStore.shared
            isOn = store.tracked.contains(tool)
            isSignedIn = isOn || store.found.contains(tool) || store.hasLogins(tool)
            // One that is on can always be switched off, and only a login makes it worth switching on
            canToggle = isSignedIn
            let status = store.status(of: tool)
            isProblem = status.isProblem
            text = isOn ? status.text : (isSignedIn ? L.Provider.off : L.Provider.notSignedIn)
        case .claude, .codex:
            let type: ProviderType = provider == .claude ? .claude : .codex
            let accounts = type == .claude ? settings.accounts : settings.codexAccounts
            isSignedIn = !accounts.isEmpty
            isOn = isSignedIn && !settings.isSwitchedOff(type)
            canToggle = isSignedIn && (!isOn || settings.canSwitchOff(type))
            let expired = isOn && accounts.contains(where: settings.needsSignIn)
            isProblem = expired
            if !isSignedIn {
                text = L.Provider.notSignedIn
            } else if !isOn {
                text = L.Provider.off
            } else if expired {
                text = L.ClaudeAccount.signInAgain
            } else if accounts.count > 1 {
                text = L.Provider.accountCount(accounts.count)
            } else {
                text = accounts[0].displayName
            }
        }
    }
}

// MARK: - The list

/// What is on and what is not, apart. The ones that are on can be dragged into another order, which the panel, the
/// menu bar and the widgets follow.
struct ProviderList: View {
    let onOpen: (ProviderPage) -> Void
    @ObservedObject private var settings = UserSettings.shared
    @ObservedObject private var tools = ToolsStore.shared

    var body: some View {
        let states = Dictionary(uniqueKeysWithValues: ProviderPage.all.map { ($0, ProviderState($0)) })
        let active = settings.providerOrder.filter { states[$0]?.isOn == true }
        let inactive = settings.providerOrder.filter { states[$0]?.isOn != true }

        VStack(alignment: .leading, spacing: 20) {
            section(L.Provider.active, hasTitle: !inactive.isEmpty, providers: active, states: states) { settings.setProviderOrder(active: $0) }
            section(L.Provider.inactive, hasTitle: !active.isEmpty, providers: inactive, states: states, onReorder: nil)
        }
        .onAppear { tools.refreshFound() }
    }

    /// With everything in one section there is nothing to tell apart, and it needs no title
    @ViewBuilder
    private func section(
        _ title: String, hasTitle: Bool, providers: [ProviderPage], states: [ProviderPage: ProviderState],
        onReorder: (([ProviderPage]) -> Void)?
    ) -> some View {
        if !providers.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                if hasTitle { CredentialSectionHeader(title: title, icon: nil) { EmptyView() } }
                ProviderRows(providers: providers, states: states, onReorder: providers.count > 1 ? onReorder : nil, onOpen: onOpen)
            }
        }
    }
}

/// The rows of one section. Dragging works like in a list of macOS: nothing moves until the row is dropped, its
/// mark and name follow the pointer, and a blue line shows where it will go.
private struct ProviderRows: View {
    let providers: [ProviderPage]
    let states: [ProviderPage: ProviderState]
    /// nil when the order cannot be changed
    let onReorder: (([ProviderPage]) -> Void)?
    let onOpen: (ProviderPage) -> Void

    private struct Drag {
        let provider: ProviderPage
        /// Where the copy is, from the top of the card
        let y: CGFloat
        /// The gap it will drop into: 0 is above the first row
        let gap: Int
    }

    @State private var drag: Drag?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// A row and the line under it
    private static let step: CGFloat = ProviderRow.height + 1

    private var height: CGFloat { CGFloat(providers.count) * Self.step - 1 }

    var body: some View {
        ZStack(alignment: .top) {
            ForEach(1..<max(providers.count, 1), id: \.self) { index in
                SettingSectionDivider()
                    .padding(.horizontal, 12)
                    .offset(y: CGFloat(index) * Self.step - 1)
            }
            ForEach(providers) { provider in
                let y = CGFloat(providers.firstIndex(of: provider) ?? 0) * Self.step
                row(provider)
                    .opacity(drag?.provider == provider ? 0.4 : 1)
                    .offset(y: y)
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: y)
            }
            if let drag {
                if reordered(drag) != providers { dropLine(at: drag.gap) }
                HStack(spacing: 10) {
                    ProviderMark(provider: drag.provider, size: 20)
                    Text(drag.provider.name).font(.system(size: 13))
                }
                .padding(.leading, 6)
                .padding(.trailing, 12)
                .frame(height: 32)
                // Solid, or it could not be read on top of another row
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color(nsColor: .controlBackgroundColor)))
                .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(Color.settingLine))
                // The mark right above the ones in the rows
                .padding(.leading, ProviderRow.handleWidth - 6)
                .frame(maxWidth: .infinity, minHeight: ProviderRow.height, alignment: .leading)
                .offset(y: drag.y)
                .allowsHitTesting(false)
            }
        }
        .frame(height: height, alignment: .top)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color(nsColor: .labelColor).opacity(0.03))
        )
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .background { if onReorder != nil { WindowStaysPut() } }
    }

    /// The line of macOS's own lists: a small ring, then the line
    private func dropLine(at gap: Int) -> some View {
        HStack(spacing: 0) {
            Circle().strokeBorder(Color.accentColor, lineWidth: 2).frame(width: 7, height: 7)
            Rectangle().fill(Color.accentColor).frame(height: 2)
        }
        .padding(.horizontal, 8)
        // On the line between two rows, and just inside the card at both ends
        .offset(y: min(max(CGFloat(gap) * Self.step - 4, 0), height - 7))
        .allowsHitTesting(false)
    }

    @ViewBuilder
    private func row(_ provider: ProviderPage) -> some View {
        if let state = states[provider] {
            ProviderRow(provider: provider, state: state, hasHandle: onReorder != nil) { onOpen(provider) }
                .overlay(alignment: .leading) { if onReorder != nil { handle(provider) } }
        }
    }

    private func handle(_ provider: ProviderPage) -> some View {
        Image(systemName: "line.3.horizontal")
            .font(.system(size: 11, weight: .medium))
            .foregroundColor(.secondary.opacity(0.7))
            // Centred in the room the row leaves for it before the mark
            .frame(width: ProviderRow.handleWidth, height: ProviderRow.height)
            .overlay {
                GrabArea { offset, translation in
                    move(provider, offset: offset, translation: translation)
                } onDrop: {
                    if let drag {
                        let order = reordered(drag)
                        if order != providers { onReorder?(order) }
                    }
                    drag = nil
                }
            }
            .accessibilityHidden(true)
    }

    /// - Parameter offset: where in the row it was taken hold of, from the top
    private func move(_ provider: ProviderPage, offset: CGFloat, translation: CGFloat) {
        guard let start = providers.firstIndex(of: provider), drag != nil || abs(translation) >= 3 else { return }
        let y = CGFloat(start) * Self.step + translation
        let gap = Int(((y + offset) / Self.step).rounded())
        drag = Drag(provider: provider, y: min(max(y, 0), height - ProviderRow.height), gap: min(max(gap, 0), providers.count))
    }

    private func reordered(_ drag: Drag) -> [ProviderPage] {
        providers[..<drag.gap].filter { $0 != drag.provider } + [drag.provider] + providers[drag.gap...].filter { $0 != drag.provider }
    }
}

/// The settings window can be dragged by any empty spot, so it would move along with a row. Not while the pointer
/// is over this.
private struct WindowStaysPut: NSViewRepresentable {
    final class Blocker: NSView {
        private weak var held: NSWindow?

        override var mouseDownCanMoveWindow: Bool { false }

        override func updateTrackingAreas() {
            super.updateTrackingAreas()
            trackingAreas.forEach(removeTrackingArea)
            addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
        }

        override func mouseEntered(with event: NSEvent) {
            guard let window, window.isMovableByWindowBackground else { return }
            window.isMovableByWindowBackground = false
            held = window
        }

        override func mouseExited(with event: NSEvent) { release() }

        /// Opening a page takes the list away without the pointer leaving it
        override func viewWillMove(toWindow newWindow: NSWindow?) {
            if newWindow == nil { release() }
            super.viewWillMove(toWindow: newWindow)
        }

        private func release() {
            held?.isMovableByWindowBackground = true
            held = nil
        }
    }

    func makeNSView(context: Context) -> Blocker { Blocker() }
    func updateNSView(_ view: Blocker, context: Context) {}
}

/// What the handle feels like: an open hand over it, closed from the moment it is pressed until it is let go. A view of
/// its own because a SwiftUI gesture only hears of the press once the pointer moves. No `pointerStyle` here: SwiftUI
/// put the arrow back right after the press.
private struct GrabArea: NSViewRepresentable {
    /// Where it was taken hold of, from the top, and how far down it was moved since
    let onMove: (_ offset: CGFloat, _ translation: CGFloat) -> Void
    let onDrop: () -> Void

    final class Area: NSView {
        var area: GrabArea?
        private var start: NSPoint?

        override var mouseDownCanMoveWindow: Bool { false }
        /// The first click of an inactive window takes hold too
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

        override func updateTrackingAreas() {
            super.updateTrackingAreas()
            trackingAreas.forEach(removeTrackingArea)
            addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect], owner: self))
        }

        override func mouseEntered(with event: NSEvent) { if start == nil { NSCursor.openHand.set() } }
        override func mouseMoved(with event: NSEvent) { if start == nil { NSCursor.openHand.set() } }
        override func mouseExited(with event: NSEvent) { if start == nil { NSCursor.arrow.set() } }

        override func mouseDown(with event: NSEvent) {
            start = event.locationInWindow
            // Nothing else changes the pointer while it is held
            window?.disableCursorRects()
            NSCursor.closedHand.set()
        }

        override func mouseDragged(with event: NSEvent) {
            guard let start else { return }
            NSCursor.closedHand.set()
            area?.onMove(bounds.height - convert(start, from: nil).y, start.y - event.locationInWindow.y)
        }

        override func mouseUp(with event: NSEvent) {
            let isInside = bounds.contains(convert(event.locationInWindow, from: nil))
            letGo()
            (isInside ? NSCursor.openHand : .arrow).set()
        }

        override func viewWillMove(toWindow newWindow: NSWindow?) {
            if newWindow == nil { letGo() }
            super.viewWillMove(toWindow: newWindow)
        }

        private func letGo() {
            guard start != nil else { return }
            start = nil
            window?.enableCursorRects()
            area?.onDrop()
        }
    }

    func makeNSView(context: Context) -> Area { Area() }
    func updateNSView(_ view: Area, context: Context) { view.area = self }
}

/// Mark, name and one line of status
/// Mark, name and one line under it. The same in the list and at the top of the page it opens.
private struct ProviderLabel<Detail: View>: View {
    let provider: ProviderPage
    let state: ProviderState
    @ViewBuilder let detail: Detail

    var body: some View {
        HStack(spacing: 10) {
            ProviderMark(provider: provider, size: 20)
                .opacity(state.isOn ? 1 : 0.45)
            VStack(alignment: .leading, spacing: 2) {
                Text(provider.name)
                    .font(.system(size: 13))
                detail
                    .font(.system(size: 11))
                    .foregroundColor(state.isProblem ? .orange : .secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

extension ProviderLabel where Detail == Text {
    init(provider: ProviderPage, state: ProviderState) {
        self.init(provider: provider, state: state) { Text(state.text) }
    }
}

private struct ProviderRow: View {
    static let height: CGFloat = 50
    static let handleWidth: CGFloat = 36

    let provider: ProviderPage
    let state: ProviderState
    let hasHandle: Bool
    let onOpen: () -> Void

    var body: some View {
        Button(action: onOpen) {
            HStack(spacing: 10) {
                ProviderLabel(provider: provider, state: state)
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(.secondary.opacity(0.7))
                    .accessibilityHidden(true)
            }
            .padding(.leading, hasHandle ? Self.handleWidth : 12)
            .padding(.trailing, 12)
            .frame(height: Self.height)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusable(false)
    }
}

// MARK: - One provider

struct ProviderDetail: View {
    let provider: ProviderPage
    let onBack: () -> Void
    @ObservedObject private var settings = UserSettings.shared
    @ObservedObject private var tools = ToolsStore.shared
    @ObservedObject private var serviceStatus = ServiceStatusStore.shared

    var body: some View {
        let state = ProviderState(provider)
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 10) {
                header(state)
                problemCard(state)
            }

            switch provider {
            case .claude: ClaudeAIPane()
            case .codex: CodexPane()
            case .tool(let tool): ToolLoginCard(tool: tool)
            }

            if state.isOn { VisibleLimitsSection(provider: provider) }
            if provider == .claude { APIBillingCard() }
        }
        .onAppear { tools.refreshFound() }
    }

    /// Name and age of the figures, and across from them the switch that is about all of it
    private func header(_ state: ProviderState) -> some View {
        HStack(spacing: 8) {
            Button(action: onBack) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.secondary)
                    .frame(width: 24, height: 24)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .focusable(false)
            .keyboardShortcut(.cancelAction)
            .accessibilityLabel(L.Welcome.back)

            ProviderLabel(provider: provider, state: state) {
                if state.isOn {
                    UpdatedLine(provider: provider)
                        .foregroundColor(.secondary)
                } else {
                    Text(state.text)
                }
            }
            if state.isSignedIn {
                Toggle("", isOn: isOn)
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .labelsHidden()
                    .focusable(false)
                    .accessibilityLabel(L.Provider.show(provider.name))
                    .disabled(!state.canToggle)
                    .help(state.isOn && !state.canToggle ? L.Provider.lastOne : L.Provider.show(provider.name))
                    // Above the controls in the cards
                    .padding(.trailing, 12)
            }
        }
        .frame(height: 36)
    }

    @ViewBuilder
    private func problemCard(_ state: ProviderState) -> some View {
        if state.isOn, let type = provider.type, let problem = serviceStatus.problems[type] {
            AccountCard {
                problemRow(problem, page: type == .claude ? "https://status.claude.com" : "https://status.openai.com")
            }
        }
    }

    private var isOn: Binding<Bool> {
        Binding {
            ProviderState(provider).isOn
        } set: { isOn in
            switch provider {
            case .tool(let tool):
                tools.setTracked(tool, isOn)
                settings.keepSomethingOn()
            case .claude: settings.setSwitchedOff(.claude, !isOn)
            case .codex: settings.setSwitchedOff(.codex, !isOn)
            }
        }
    }

    /// Only there while the service itself has a problem. Opens the status page it comes from.
    private func problemRow(_ problem: ServiceStatus, page: String) -> some View {
        Button {
            if let url = URL(string: page) { NSWorkspace.shared.open(url) }
        } label: {
            HStack(spacing: 7) {
                Circle()
                    .fill(problem.level == .down ? Color.red : .orange)
                    .frame(width: 7, height: 7)
                Text(problem.level == .down ? L.ServiceStatus.down(problem.service) : L.ServiceStatus.slow(problem.service))
                    .font(.system(size: 13))
                Spacer(minLength: 8)
                Image(systemName: "arrow.up.right")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(.secondary)
                    .accessibilityHidden(true)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusable(false)
    }
}

/// "Updated 3 min. ago". Refreshing is up to the panel.
private struct UpdatedLine: View {
    let provider: ProviderPage
    @ObservedObject private var settings = UserSettings.shared
    @ObservedObject private var tools = ToolsStore.shared
    @State private var updatedAt: Date?

    var body: some View {
        TimelineView(.periodic(from: .now, by: 20)) { context in
            Text(L.Provider.updated(updatedAt.map { ago($0, now: context.date) } ?? "-"))
        }
        .onAppear(perform: load)
        // The figures of every account are kept there, so a finished fetch is seen without knowing who made it
        .onReceive(NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification).receive(on: DispatchQueue.main)) { _ in load() }
    }

    private func load() {
        let date: Date?
        // With several accounts the oldest, or one that stopped updating would hide behind the others
        switch provider {
        case .tool(let tool): date = tools.sources(of: tool).compactMap { tools.states[$0]?.updatedAt }.min()
        case .claude: date = settings.accounts.compactMap { AccountUsageCache.load($0.id)?.fetchedAt }.min()
        case .codex: date = settings.codexAccounts.compactMap { AccountUsageCache.load($0.id)?.fetchedAt }.min()
        }
        if date != updatedAt { updatedAt = date }
    }

    private func ago(_ date: Date, now: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = settings.appLocale
        formatter.unitsStyle = .short
        formatter.dateTimeStyle = .named
        // Under a minute it would count the seconds
        let seconds = now.timeIntervalSince(date)
        return formatter.localizedString(fromTimeInterval: seconds < 60 ? 0 : -seconds)
    }
}
