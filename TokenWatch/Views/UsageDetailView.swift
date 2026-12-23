//
//  UsageDetailView.swift
//  TokenWatch
//

import SwiftUI

/// The popover's fixed layout metrics. The height has to be computed by hand, because body carries an explicit frame
/// (and NSHostingController's preferredContentSize follows only that frame).
private enum PopoverMetrics {
    /// Horizontal padding of the limit list
    static let horizontalPadding: CGFloat = 16
    /// Padding above the title bar + the title row + the bottom padding.
    /// The bottom is deliberately tighter than the header-to-bars gap: the bars need air under the
    /// title, and any slack left over lands at the bottom, where it reads as dead space.
    static let chromeHeight: CGFloat = 18 + 20 + bottomPadding
    /// The bottom part of `chromeHeight`
    static let bottomPadding: CGFloat = 10
    /// Two provider mode stacks Codex under Claude: the gap above the hairline plus the hairline.
    /// The Codex header brings its own 18 of top padding below it.
    static let providerDividerTopGap: CGFloat = 16
    static let providerDividerBlock: CGFloat = providerDividerTopGap + 1
    /// Empty states (signed out / error / loading) use a fixed height: an icon, copy and a button are taller than the bar list
    static let stateHeight: CGFloat = 170
    /// Signed out can carry the "use another account" link under its button, so it needs a row more
    static let signedOutHeight: CGFloat = 196
    /// Extra breathing room above the "couldn't refresh" note, on top of the row spacing it
    /// already inherits from the bars stack. It is a different kind of line from a limit row, so
    /// it should not sit at the same rhythm as one.
    static let staleNoticeTopGap: CGFloat = 8
    /// Around and between the cards of the detailed list
    static let cardGap: CGFloat = 8
    /// The line under a header while the service has a problem, with the gap above it
    static let statusLineHeight = ServiceStatusLine.height
    static let statusLineTopGap: CGFloat = 12
    /// The "couldn't refresh" note under the bars: 10pt text, the row spacing above it, plus that gap
    static var staleNoticeHeight: CGFloat { 13 + LimitRowMetrics.spacing + staleNoticeTopGap }

    /// Height taken by n limit rows
    static func rowsHeight(_ rowCount: Int) -> CGFloat {
        guard rowCount > 0 else { return 0 }
        return CGFloat(rowCount) * LimitRowMetrics.rowHeight + CGFloat(rowCount - 1) * LimitRowMetrics.spacing
    }
}

/// Everything the popover says instead of bars (signed out, login expired, an error): a small neutral
/// glyph, one line of text and the way out. Neutral on purpose, only the button carries colour.
private struct PopoverMessage<Actions: View>: View {
    let icon: String
    let text: String
    @ViewBuilder let actions: () -> Actions

    var body: some View {
        VStack(spacing: 10) {
            VStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 16))
                    .frame(height: 20)
                Text(text)
                    .font(.system(size: 12))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundColor(.secondary)

            actions()
        }
        .buttonStyle(.bordered)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, PopoverMetrics.horizontalPadding)
        .padding(.vertical, 6)
    }
}

/// Usage detail view
/// Shows Claude's current usage: percentage bars, countdowns and reset times
struct UsageDetailView: View {
    @Binding var usageData: UsageData?
    @Binding var codexUsageData: CodexUsageData?
    @Binding var errorMessage: String?
    @Binding var codexErrorMessage: String?
    /// All three Codex refresh levels failed, the user has to sign in again manually
    @Binding var codexNeedsRelogin: Bool
    @ObservedObject var refreshState: RefreshState
    /// The other accounts on show, each a section of its own
    @ObservedObject var extraAccounts: ExtraAccountsUsage
    /// Menu action callback
    var onMenuAction: ((MenuAction) -> Void)? = nil
    @StateObject private var localization = LocalizationManager.shared
    /// Observed so the header picks up the subscription tier the moment a poll resolves it,
    /// rather than waiting for the next thing that happens to rebuild the popover
    @ObservedObject private var settings = UserSettings.shared
    @ObservedObject private var serviceStatus = ServiceStatusStore.shared
    @ObservedObject private var liveSessions = LiveSessionsStore.shared
    @ObservedObject private var panelUsage = PanelUsageStore.shared
    @ObservedObject private var tools = ToolsStore.shared
    /// Whether an update is available (drives the text and the badge)
    @Binding var hasAvailableUpdate: Bool
    /// Whether the update badge should show (only while the user has not acknowledged it)
    @Binding var shouldShowUpdateBadge: Bool

    /// Menu action types
    enum MenuAction {
        case generalSettings
        case authSettings
        case checkForUpdates
        case about
        case claudeStatus
        case codexStatus
        case coffee
        case quit
        case refresh
        case refreshClaude
        case refreshCodex
        case codexRelogin
    }
    
    // Animation state (now passed in from outside, so it is not reset every time the view is rebuilt)
    @State var rotationAngle: Double = 0
    @State var animationTimer: Timer?
    // Show the update notification
    @State private var showUpdateNotification = false
    // Display mode toggle (false: reset time, true: time left)
    // Time left is the default: a countdown ("3d 12h left") is more direct than an absolute timestamp ("Aug 24 2 AM"),
    // because the user does not have to work out the difference. Tapping the bars flips to reset times as a peek only:
    // it is not persisted, so a stray click cannot leave every later popover showing dates.
    @State private var showRemainingMode = true
    /// Every opening starts on the limits
    @State private var tab = PanelTab.limits

    private enum PanelTab { case limits, usage, sessions }
    
    // MARK: - Body

    private var hasUsageTab: Bool { settings.showUsageTab && panelUsage.hasLogs }
    /// Only there while a session is open
    private var hasSessionsTab: Bool { settings.showLiveSessions && !liveSessions.rows.isEmpty }
    /// Without the other two the panel is just the limits
    private var hasTabs: Bool { hasUsageTab || hasSessionsTab }
    /// The last session can end while its tab is open
    private var shownTab: PanelTab {
        (tab == .sessions && !hasSessionsTab) || (tab == .usage && !hasUsageTab) ? .limits : tab
    }

    private var isMultiProviderActive: Bool {
        UserSettings.shared.isMultiProviderActive
            && (codexUsageData != nil || codexErrorMessage != nil || UserSettings.shared.hasValidCodexCredentials)
            && !codexHasNoRows
    }

    /// Codex data has arrived but none of the selected Codex limits exist in it, e.g. only the
    /// 5-Hour box ticked on a plan with no 5 hour window, or no Codex box ticked at all. The
    /// section would be a bare header, so the popover drops to Claude only instead.
    private var codexHasNoRows: Bool {
        codexUsageData != nil && usageData != nil && activeCodexDisplayTypes.isEmpty
    }

    /// More than one account of a provider on show, so every account gets a section with its name
    private var isMultiAccountActive: Bool { !extraAccounts.items.isEmpty }

    /// The detailed list puts every section in a card of its own
    private var hasCards: Bool { settings.limitListStyle == .detailed && (isToolsOnly || !accountSections.isEmpty) }
    /// Claude alone, Codex alone and Claude above Codex have layouts of their own. Everything else is a list of sections.
    private var usesSections: Bool { isMultiAccountActive || hasCards || !shownTools.isEmpty || (settings.isCodexFirst && isMultiProviderActive) }

    /// Signed in to Claude, and not switched off
    private var showsClaude: Bool {
        settings.hasValidCredentials
    }

    private var isCodexOnlyActive: Bool {
        !isMultiProviderActive
            && ((!showsClaude && UserSettings.shared.hasValidCodexCredentials)
                || (usageData == nil && (codexUsageData != nil || codexErrorMessage != nil)))
    }

    private var isClaudeRefreshing: Bool {
        refreshState.isRefreshingProvider(.claude)
    }

    /// The Claude limits to show for one account
    private func claudeDisplayTypes(for data: UsageData) -> [LimitType] {
        UserSettings.shared.getActiveDisplayTypes(usageData: data)
            .filter { $0.provider == .claude }
    }

    /// Get the Codex display types currently active
    private var activeCodexDisplayTypes: [LimitType] {
        guard let codex = codexUsageData else { return [] }
        return UserSettings.shared.getActiveDisplayTypes(usageData: nil, codexUsageData: codex)
            .filter { $0.provider == .codex }
    }

    /// The number of limit rows the Claude column really renders (including model rows past the first two slots)
    private func claudeRowCount(for data: UsageData?) -> Int {
        guard let data else { return 2 }
        let types = UserSettings.shared.getActiveDisplayTypes(usageData: data)
            .filter { $0.provider == .claude }
        var count = types.count
        // Smart mode also turns the third and later models into rows, and the height has to count them or the last one is clipped
        if UserSettings.shared.displayMode(of: .claude) == .smart {
            count += max(0, data.weeklyModels.count - 2)
        }
        return max(count, 1)
    }

    /// The number of limit rows the Codex column really renders
    private func codexRowCount(for codex: CodexUsageData?) -> Int {
        guard let codex else { return 2 }
        let types = UserSettings.shared.getActiveDisplayTypes(usageData: nil, codexUsageData: codex)
            .filter { $0.provider == .codex }
        return max(types.count, 1)
    }

    /// Extra height for the stale note, which only appears when cached data is on screen
    private var staleNoticeAllowance: CGFloat {
        (errorMessage != nil && usageData != nil) ? PopoverMetrics.staleNoticeHeight : 0
    }

    private func statusAllowance(_ provider: ProviderType) -> CGFloat {
        serviceStatus.problems[provider] == nil ? 0 : PopoverMetrics.statusLineHeight + PopoverMetrics.statusLineTopGap
    }

    /// Height of the Claude column. Mirrors `claudeMainContent`: as long as there is data, even
    /// stale data, the bars are what gets rendered, so the row height is what has to be reserved.
    /// Only a completely empty state falls back to `stateHeight`.
    private var claudeColumnHeight: CGFloat {
        guard usageData != nil else {
            return (settings.hasValidCredentials ? PopoverMetrics.stateHeight : PopoverMetrics.signedOutHeight)
                + statusAllowance(.claude)
        }
        return PopoverMetrics.chromeHeight
            + contentSpacing
            + PopoverMetrics.rowsHeight(claudeRowCount(for: usageData))
            + staleNoticeAllowance
            + statusAllowance(.claude)
    }

    /// Height in single provider (Claude) mode
    private var dynamicHeight: CGFloat {
        claudeColumnHeight
    }

    /// Height in Codex only mode
    private var codexOnlyHeight: CGFloat {
        if codexUsageData == nil {
            return PopoverMetrics.stateHeight + statusAllowance(.codex)
        }
        return PopoverMetrics.chromeHeight
            + contentSpacing
            + PopoverMetrics.rowsHeight(codexRowCount(for: codexUsageData))
            + statusAllowance(.codex)
    }

    /// Height in dual provider mode: Claude stacked over Codex. Each section is its single provider
    /// height minus the shared bottom padding, joined by the divider block, with the bottom padding
    /// counted once.
    private var multiProviderHeight: CGFloat {
        (claudeColumnHeight - PopoverMetrics.bottomPadding)
            + PopoverMetrics.providerDividerBlock
            + codexOnlyHeight
    }

    /// Gap between the title row and the bars group. Fixed now: it used to tighten to 10 for two
    /// or more limits, which mattered when a 114pt ring sat under the title and does not any more.
    private var contentSpacing: CGFloat { 16 }

    private var contentWidth: CGFloat { 320 }

    private var contentHeight: CGFloat {
        if isMultiProviderActive {
            return multiProviderHeight
        }
        if isCodexOnlyActive {
            return codexOnlyHeight
        }
        return dynamicHeight
    }

    /// The signed out state. It is not an error, so there is no warning icon and only one action: sign in.
    private var signedOutState: some View {
        PopoverMessage(icon: "person.crop.circle", text: L.Usage.signInPrompt) {
            // Storing the account posts accountChanged, which fetches on its own
            SignInOptions(controlSize: .regular)
                .frame(maxWidth: 200)
        }
    }

    /// A genuine error state. A button does what its label says, and "run diagnostics" is no longer a disguised settings entry.
    /// The copy is allowed to wrap; a fixed single line used to truncate the message to "...information in...".
    private func errorState(_ error: String) -> some View {
        PopoverMessage(icon: "exclamationmark.triangle", text: error) {
            HStack(spacing: 10) {
                Button(L.Usage.refresh) { onMenuAction?(.refresh) }
                Button(L.Usage.goToSettings) { onMenuAction?(.authSettings) }
            }
        }
    }

    @ViewBuilder
    private var claudeMainContent: some View {
        if let data = usageData {
            // Data always wins. A failed refresh (a 429 above all) must never replace numbers we
            // already have with an error screen: it annotates them with a "couldn't refresh" note
            // and leaves the bars in place. The error branch below is only for having nothing at all.
            claudeLimitRows(data: data, isStale: errorMessage != nil, updatedAt: refreshState.lastUpdatedAt)
        } else if !settings.hasValidCredentials {
            // Not being signed in is an empty state, not an error, and it does not wait for one either:
            // logging out clears the data without a fetch, which used to leave the spinner up for good.
            signedOutState
        } else if let error = errorMessage, !refreshState.claudeErrorIsTransient {
            errorState(error)
        } else {
            // Loading
            VStack(spacing: 12) {
                ProgressView()
                    .scaleEffect(1.2)
                Text(L.Usage.loading)
                    .font(.subheadline)
                    .foregroundColor(.secondary)
            }
            .frame(height: 100)
        }
    }

    /// One full width bar per limit. A click toggles between reset time and time left.
    @ViewBuilder
    private func claudeLimitRows(data: UsageData, isStale: Bool, updatedAt: Date?) -> some View {
        LimitRowStack {
            ForEach(claudeDisplayTypes(for: data), id: \.self) { type in
                UnifiedLimitRow(
                    type: type,
                    data: data,
                    showRemainingMode: showRemainingMode,
                    isRefreshing: isClaudeRefreshing
                )
            }
            // The first two models take the opus and sonnet slots above; the third and later ones
            // (when Fable, Opus and Sonnet all appear) are filled in here in Claude API order,
            // with the colors alternating between the two slots and the labels taken from the API's model names.
            // Only smart mode expands them all; custom mode respects the fixed slots the user checked.
            if UserSettings.shared.displayMode(of: .claude) == .smart {
                let overflow = Array(data.weeklyModels.enumerated()).dropFirst(2)
                ForEach(overflow, id: \.offset) { entry in
                    UnifiedLimitRow(
                        type: entry.offset % 2 == 0 ? .opusWeekly : .sonnetWeekly,
                        data: data,
                        showRemainingMode: showRemainingMode,
                        isRefreshing: isClaudeRefreshing,
                        weeklyModelOverride: entry.element
                    )
                }
            }

            if isStale { staleNotice(updatedAt: updatedAt) }
        }
        .padding(.horizontal, PopoverMetrics.horizontalPadding)
        .contentShape(Rectangle())
        .onTapGesture {
            toggleRemainingMode()
        }
    }

    /// Shown under the bars when the last refresh failed but cached numbers are still on screen.
    /// This is the whole answer to "too many requests": say the data is stale, keep showing it.
    private func staleNotice(updatedAt: Date?) -> some View {
        HStack(spacing: 4) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 9))
            Text(updatedAt.map { L.Usage.staleNotice(TimeFormatHelper.formatTimeOnly($0)) } ?? L.Usage.staleNoticeUnknown)
                .font(.system(size: 10))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .foregroundColor(.secondary)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, PopoverMetrics.staleNoticeTopGap)
    }

    // MARK: - Several Accounts

    /// One account's section. `extra` is nil for the current account, whose figures come through the
    /// bindings above.
    private struct AccountSection: Identifiable {
        let account: Account
        let extra: AccountUsage?
        var id: UUID { account.id }
    }

    /// One whose data holds none of the chosen limits would be a bare header, so it is left out, as in the
    /// two provider layout.
    private var accountSections: [AccountSection] {
        func section(_ account: Account, isCurrent: Bool) -> AccountSection? {
            if isCurrent { return AccountSection(account: account, extra: nil) }
            return extraAccounts.items.first { $0.id == account.id }.map { AccountSection(account: account, extra: $0) }
        }
        let claude = settings.shownClaudeAccounts.compactMap { section($0, isCurrent: $0.id == settings.currentAccount?.id) }
        let codex = settings.shownCodexAccounts.compactMap { section($0, isCurrent: $0.id == settings.currentCodexAccount?.id) }
        let filled = (claude + codex).filter { section in
            let isCurrent = section.extra == nil
            if let data = isCurrent && section.account.provider == .claude ? usageData : section.extra?.claude {
                return !claudeDisplayTypes(for: data).isEmpty
            }
            if let data = isCurrent && section.account.provider == .codex ? codexUsageData : section.extra?.codex {
                return !settings.getActiveDisplayTypes(usageData: nil, codexUsageData: data).filter { $0.provider == .codex }.isEmpty
            }
            return true
        }
        return filled.isEmpty ? claude + codex : filled
    }

    /// An account of Claude or Codex, or one of the tools
    private enum PanelSection: Identifiable {
        case account(AccountSection)
        case tool(ToolSource)

        var id: String {
            switch self {
            case .account(let section): return section.id.uuidString
            case .tool(let source): return source.id
            }
        }
    }

    /// Everything on show, in the order of the Accounts list
    private var panelSections: [PanelSection] {
        let accounts = isToolsOnly ? [] : accountSections
        let tools = shownTools
        return settings.providerOrder.flatMap { provider -> [PanelSection] in
            if case .tool(let tool) = provider { return tools.filter { $0.tool == tool }.map(PanelSection.tool) }
            return accounts.filter { $0.account.provider == provider.type }.map(PanelSection.account)
        }
    }

    /// Sizes itself: with a section per account there is no single height to work out by hand
    private var sectionsBody: some View {
        let sections = panelSections
        // The service's own problems are not one account's, so they are told once
        let accounts = accountSections
        let firstOfService = Set([ProviderType.claude, .codex].compactMap { type in accounts.first { $0.account.provider == type }?.id })
        return VStack(spacing: 0) {
            ForEach(Array(sections.enumerated()), id: \.element.id) { index, section in
                sectionBlock(hasDivider: index > 0) {
                    switch section {
                    case .account(let section):
                        headerView(provider: section.account.provider, showsControls: index == 0,
                                   account: isMultiAccountActive ? section.account : nil,
                                   showsStatus: firstOfService.contains(section.id))
                        accountContent(section)
                    case .tool(let source):
                        toolTitleRow(source, showsControls: index == 0 && !hasTabs)
                        toolContent(source)
                    }
                }
            }
            updateNotificationView.padding(.top, 20)
        }
        .padding(.bottom, hasCards ? PopoverMetrics.cardGap : PopoverMetrics.bottomPadding + 6)
    }

    /// A header and its limits: under a hairline, or in a card in the detailed list
    @ViewBuilder
    private func sectionBlock<Content: View>(hasDivider: Bool, @ViewBuilder content: () -> Content) -> some View {
        if hasCards {
            VStack(spacing: 12, content: content)
                // The header brings 18 above it and both bring 16 at the sides, a card needs 12
                .padding(EdgeInsets(top: -6, leading: -4, bottom: 12, trailing: -4))
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.primary.opacity(0.05)))
                .padding(.horizontal, PopoverMetrics.cardGap)
                .padding(.top, PopoverMetrics.cardGap)
        } else {
            if hasDivider { sectionDivider }
            VStack(spacing: contentSpacing, content: content)
        }
    }

    @ViewBuilder
    private func accountContent(_ section: AccountSection) -> some View {
        if let extra = section.extra {
            if let data = extra.claude {
                claudeLimitRows(data: data, isStale: extra.error != nil, updatedAt: extra.updatedAt)
            } else if let codex = extra.codex {
                codexRows(codex)
            } else if let error = extra.error {
                PopoverMessage(icon: extra.needsSignIn ? "lock" : "exclamationmark.triangle", text: error) {
                    if extra.needsSignIn {
                        Button(L.Usage.goToSettings) { onMenuAction?(.authSettings) }
                    } else {
                        Button(L.Usage.refresh) { onMenuAction?(.refresh) }
                    }
                }
            } else {
                ProgressView()
                    .controlSize(.small)
                    .frame(height: PopoverMetrics.rowsHeight(2))
            }
        } else if section.account.provider == .claude {
            claudeMainContent
        } else {
            codexOnlyMainContent(codex: codexUsageData)
        }
    }

    private var sectionDivider: some View {
        Rectangle()
            .fill(Color.primary.opacity(0.08))
            .frame(height: 1)
            .padding(.horizontal, PopoverMetrics.horizontalPadding)
            .padding(.top, PopoverMetrics.providerDividerTopGap)
    }

    private func codexRows(_ codex: CodexUsageData) -> some View {
        CodexColumnView(
            codexUsageData: codex,
            showRemainingMode: $showRemainingMode,
            refreshState: refreshState,
            onToggleRemainingMode: toggleRemainingMode
        )
    }

    // MARK: - Cursor, Gemini, Copilot

    /// One whose data holds none of the ticked limits would be a bare header, so it is left out
    private var shownTools: [ToolSource] {
        let hasAccounts = settings.hasValidCredentials || settings.hasValidCodexCredentials
        return tools.tracked.flatMap(tools.sources).filter { source in
            // Without an account the panel would have nothing left but a sign in prompt
            guard hasAccounts, let all = tools.states[source]?.usage?.limits, !all.isEmpty else { return true }
            return !tools.limits(of: source).isEmpty
        }
    }

    /// Neither Claude nor Codex is signed in, and that is fine: no sign in prompt above the tools
    private var isToolsOnly: Bool {
        !shownTools.isEmpty && !settings.hasValidCredentials && !settings.hasValidCodexCredentials
            && usageData == nil && codexUsageData == nil
    }

    private func toolTitleRow(_ source: ToolSource, showsControls: Bool) -> some View {
        HStack(spacing: 8) {
            ToolMark(tool: source.tool, size: 18)
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 8) {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(source.tool.displayName).font(.headline)
                        if let plan = tools.states[source]?.usage?.plan {
                            Text(plan)
                                .font(.headline)
                                .fontWeight(.regular)
                                .foregroundColor(.secondary)
                                .lineLimit(1)
                        }
                    }
                    Spacer()
                    if showsControls {
                        refreshButton
                        settingsButton
                    }
                }
                .frame(height: 20)
                // Which one this is, only needed when there are several
                if tools.sources(of: source.tool).count > 1, let name = tools.name(of: source) {
                    Text(name)
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
        }
        .padding(.horizontal)
        .padding(.top, 18)
    }

    @ViewBuilder
    private func toolContent(_ source: ToolSource) -> some View {
        let state = tools.states[source]
        if let usage = state?.usage {
            LimitRowStack {
                ForEach(tools.limits(of: source)) { limit in
                    ToolLimitRow(limit: limit, showRemainingMode: showRemainingMode, isRefreshing: state?.isFetching == true)
                }
                if usage.limits.isEmpty { toolNote(L.Tools.noLimits) }
                // Only what the user can do something about gets its own words, the rest is just old figures
                switch state?.error {
                case .none: EmptyView()
                case .loginExpired?, .notSignedIn?: toolNote(state?.error?.message(for: source) ?? "")
                case .some: staleNotice(updatedAt: state?.updatedAt)
                }
            }
            .padding(.horizontal, PopoverMetrics.horizontalPadding)
            .contentShape(Rectangle())
            .onTapGesture { toggleRemainingMode() }
        } else if let error = state?.error {
            toolNote(error.message(for: source))
                .padding(.horizontal, PopoverMetrics.horizontalPadding)
        } else {
            ProgressView()
                .controlSize(.small)
                .frame(height: LimitRowMetrics.rowHeight)
        }
    }

    private func toolNote(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 12))
            .foregroundColor(.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Header Buttons

    private var refreshButton: some View {
        Button(action: { onMenuAction?(.refresh) }) {
            Image(systemName: "arrow.clockwise")
                .font(.system(size: 14))
                .foregroundColor(.secondary)
                .opacity(refreshState.canRefresh ? 1.0 : 0.3)
                .rotationEffect(.degrees(refreshState.isRefreshing ? rotationAngle : 0))
                .frame(width: 20, height: 20)
        }
        .buttonStyle(.plain)
        .disabled(!refreshState.canRefresh || refreshState.isRefreshing)
        .focusable(false)
    }

    /// A gear straight into Settings, rather than an ellipsis menu that duplicated the
    /// status item's right click menu. Everything that menu carried (accounts, updates,
    /// About, status pages, Quit) is still one right click away on the menu bar icon.
    private var settingsButton: some View {
        ZStack(alignment: .topTrailing) {
            Button(action: { onMenuAction?(.generalSettings) }) {
                Image(systemName: "gearshape")
                    .font(.system(size: 14))
                    .foregroundColor(.secondary)
                    .frame(width: 20, height: 20)
            }
            .buttonStyle(.plain)
            .focusable(false)
            .help(L.Menu.generalSettings)

            // The update dot lived on the ellipsis, so it moves here rather than disappearing
            if shouldShowUpdateBadge {
                Circle().fill(Color.red).frame(width: 6, height: 6).offset(x: 5, y: -5)
            }
        }
    }

    @ViewBuilder
    private func headerView(provider: ProviderType, showsControls: Bool, account: Account? = nil, showsStatus: Bool = true) -> some View {
        VStack(spacing: PopoverMetrics.statusLineTopGap) {
            titleRow(provider: provider, showsControls: showsControls, account: account)
            if showsStatus, let problem = serviceStatus.problems[provider] {
                statusLine(problem) { onMenuAction?(provider == .claude ? .claudeStatus : .codexStatus) }
            }
        }
    }

    /// "Claude Code is slow, since 9:12". Opens the status page it comes from.
    private func statusLine(_ problem: ServiceStatus, open: @escaping () -> Void) -> some View {
        Button(action: open) {
            ServiceStatusLine(problem: problem)
        }
        .buttonStyle(.plain)
        .focusable(false)
        .padding(.horizontal, PopoverMetrics.horizontalPadding)
    }

    @ViewBuilder
    private func titleRow(provider: ProviderType, showsControls: Bool, account: Account?) -> some View {
        let headerIconSize: CGFloat = 18
        let headerRowHeight: CGFloat = 20
        // The mark sits beside both lines and is centred on the pair, not on the title alone
        HStack(spacing: 8) {
            if provider == .claude {
                if let icon = ImageHelper.createClaudeMark(size: headerIconSize) {
                    Image(nsImage: icon)
                        .resizable()
                        .frame(width: headerIconSize, height: headerIconSize)
                } else {
                    Image(systemName: "chart.pie.fill")
                        .foregroundColor(.blue)
                }
            } else if let icon = ImageHelper.createCodexMark(size: headerIconSize) {
                Image(nsImage: icon)
                    .resizable()
                    .frame(width: headerIconSize, height: headerIconSize)
            }

            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 8) {
                    // Title and tier in their own tighter stack, so closing the gap between them
                    // does not also pull the app icon in
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(provider == .claude ? L.Usage.title : L.Usage.codexTitle)
                            .font(.headline)

                        // Subscription tier next to the title, so the header reads "Claude Team" / "Codex Plus".
                        // Same size as the title (`.headline` again, so the two cannot drift apart),
                        // dimmed and regular weight: it names the plan, it is not a second title.
                        // Not localized, it is the plan's own name.
                        let tier = settings.planLabel(for: account ?? (provider == .claude ? settings.currentAccount : settings.currentCodexAccount))
                        if !tier.isEmpty {
                            Text(tier)
                                .font(.headline)
                                .fontWeight(.regular)
                                .foregroundColor(.secondary)
                                .lineLimit(1)
                        }
                    }

                    Spacer()

                    // With tabs, both sit beside them
                    if showsControls && !hasTabs {
                        refreshButton
                        settingsButton
                    }
                }
                .frame(height: headerRowHeight, alignment: .center)

                // Which account this is, under the title and lined up with it
                if let account {
                    Text([account.displayName, settings.teamName(for: account)].filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
        }
        .padding(.horizontal)
        .padding(.top, 18)
    }

    @ViewBuilder
    private var updateNotificationView: some View {
        if showUpdateNotification {
            HStack(spacing: 6) {
                Image(systemName: "arrow.down.circle.fill")
                    .font(.system(size: 14))
                    .foregroundStyle(
                        LinearGradient(
                            colors: [.red, .orange, .yellow, .green, .blue, .purple, .red],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                rainbowText(L.Update.Notification.available)
                    .font(.system(size: 14))
            }
            .padding(.horizontal, 12)
            .padding(.top, -8)
            .padding(.bottom, 6)
            .transition(.opacity.combined(with: .scale))
        }
    }

    @ViewBuilder
    private func codexOnlyMainContent(codex: CodexUsageData?) -> some View {
        if let codex {
            codexRows(codex)
        } else if let error = codexErrorMessage {
            if codexNeedsRelogin {
                // All three refresh levels failed: offer a one click sign in again. The error text
                // sends people to Settings, which is not what the button does, so it is not shown.
                PopoverMessage(icon: "lock", text: L.Usage.loginExpired) {
                    Button { onMenuAction?(.codexRelogin) } label: {
                        Text(L.Usage.codexRelogin).padding(.horizontal, 8)
                    }
                    .buttonStyle(.borderedProminent)
                }
            } else {
                PopoverMessage(icon: "exclamationmark.triangle", text: error) {
                    HStack(spacing: 10) {
                        Button(L.Usage.refresh) { onMenuAction?(.refreshCodex) }
                        Button(L.Usage.goToSettings) { onMenuAction?(.authSettings) }
                    }
                }
            }
        } else {
            VStack(spacing: 12) {
                ProgressView()
                    .scaleEffect(1.2)
                Text(L.Usage.loading)
                    .font(.subheadline)
                    .foregroundColor(.secondary)
            }
            .frame(height: 100)
        }
    }

    private var singleProviderBody: some View {
        VStack(spacing: contentSpacing) {
            headerView(provider: .claude, showsControls: true)
            claudeMainContent
            updateNotificationView
            Spacer()
        }
    }

    private func codexOnlyBody(codex: CodexUsageData?) -> some View {
        VStack(spacing: contentSpacing) {
            headerView(provider: .codex, showsControls: true)
            codexOnlyMainContent(codex: codex)
            updateNotificationView
            Spacer()
        }
    }

    /// Claude on top, Codex below, in the same width as single provider mode. The controls
    /// sit on the top (Claude) header, where they are in single provider mode too.
    private func multiProviderBody(codex: CodexUsageData?) -> some View {
        VStack(spacing: 0) {
            VStack(spacing: contentSpacing) {
                headerView(provider: .claude, showsControls: true)
                claudeMainContent
            }

            sectionDivider

            VStack(spacing: contentSpacing) {
                headerView(provider: .codex, showsControls: false)
                codexOnlyMainContent(codex: codex)
            }

            updateNotificationView
            Spacer()
        }
    }

    var body: some View {
        // As tall as what is in it, and scrolling once that no longer fits on the screen
        CappedHeight(limit: (NSScreen.main?.visibleFrame.height ?? 800) - 24) {
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 0) {
                    if hasTabs { tabRow }
                    switch shownTab {
                    case .sessions:
                        LiveSessionsSection(store: liveSessions)
                            .padding(.top, 10)
                            .padding(.bottom, PopoverMetrics.bottomPadding)
                    case .usage:
                        PanelUsageSection(store: panelUsage)
                            .padding(.top, 14)
                            .padding(.bottom, PopoverMetrics.bottomPadding + 6)
                    case .limits:
                        limitsBody
                            .frame(width: contentWidth, height: usesSections ? nil : contentHeight)
                    }
                }
            }
            .bouncesOnlyWhenScrollable()
        }
        .frame(width: contentWidth)
        .capsuleButtons()
        .animation(.easeInOut(duration: 0.25), value: isMultiProviderActive)
        .animation(.easeInOut(duration: 0.25), value: isCodexOnlyActive)
        .id(localization.updateTrigger)  // Rebuild the view when the language changes
        .onAppear {
            var transaction = Transaction(animation: nil)
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                showRemainingMode = true
            }
            // Start the spinner animation when a refresh is already running as this opens
            if refreshState.isRefreshing {
                startRotationAnimation()
            }
            // Show the notification when there is an update message
            if refreshState.notificationMessage != nil {
                withAnimation {
                    showUpdateNotification = true
                }
                // Hide the notification after 3 seconds
                DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                    withAnimation {
                        showUpdateNotification = false
                    }
                }
            }
        }
        .onChange(of: refreshState.isRefreshing) { newValue in
            if newValue { startRotationAnimation() } else { stopRotationAnimation() }
        }
        .onChange(of: refreshState.notificationMessage) { message in
            // Watch for changes to the notification message
            if message != nil {
                withAnimation {
                    showUpdateNotification = true
                }
                // Hide the notification after 3 seconds
                DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                    withAnimation {
                        showUpdateNotification = false
                    }
                }
            } else {
                withAnimation {
                    showUpdateNotification = false
                }
            }
        }
        .onDisappear {
            // Tear down the timer when the view disappears
            stopRotationAnimation()
            liveSessions.stop()
        }
        #if DEBUG
        .background(
            UserSettings.shared.debugKeepDetailWindowOpen ? Color.white : Color.clear
        )
        #endif
    }

    /// The tabs, with refresh and settings beside them.
    private var tabRow: some View {
        HStack(spacing: 8) {
            // Without the number of sessions where the words are longer
            ViewThatFits(in: .horizontal) {
                tabs(showsCount: true, inset: 12)
                tabs(showsCount: true, inset: 9)
                tabs(showsCount: false, inset: 9)
            }
            Spacer(minLength: 0)
            refreshButton
            settingsButton
        }
        .padding(.horizontal, PopoverMetrics.horizontalPadding)
        .padding(.top, 14)
    }

    private func tabs(showsCount: Bool, inset: CGFloat) -> some View {
        var options: [(value: PanelTab, title: String)] = [(.limits, L.LiveSessions.limitsTab)]
        if hasUsageTab { options.append((.usage, L.Insights.usage)) }
        if hasSessionsTab { options.append((.sessions, showsCount ? "\(L.Insights.sessions) \(liveSessions.rows.count)" : L.Insights.sessions)) }
        return SettingSegments(
            options: options,
            selection: Binding { shownTab } set: { tab = $0 },
            marked: liveSessions.rows.contains { $0.session.state == .waiting } ? .sessions : nil,
            inset: inset
        )
    }

    @ViewBuilder
    private var limitsBody: some View {
        if usesSections {
            sectionsBody
        } else if isMultiProviderActive {
            multiProviderBody(codex: codexUsageData)
        } else if isCodexOnlyActive {
            codexOnlyBody(codex: codexUsageData)
        } else {
            singleProviderBody
        }
    }

    private func toggleRemainingMode() {
        withAnimation(.spring(response: 0.42, dampingFraction: 0.78, blendDuration: 0.05)) {
            showRemainingMode.toggle()
        }
    }
}

// Preview
struct UsageDetailView_Previews: PreviewProvider {
    @State static var sampleData: UsageData? = UsageData(
        fiveHour: UsageData.LimitData(
            percentage: 45,
            resetsAt: Date().addingTimeInterval(3600 * 2.5)
        ),
        sevenDay: nil,
        opus: nil,
        sonnet: nil,
        extraUsage: nil
    )

    @State static var errorMsg: String? = nil
    @State static var codexErrorMsg: String? = nil
    @State static var codexData: CodexUsageData? = nil
    @State static var codexNeedsRelogin = false
    @StateObject static var refreshState = RefreshState()
    @State static var hasUpdate = false
    @State static var shouldShowBadge = false

    static var previews: some View {
        UsageDetailView(
            usageData: $sampleData,
            codexUsageData: $codexData,
            errorMessage: $errorMsg,
            codexErrorMessage: $codexErrorMsg,
            codexNeedsRelogin: $codexNeedsRelogin,
            refreshState: refreshState,
            extraAccounts: ExtraAccountsUsage(),
            hasAvailableUpdate: $hasUpdate,
            shouldShowUpdateBadge: $shouldShowBadge
        )
    }
}

/// Gives its one child the height it wants, up to a limit
private struct CappedHeight: Layout {
    let limit: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let child = subviews.first else { return .zero }
        let ideal = child.sizeThatFits(ProposedViewSize(width: proposal.width, height: nil))
        return CGSize(width: ideal.width, height: min(ideal.height, limit))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
    }
}

private extension View {
    @ViewBuilder
    func bouncesOnlyWhenScrollable() -> some View {
        if #available(macOS 13.3, *) { scrollBounceBehavior(.basedOnSize) } else { self }
    }
}
