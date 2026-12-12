import SwiftUI

struct AgentsTab: View {
    let vm: ViewModel
    @ObservedObject var model: PanelState
    @Environment(\.clockOffsetMs) private var offset

    private var send: (ShellCommand) -> Void { model.send }
    private var anyConnected: Bool { AgentsText.anyConnected(vm.agents) }

    var body: some View {
        // Island: Sessions | Usage is in the tab bar, so the page is only
        // its cards.
        IslandOr {
            islandBody
        } attached: {
            attachedBody
        }
    }

    @ViewBuilder private var islandBody: some View {
        switch model.agentsPane {
        case .sessions:
            if vm.agents.sessions.isEmpty {
                empty.block(alignment: .center)
            } else {
                sessionCards
            }
        case .usage:
            usagePane
        }
    }

    private var usagePane: some View {
        UsagePane(
            usage: vm.usage, statusline: vm.agents.statuslineInstalled, send: send,
            detail: model.usageDetail, showDetail: { [model] in model.usageDetail = $0 }
        )
        // Looking at the limits is a reason to read them (at most
        // every 3 minutes, and only with the reading turned on).
        .onAppear {
            if vm.settings.agent.oauthUsage { model.refreshClaudeCodeLogin(force: false) }
            model.app?.antigravity.refresh()
        }
    }

    private var attachedBody: some View {
        VStack(spacing: NSpace.m) {
            HStack(spacing: NSpace.m) {
                SegmentedPill(
                    options: [(AgentsPane.sessions, "Sessions"), (AgentsPane.usage, "Usage")],
                    selection: $model.agentsPane, label: "Agents view")
                Spacer(minLength: 4)
                // Disconnecting lives in Settings › Agents; here only the way in.
                if model.agentsPane == .sessions && !anyConnected && !vm.agents.sessions.isEmpty {
                    connectButton
                }
            }
            .frame(height: NControl.regular)
            switch model.agentsPane {
            case .sessions:
                if vm.agents.sessions.isEmpty {
                    empty
                } else {
                    sessionList
                }
            case .usage:
                usagePane
            }
        }
    }

    @ViewBuilder private var empty: some View {
        if anyConnected {
            EmptyState(
                symbol: "terminal", title: "No sessions yet",
                hint: "Start a connected agent in a terminal and it shows up here.")
        } else {
            EmptyState(
                symbol: "terminal", title: "No coding agent connected",
                hint: "Connect Claude Code, Codex or Antigravity to see their sessions here."
            ) {
                connectButton
            }
        }
    }

    private var connectButton: some View {
        TextPill(title: "Connect an agent", tint: NT.onAccent, background: NT.accent, height: NControl.small, weight: .semibold) {
            model.openSettings(.agents)
        }
        .help("Opens Settings \u{203A} Agents, with every agent LiteNotch can connect to")
    }

    /// Island: one card per session, three across; more scroll sideways.
    private var sessionCards: some View {
        let now = nowMs(Date(), offset: offset)
        return SideScroll {
            HStack(spacing: ModuleGrid.gap) {
                ForEach(vm.agents.sessions, id: \.id) { s in
                    Button {
                        model.openSession(s)
                    } label: {
                        SessionCard(session: s, now: now)
                            .floatingCard()
                            .contentShape(RoundedRectangle(cornerRadius: ModuleGrid.radius, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .frame(width: ModuleGrid.third)
                    .help(s.app == nil ? "Its terminal is not known yet" : "Show this session\u{2019}s window")
                }
                // Sessions came in, but no agent is connected: the way in.
                if !anyConnected {
                    connectButton
                        .floatingCard(alignment: .center)
                        .frame(width: ModuleGrid.third)
                }
            }
        }
    }

    private var sessionList: some View {
        let now = nowMs(Date(), offset: offset)
        return NotchScroll {
            ForEach(Array(vm.agents.sessions.enumerated()), id: \.element.id) { i, s in
                Button {
                    model.openSession(s)
                } label: {
                    SessionRow(session: s, now: now)
                }
                .buttonStyle(.plain)
                .rowHover()
                .help(s.app == nil ? "Its terminal is not known yet" : "Show this session\u{2019}s window")
                if i < vm.agents.sessions.count - 1 { Hairline().padding(.horizontal, NSpace.s) }
            }
            .padding(.horizontal, NSpace.s)
        }
        .padding(.horizontal, -6)
    }
}

/// Project, state and age; under them which agent it is and its last words.
struct SessionRow: View {
    let session: AgentSession
    let now: Int

    var body: some View {
        VStack(alignment: .leading, spacing: NSpace.xxs) {
            HStack(spacing: NSpace.m) {
                VText(session.project).nfont(.emphasis).foregroundStyle(NT.text1).lineLimit(1)
                StatusChip(status: session.status)
                Spacer(minLength: 0)
                Text(verbatim: Format.relative(from: session.lastEventMs, nowMs: now))
                    .nfont(.caption).foregroundStyle(NT.text3)
                if session.app != nil {
                    Image(systemName: "arrow.up.forward").glyph(NGlyph.tiny)
                        .foregroundStyle(NT.text3)
                }
            }
            HStack(spacing: NSpace.s) {
                Text(verbatim: Format.agentName(sessionId: session.id))
                    .nfont(.captionStrong).foregroundStyle(NT.text3).fixedSize()
                if let m = session.lastMessage, !m.isEmpty {
                    VText(m).nfont(.body).foregroundStyle(NT.text2).lineLimit(1)
                }
            }
        }
        .padding(.vertical, NSpace.s)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .help(Format.sessionDetail(session))
    }
}

/// Island: a session as a card: project and age, its state, then which
/// agent and its last words at the bottom.
struct SessionCard: View {
    let session: AgentSession
    let now: Int

    var body: some View {
        VStack(alignment: .leading, spacing: NSpace.s) {
            HStack(alignment: .firstTextBaseline, spacing: NSpace.s) {
                VText(session.project).nfont(.emphasis).foregroundStyle(NT.text1).lineLimit(1)
                Spacer(minLength: 0)
                Text(verbatim: Format.relative(from: session.lastEventMs, nowMs: now))
                    .nfont(.caption).foregroundStyle(NT.text3).fixedSize()
            }
            StatusChip(status: session.status)
            Spacer(minLength: 0)
            Text(verbatim: Format.agentName(sessionId: session.id))
                .nfont(.caption).foregroundStyle(NT.text3).lineLimit(1)
            if let m = session.lastMessage, !m.isEmpty {
                VText(m).nfont(.body).foregroundStyle(NT.text1).lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .help(Format.sessionDetail(session))
    }
}

struct StatusChip: View {
    let status: AgentStatus

    var body: some View {
        let tone: StatusTag.Tone =
            switch status {
            case .waitingApproval: .accent
            case .waitingInput: .accentOutline
            case .working: .strong
            default: .neutral
            }
        StatusTag(title: Format.statusLabel(status), tone: tone)
    }
}

// MARK: - Usage

enum UsageText {
    /// A limit bar's colour in the panel: the text colour, the accent from
    /// 80 %, red from 95 % (the notch's own gauges are styled apart).
    static func limitTint(_ pct: Double) -> Color {
        pct >= 95 ? NT.deny : (pct >= 80 ? NT.accent : NT.text1)
    }

    static let offer = "Show your Claude Code usage limits here."
    static let waiting = "Usage limits appear after your next Claude Code message."
    static let tokensHint = "Usage appears after your first message to Claude Code, Codex or Antigravity."
    static let costHint =
        "What this use would cost at API list prices, from the agents\u{2019} own logs. A plan bills differently; Gemini has no price here."
    static let codexWaiting = "Limits reset. They update after Codex\u{2019}s next reply."

    /// The first reset still to come among a card's windows ("resets in
    /// 1h 59m"), "reset" when all have passed, nil when none is known.
    static func nextReset(_ resets: [Int?], nowMs: Int) -> String? {
        let known = resets.compactMap { $0 }
        guard !known.isEmpty else { return nil }
        guard let next = known.filter({ $0 > nowMs }).min() else { return "reset" }
        return Format.resetsIn(resetsAtMs: next, nowMs: nowMs)
    }

    /// The weekday of the busiest day ("Wednesday"), in tokens or cost;
    /// nil when the week is empty.
    static func busiest(_ days: [UsageDay], cost: Bool) -> String? {
        let amount = { (d: UsageDay) in cost ? d.costMicros : d.tokens }
        guard let top = days.max(by: { amount($0) < amount($1) }), amount(top) > 0 else { return nil }
        return weekday.string(from: Date(timeIntervalSince1970: Double(top.dayStartMs) / 1000 + 12 * 3600))
    }

    private static let weekday: DateFormatter = {
        let f = DateFormatter()
        f.setLocalizedDateFormatFromTemplate("EEEE")
        return f
    }()
}

/// Limits on the left, one group per agent that reports them; Claude
/// Code's tokens this week on the right.
struct UsagePane: View {
    let usage: UsageSnapshot
    /// Whether LiteNotch is Claude Code's status line; nil when unknown.
    var statusline: Bool?
    var send: (ShellCommand) -> Void = { _ in }
    /// Island: the level below, models and projects this week.
    var detail = false
    /// Island: opens (true) or closes (false) the level below.
    var showDetail: (Bool) -> Void = { _ in }
    /// The chart's unit: tokens or estimated cost. Not saved.
    @State private var chartCost = false
    /// The bar under the pointer; its day replaces the legend.
    @State private var hoveredDay: Int?
    /// Models and projects over the seven days instead of today.
    @State private var sharesWeek = false
    /// Island's level below: today instead of this week.
    @State private var detailToday = false
    @Environment(\.clockOffsetMs) private var offset

    private var hasClaudeLimits: Bool {
        usage.fiveHour != nil || usage.sevenDay != nil || usage.web.contains { $0.id == ClaudeAppSignIn.accountId }
    }
    private var hasCodexLimits: Bool { usage.codex?.primary != nil || usage.codex?.secondary != nil }
    private var antigravityGroups: [QuotaGroup] { usage.antigravity?.groups.filter { !$0.windows.isEmpty } ?? [] }

    private var isEmpty: Bool {
        !hasClaudeLimits && !hasCodexLimits && antigravityGroups.isEmpty && !Format.hasTokenData(usage)
    }

    var body: some View {
        IslandOr {
            islandBody
        } attached: {
            attachedBody
        }
    }

    @ViewBuilder private var attachedBody: some View {
        if isEmpty {
            if statusline == true {
                EmptyState(
                    symbol: "chart.bar", title: "No usage yet",
                    hint: "\(UsageText.waiting)\n\(UsageText.tokensHint)"
                )
                .padding(.horizontal, 40)
            } else {
                EmptyState(symbol: "chart.bar", title: "No usage yet", hint: UsageText.offer) {
                    showLimitsButton
                }
                .padding(.horizontal, 40)
            }
        } else {
            HStack(alignment: .top, spacing: NPanel.leadCardGap) {
                limits.frame(width: NPanel.leadCardWidth)
                breakdown.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }
    }

    // MARK: Island (D2)

    /// Island: a card per agent's limits (two across, more scroll
    /// sideways), the week on one card under them; the models and
    /// projects one level down (`detail`).
    @ViewBuilder private var islandBody: some View {
        if isEmpty {
            Group {
                if statusline == true {
                    EmptyState(
                        symbol: "chart.bar", title: "No usage yet",
                        hint: "\(UsageText.waiting)\n\(UsageText.tokensHint)")
                } else {
                    EmptyState(symbol: "chart.bar", title: "No usage yet", hint: UsageText.offer) {
                        showLimitsButton
                    }
                }
            }
            .padding(.horizontal, 40)
            .block(alignment: .center)
        } else if detail {
            HStack(alignment: .top, spacing: ModuleGrid.gap) {
                shareCard("By model", detailToday ? usage.models : usage.weekModels)
                shareCard("By project", detailToday ? usage.projects : usage.weekProjects)
            }
            .detailPage(back: { showDetail(false) })
        } else {
            let now = nowMs(Date(), offset: offset)
            VStack(spacing: ModuleGrid.gap) {
                SideScroll {
                    HStack(alignment: .top, spacing: ModuleGrid.gap) {
                        islandLimitCards(now)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                // More cards than fit scroll; the row never widens the page.
                .frame(width: ModuleGrid.contentWidth, alignment: .leading)
                weekCard
            }
        }
    }

    private var limitCardCount: Int {
        1 + (usage.web.contains { $0.id == ClaudeAppSignIn.accountId } ? 1 : 0) + (hasCodexLimits ? 1 : 0)
            + antigravityGroups.count
    }

    /// Claude Code, Claude Desktop, Codex and each Antigravity group, a
    /// card each: the name and the next reset over two bars.
    @ViewBuilder private func islandLimitCards(_ now: Int) -> some View {
        let width = limitCardCount == 1 ? ModuleGrid.contentWidth : ModuleGrid.width(2)
        limitCard("Claude Code", resets: [usage.fiveHour?.resetsAtMs, usage.sevenDay?.resetsAtMs], now: now) {
            if let w = usage.fiveHour { islandWindowRow("5-hour", w.usedPct, w.resetsAtMs, 300, now) }
            if let w = usage.sevenDay { islandWindowRow("7-day", w.usedPct, w.resetsAtMs, 10_080, now) }
            if !hasClaudeLimits {
                Text(verbatim: statusline == true ? UsageText.waiting : UsageText.offer)
                    .nfont(.caption).foregroundStyle(NT.text3).fixedSize(horizontal: false, vertical: true)
                if statusline != true { showLimitsButton }
            }
        }
        .frame(width: width)
        if let app = usage.web.first(where: { $0.id == ClaudeAppSignIn.accountId }) {
            limitCard("Claude Desktop", resets: [app.fiveHour?.resetsAtMs, app.sevenDay?.resetsAtMs], now: now) {
                if let w = app.fiveHour { islandWindowRow("5-hour", w.usedPct, w.resetsAtMs, 300, now) }
                if let w = app.sevenDay { islandWindowRow("7-day", w.usedPct, w.resetsAtMs, 10_080, now) }
                if app.fiveHour == nil && app.sevenDay == nil {
                    Text(verbatim: app.error ?? "Read when you come to Claude Desktop.")
                        .nfont(.caption).foregroundStyle(app.error != nil ? NT.deny : NT.text3)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(width: width)
        }
        if let codex = usage.codex, hasCodexLimits {
            let windows = [codex.primary, codex.secondary].compactMap { $0 }
            limitCard("Codex", resets: windows.map(\.resetsAtMs), now: now) {
                // Readings come only with Codex's replies: after a quiet
                // spell every window has reset since.
                if windows.allSatisfy({ ($0.resetsAtMs ?? Int.max) <= now }) {
                    Text(verbatim: UsageText.codexWaiting)
                        .nfont(.caption).foregroundStyle(NT.text3)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    ForEach(Array(windows.enumerated()), id: \.offset) { _, w in
                        islandWindowRow(Format.windowName(minutes: w.windowMins), w.usedPct, w.resetsAtMs, w.windowMins, now)
                    }
                }
            }
            .frame(width: width)
        }
        // Models in a group share its two limits: a card per group.
        ForEach(Array(antigravityGroups.enumerated()), id: \.offset) { _, g in
            limitCard("Antigravity \u{00B7} \(g.name)", resets: g.windows.map(\.resetsAtMs), now: now) {
                ForEach(Array(g.windows.enumerated()), id: \.offset) { _, w in
                    islandWindowRow(Format.windowName(minutes: w.windowMins), w.usedPct, w.resetsAtMs, w.windowMins, now)
                }
            }
            .frame(width: width)
        }
    }

    private func limitCard<Content: View>(
        _ title: String, resets: [Int?], now: Int, @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: NSpace.s) {
            HStack(spacing: NSpace.s) {
                CardLabel(title, strong: true)
                Spacer(minLength: NSpace.xs)
                if let r = UsageText.nextReset(resets, nowMs: now) {
                    Text(verbatim: r).nfont(.caption).foregroundStyle(NT.text3).lineLimit(1).fixedSize()
                }
            }
            content()
        }
        // Tighter above and below, so the week's bars get the height.
        .padding(.horizontal, ModuleGrid.pad)
        .padding(.vertical, NSpace.s)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .module()
    }

    /// One window: its name and share over a bar; the reset is in the
    /// card's heading and the tooltip.
    private func islandWindowRow(_ title: String, _ pct: Double, _ resetsAt: Int?, _ windowMins: Int, _ now: Int)
        -> some View
    {
        let reset = resetsAt.map { $0 <= now } ?? false
        let elapsed = UsageGauge.elapsed(resetsAtMs: resetsAt, windowMins: windowMins, nowMs: now)
        return VStack(alignment: .leading, spacing: NSpace.xs) {
            HStack(spacing: NSpace.s) {
                Text(verbatim: title).nfont(.emphasis).foregroundStyle(NT.text1)
                Spacer(minLength: NSpace.xs)
                Text(verbatim: reset ? "\u{2013}" : Format.percent(pct))
                    .nfont(.emphasis).monospacedDigit().foregroundStyle(NT.text1)
            }
            ProgressBar(value: reset ? 0 : pct / 100, tint: tint(pct), marker: elapsed)
        }
        .accessibilityElement(children: .combine)
        .help(
            resetsAt.map {
                "\(Format.percent(pct)) used, resets \(Date(timeIntervalSince1970: Double($0) / 1000).formatted(date: .abbreviated, time: .shortened))"
            } ?? "\(Format.percent(pct)) used")
    }

    /// The week: the unit switch and the total, the chart, the busiest
    /// day and the way one level down.
    @ViewBuilder private var weekCard: some View {
        if Format.hasTokenData(usage) {
            let weekTokens = usage.week.reduce(0) { $0 + $1.tokens }
            let weekCost = usage.week.reduce(0) { $0 + $1.costMicros }
            VStack(alignment: .leading, spacing: NSpace.xs) {
                HStack(spacing: NSpace.s) {
                    SegmentedPill(
                        options: [(false, "Tokens"), (true, "Cost")], selection: $chartCost,
                        label: "Chart unit", height: NControl.small)
                    Text(verbatim: "this week").nfont(.body).foregroundStyle(NT.text2).fixedSize()
                    Spacer(minLength: NSpace.m)
                    Text(verbatim: chartCost ? Format.cost(micros: weekCost) : Format.tokens(weekTokens))
                        .nfont(.heading).monospacedDigit().foregroundStyle(NT.accentText).fixedSize()
                }
                .help(UsageText.costHint)
                if !usage.week.isEmpty {
                    GeometryReader { g in
                        // The chart's labels take 28 pt; the bars the rest.
                        WeekChart(
                            days: usage.week, cost: chartCost, hovered: $hoveredDay,
                            barHeight: max(NSpace.s, g.size.height - 28))
                    }
                }
                HStack(spacing: NSpace.s) {
                    if let i = hoveredDay, usage.week.indices.contains(i) {
                        DayDetail(day: usage.week[i], cost: chartCost)
                    } else if let day = UsageText.busiest(usage.week, cost: chartCost) {
                        Text(verbatim: "Most on \(day)").nfont(.caption).foregroundStyle(NT.text3).lineLimit(1)
                    }
                    Spacer(minLength: NSpace.s)
                    Button {
                        showDetail(true)
                    } label: {
                        Text(verbatim: "By model and project \u{203A}")
                            .nfont(.captionStrong).foregroundStyle(NT.accentText).fixedSize()
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("Where the tokens went (or swipe down)")
                }
            }
            .padding(.horizontal, ModuleGrid.pad)
            .padding(.vertical, NSpace.s)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .module()
        } else {
            Text(verbatim: UsageText.tokensHint)
                .nfont(.body).foregroundStyle(NT.text3)
                .multilineTextAlignment(.center)
                .floatingCard(alignment: .center)
        }
    }

    /// Island's level below: one list card, a hairline between rows.
    private func shareCard(_ title: String, _ items: [UsageShare]) -> some View {
        VStack(alignment: .leading, spacing: NSpace.s) {
            HStack(spacing: NSpace.s) {
                CardLabel(title, strong: true)
                Spacer(minLength: NSpace.xs)
                Button {
                    detailToday.toggle()
                } label: {
                    Text(verbatim: detailToday ? "today" : "this week")
                        .nfont(.caption).foregroundStyle(NT.text3).fixedSize()
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(detailToday ? "Show this week" : "Show today")
            }
            if items.isEmpty {
                Text(verbatim: detailToday ? "Nothing yet today" : "Nothing in 7 days")
                    .nfont(.caption).foregroundStyle(NT.text3)
            } else {
                NotchScroll {
                    HairlineRows(items) { s in
                        HStack(spacing: NSpace.s) {
                            VText(s.name).nfont(.body).foregroundStyle(NT.text1).lineLimit(1).truncationMode(.middle)
                            Spacer(minLength: NSpace.xs)
                            Text(verbatim: Format.spend(tokens: s.tokens, costMicros: s.costMicros, cost: chartCost))
                                .nfont(.emphasis).monospacedDigit().foregroundStyle(NT.text1).lineLimit(1).fixedSize()
                        }
                        .help(Format.shareDetail(s))
                    }
                }
            }
        }
        .floatingCard()
    }

    // MARK: Limits

    private var limits: some View {
        Card(padding: 12, expand: true) {
            NotchScroll {
                VStack(alignment: .leading, spacing: NSpace.l) {
                    limitBlocks(nowMs(Date(), offset: offset))
                }
                .frame(maxWidth: .infinity, alignment: .topLeading)
            }
        }
    }

    @ViewBuilder private func limitBlocks(_ now: Int) -> some View {
        VStack(alignment: .leading, spacing: NSpace.s) {
            SectionLabel(text: "Claude Code")
            if let w = usage.fiveHour {
                windowRow("5-hour", w.usedPct, w.resetsAtMs, 300, now)
            }
            if let w = usage.sevenDay {
                windowRow("7-day", w.usedPct, w.resetsAtMs, 10_080, now)
            }
            if !hasClaudeLimits {
                Text(verbatim: statusline == true ? UsageText.waiting : UsageText.offer)
                    .nfont(.caption).foregroundStyle(NT.text3).fixedSize(horizontal: false, vertical: true)
                if statusline != true { showLimitsButton }
            }
        }
        if let app = usage.web.first(where: { $0.id == ClaudeAppSignIn.accountId }) {
            VStack(alignment: .leading, spacing: NSpace.s) {
                SectionLabel(text: "Claude Desktop")
                if let w = app.fiveHour { windowRow("5-hour", w.usedPct, w.resetsAtMs, 300, now) }
                if let w = app.sevenDay { windowRow("7-day", w.usedPct, w.resetsAtMs, 10_080, now) }
                if app.fiveHour == nil && app.sevenDay == nil {
                    Text(verbatim: app.error ?? "Read when you come to Claude Desktop.")
                        .nfont(.caption).foregroundStyle(app.error != nil ? NT.deny : NT.text3)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        if let codex = usage.codex, hasCodexLimits {
            let windows = [codex.primary, codex.secondary].compactMap { $0 }
            VStack(alignment: .leading, spacing: NSpace.s) {
                SectionLabel(text: "Codex")
                // Readings come only with Codex's replies: after
                // a quiet spell every window has reset since.
                if windows.allSatisfy({ ($0.resetsAtMs ?? Int.max) <= now }) {
                    Text(verbatim: UsageText.codexWaiting)
                        .nfont(.caption).foregroundStyle(NT.text3)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    ForEach(Array(windows.enumerated()), id: \.offset) { _, w in
                        windowRow(Format.windowName(minutes: w.windowMins), w.usedPct, w.resetsAtMs, w.windowMins, now)
                    }
                }
            }
        }
        if !antigravityGroups.isEmpty {
            // Models in a group share its two limits, so each
            // group is its own small block under one heading.
            VStack(alignment: .leading, spacing: NSpace.m) {
                SectionLabel(text: "Antigravity")
                ForEach(Array(antigravityGroups.enumerated()), id: \.offset) { _, g in
                    VStack(alignment: .leading, spacing: NSpace.xs) {
                        Text(verbatim: g.name).nfont(.caption).foregroundStyle(NT.text2).lineLimit(1)
                        ForEach(Array(g.windows.enumerated()), id: \.offset) { _, w in
                            windowRow(
                                Format.windowName(minutes: w.windowMins), w.usedPct, w.resetsAtMs, w.windowMins, now)
                        }
                    }
                }
            }
        }
    }

    private var showLimitsButton: some View {
        TextPill(title: "Show usage limits", tint: NT.onAccent, background: NT.accent, height: NControl.regular, weight: .semibold) {
            send(.statuslineInstall)
        }
        .help("Makes LiteNotch Claude Code\u{2019}s status line, keeping the one you have")
    }

    private func tint(_ pct: Double) -> Color { UsageText.limitTint(pct) }

    /// One line (name, reset, share) over a thin bar. A window whose reset
    /// time has passed shows as reset: its share is from before.
    private func windowRow(_ title: String, _ pct: Double, _ resetsAt: Int?, _ windowMins: Int, _ now: Int) -> some View {
        let reset = resetsAt.map { $0 <= now } ?? false
        let elapsed = UsageGauge.elapsed(resetsAtMs: resetsAt, windowMins: windowMins, nowMs: now)
        return VStack(alignment: .leading, spacing: NSpace.xxs) {
            HStack(spacing: NSpace.s) {
                Text(verbatim: title).nfont(.bodyMedium).foregroundStyle(NT.text2)
                if let r = resetsAt {
                    Text(verbatim: reset ? "reset" : Format.resetsIn(resetsAtMs: r, nowMs: now))
                        .nfont(.caption).foregroundStyle(NT.text3).lineLimit(1)
                }
                Spacer(minLength: 4)
                Text(verbatim: reset ? "\u{2013}" : Format.percent(pct))
                    .nfont(.emphasis).monospacedDigit()
                    .foregroundStyle(NT.text1)
            }
            // The line: how far the window is toward its reset.
            ProgressBar(value: reset ? 0 : pct / 100, tint: tint(pct), marker: elapsed)
        }
        .accessibilityElement(children: .combine)
        .help(
            resetsAt.map {
                "\(Format.percent(pct)) used, resets \(Date(timeIntervalSince1970: Double($0) / 1000).formatted(date: .abbreviated, time: .shortened))"
            } ?? "\(Format.percent(pct)) used")
    }

    // MARK: Breakdown

    /// Spend first (today and the week, estimated at list prices), then
    /// the week stacked by agent, then today's models and projects.
    @ViewBuilder private var breakdown: some View {
        if Format.hasTokenData(usage) {
            let today = usage.week.last
            let weekTokens = usage.week.reduce(0) { $0 + $1.tokens }
            let weekCost = usage.week.reduce(0) { $0 + $1.costMicros }
            let unit = { (tokens: Int, micros: Int) in
                chartCost ? Format.cost(micros: micros) : Format.tokens(tokens)
            }
            NotchScroll {
                VStack(alignment: .leading, spacing: NSpace.m) {
                    HStack(alignment: .firstTextBaseline, spacing: NSpace.xs) {
                        Text(verbatim: unit(today?.tokens ?? 0, today?.costMicros ?? 0))
                            .nfont(.title).monospacedDigit().foregroundStyle(NT.text1).fixedSize()
                        Text(verbatim: "today").nfont(.caption).foregroundStyle(NT.text3).fixedSize()
                        Text(verbatim: unit(weekTokens, weekCost))
                            .nfont(.emphasis).monospacedDigit().foregroundStyle(NT.text1)
                            .fixedSize().padding(.leading, NSpace.s)
                        Text(verbatim: "7 days").nfont(.caption).foregroundStyle(NT.text3).fixedSize()
                        Spacer(minLength: NSpace.m)
                        SegmentedPill(
                            options: [(false, "Tokens"), (true, "Cost")], selection: $chartCost,
                            label: "Chart unit", height: NControl.small
                        )
                        .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + 4 }
                    }
                    .help(UsageText.costHint)
                    if !usage.week.isEmpty {
                        WeekChart(days: usage.week, cost: chartCost, hovered: $hoveredDay)
                    }
                    if let i = hoveredDay, usage.week.indices.contains(i) {
                        DayDetail(day: usage.week[i], cost: chartCost)
                    } else {
                        AgentLegend(totals: Format.agentTotals(usage.week), cost: chartCost)
                    }
                    HStack(spacing: NSpace.m) {
                        SectionLabel(text: "Where it went")
                        Spacer(minLength: NSpace.m)
                        SegmentedPill(
                            options: [(false, "Today"), (true, "7 days")], selection: $sharesWeek,
                            label: "Range", height: NControl.small
                        )
                    }
                    shares("By model", sharesWeek ? usage.weekModels : usage.models)
                    shares("By project", sharesWeek ? usage.weekProjects : usage.projects)
                }
                .frame(maxWidth: .infinity, alignment: .topLeading)
            }
        } else {
            Text(verbatim: UsageText.tokensHint)
                .nfont(.body).foregroundStyle(NT.text3)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.horizontal, NSpace.xxl)
        }
    }

    private func shares(_ title: String, _ items: [UsageShare]) -> some View {
        VStack(alignment: .leading, spacing: NSpace.xxs) {
            SectionLabel(text: title)
            if items.isEmpty {
                Text(verbatim: sharesWeek ? "Nothing in 7 days" : "Nothing yet today").nfont(.caption).foregroundStyle(NT.text3)
            }
            ForEach(Array(items.enumerated()), id: \.offset) { _, s in
                HStack(spacing: NSpace.s) {
                    VText(s.name).nfont(.caption).foregroundStyle(NT.text2).lineLimit(1).truncationMode(.middle)
                    Spacer(minLength: 4)
                    Text(verbatim: Format.spend(tokens: s.tokens, costMicros: s.costMicros, cost: chartCost)).nfont(.caption)
                        .monospacedDigit()
                        .foregroundStyle(NT.text1).lineLimit(1).fixedSize()
                }
                .help(Format.shareDetail(s))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Seven bars, oldest first, each stacked by agent in its colour
/// (`NT.agent`); today is the last one and the only one with a number on
/// it, in the chosen unit.
struct WeekChart: View {
    let days: [UsageDay]
    /// Bars by estimated cost instead of tokens.
    var cost = false
    var hovered: Binding<Int?> = .constant(nil)
    var barHeight: CGFloat = 34

    private func amount(_ d: UsageDay) -> Int { cost ? d.costMicros : d.tokens }
    private func amount(_ a: AgentDay) -> Int { cost ? a.costMicros : a.tokens }

    var body: some View {
        let peak = max(1, days.map(amount).max() ?? 1)
        HStack(alignment: .bottom, spacing: NSpace.m) {
            ForEach(Array(days.enumerated()), id: \.offset) { i, d in
                let today = i == days.count - 1
                let height = max(2, barHeight * CGFloat(amount(d)) / CGFloat(peak))
                VStack(spacing: NSpace.xxs) {
                    VStack(spacing: NSpace.xxs) {
                        Spacer(minLength: 0)
                        if today {
                            Text(verbatim: cost ? Format.cost(micros: d.costMicros) : Format.tokens(d.tokens))
                                .nfont(.captionStrong).monospacedDigit()
                                .foregroundStyle(NT.text1).lineLimit(1).fixedSize()
                        }
                        bar(d, height: height)
                            .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
                    }
                    .frame(height: barHeight + 13)
                    Text(verbatim: Format.weekdayInitial(dayStartMs: d.dayStartMs))
                        .nfont(today ? .captionStrong : .caption)
                        .foregroundStyle(today ? NT.text1 : NT.text3)
                }
                .frame(maxWidth: .infinity)
                .opacity(hovered.wrappedValue == nil || hovered.wrappedValue == i ? 1 : 0.45)
                .contentShape(Rectangle())
                .onHover { inside in
                    if inside {
                        hovered.wrappedValue = i
                    } else if hovered.wrappedValue == i {
                        hovered.wrappedValue = nil
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: today ? "Today" : Format.weekdayInitial(dayStartMs: d.dayStartMs)))
                .accessibilityValue(Text(verbatim: Self.spoken(d)))
            }
        }
    }

    /// The agents' parts, Claude at the bottom; a day with tokens but no
    /// split (an older core) is one grey bar.
    @ViewBuilder private func bar(_ d: UsageDay, height: CGFloat) -> some View {
        if d.agents.isEmpty || amount(d) == 0 {
            Rectangle().fill(NT.text1.opacity(amount(d) > 0 ? 0.30 : 0.12)).frame(height: height)
        } else {
            VStack(spacing: 0) {
                ForEach(d.agents.reversed(), id: \.agent) { a in
                    Rectangle().fill(NT.agent(a.agent))
                        .frame(height: height * CGFloat(amount(a)) / CGFloat(amount(d)))
                }
            }
            .frame(height: height)
        }
    }

    static func spoken(_ d: UsageDay) -> String {
        var parts = ["\(Format.tokens(d.tokens)) tokens, \(d.messages) messages"]
        if d.costMicros > 0 { parts.append("about \(Format.cost(micros: d.costMicros))") }
        parts += d.agents.map { "\(Format.usageAgentName($0.agent)) \(Format.tokens($0.tokens))" }
        return parts.joined(separator: ", ")
    }
}

/// One dot per agent in its chart colour, with its week in the chosen unit.
struct AgentLegend: View {
    let totals: [AgentDay]
    var cost = false

    var body: some View {
        HStack(spacing: NSpace.l) {
            ForEach(totals, id: \.agent) { t in
                HStack(spacing: NSpace.xs) {
                    Circle().fill(NT.agent(t.agent)).frame(width: 6, height: 6)
                    Text(verbatim: Format.usageAgentName(t.agent)).nfont(.caption).foregroundStyle(NT.text2).lineLimit(1)
                    Text(verbatim: Format.spend(tokens: t.tokens, costMicros: t.costMicros, cost: cost))
                        .nfont(.caption).monospacedDigit().foregroundStyle(NT.text1).lineLimit(1).fixedSize()
                }
                .accessibilityElement(children: .combine)
            }
        }
    }
}

/// The hovered bar's day in place of the legend: the date, then each
/// agent's part in the chosen unit.
struct DayDetail: View {
    let day: UsageDay
    var cost = false

    var body: some View {
        HStack(spacing: NSpace.m) {
            Text(verbatim: Format.usageDay(dayStartMs: day.dayStartMs)).nfont(.captionStrong).foregroundStyle(NT.text1)
                .fixedSize()
            if day.agents.isEmpty {
                Text(verbatim: Format.spend(tokens: day.tokens, costMicros: day.costMicros, cost: cost))
                    .nfont(.caption).monospacedDigit().foregroundStyle(NT.text2)
            }
            AgentLegend(totals: day.agents, cost: cost)
        }
        .lineLimit(1)
    }
}

/// A row that scrolls sideways; in snapshots (which draw no scroll view)
/// its start, cut off at the right edge.
private struct SideScroll<Content: View>: View {
    @Environment(\.isSnapshot) private var snapshot
    @ViewBuilder var content: Content
    var body: some View {
        if snapshot {
            content.fixedSize(horizontal: true, vertical: false)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .clipped()
        } else {
            ScrollView(.horizontal, showsIndicators: false) { content }
        }
    }
}
