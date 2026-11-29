import SwiftUI

/// The notch's usage display in one choice: off, or which gauge.
enum UsageNotchChoice: Hashable {
    case off, ring, bar

    init(_ agent: AgentConfig) {
        self = !agent.usageGauges ? .off : agent.gaugeStyle == .bar ? .bar : .ring
    }

    func apply(to agent: inout AgentConfig) {
        agent.usageGauges = self != .off
        if self != .off { agent.gaugeStyle = self == .bar ? .bar : .ring }
    }
}

/// The kinds of account Settings › Usage offers.
enum UsageAccountKind: String, CaseIterable, Identifiable {
    case claudeApp, claudeCode, codex, gemini
    var id: String { rawValue }

    var name: String {
        switch self {
        case .claudeApp: return "Claude app"
        case .claudeCode: return "Claude Code"
        case .codex: return "Codex"
        case .gemini: return "Gemini"
        }
    }

    var symbol: String {
        switch self {
        case .claudeApp: return "macwindow"
        case .claudeCode: return "terminal"
        case .codex: return "chevron.left.forwardslash.chevron.right"
        case .gemini: return "sparkle"
        }
    }

    /// What adding it reads, said before the user adds it.
    var offer: String {
        switch self {
        case .claudeApp: return "Uses the app\u{2019}s own sign-in. macOS asks once to read \u{201C}Claude Safe Storage\u{201D}."
        case .claudeCode: return "Uses Claude Code\u{2019}s status line and login. macOS may ask to read its login."
        case .codex: return "Reads Codex\u{2019}s own logs on this Mac."
        case .gemini: return "Gemini keeps no limits on this Mac."
        }
    }

    /// Shown under the name once added.
    var source: String {
        switch self {
        case .claudeApp: return "Follows the app\u{2019}s sign-in"
        case .claudeCode: return "Terminal"
        case .codex: return "Codex app and terminal"
        case .gemini: return ""
        }
    }

    var canAdd: Bool { self != .gemini }

    func isAdded(_ agent: AgentConfig, statusline: Bool) -> Bool {
        switch self {
        case .claudeApp: return agent.webAccounts.contains { $0.id == ClaudeAppSignIn.accountId }
        case .claudeCode: return agent.oauthUsage || statusline
        case .codex: return agent.codexUsage
        case .gemini: return false
        }
    }
}

/// Settings › Usage › accounts: the AI apps whose limits the notch shows,
/// and adding one. Each kind knows where its numbers come from, so adding
/// is one click; what it reads is said before the click.
struct UsageAccounts: View {
    @Binding var agent: AgentConfig
    let vm: ViewModel
    let model: PanelState
    @State private var adding = false

    private var statusline: Bool { vm.agents.statuslineInstalled ?? false }
    private var added: [UsageAccountKind] { UsageAccountKind.allCases.filter { $0.isAdded(agent, statusline: statusline) } }
    private var addable: [UsageAccountKind] { UsageAccountKind.allCases.filter { !$0.isAdded(agent, statusline: statusline) } }

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            SectionLabel(text: "Accounts")
            if added.isEmpty && !adding {
                Text(verbatim: AccountsText.empty).nfont(.caption).foregroundStyle(NT.text3)
                    .fixedSize(horizontal: false, vertical: true)
            }
            ForEach(added) { kind in accountRow(kind) }
            if adding {
                ForEach(addable) { kind in offerRow(kind) }
                TextPill(title: "Cancel", tint: NT.text2, height: 22) { adding = false }
            } else if addable.contains(where: \.canAdd) {
                TextPill(title: "Add account", tint: NT.text1, height: 22) { adding = true }
            }
        }
    }

    private func icon(_ kind: UsageAccountKind, dim: Bool = false) -> some View {
        Image(systemName: kind.symbol).font(.system(size: 12, weight: .semibold))
            .foregroundStyle(dim ? NT.text3 : NT.text2).frame(width: 18)
    }

    private func accountRow(_ kind: UsageAccountKind) -> some View {
        let reading = AccountsText.reading(kind, vm.usage)
        return HStack(spacing: 8) {
            icon(kind)
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: kind.name).nfont(.body).foregroundStyle(NT.text1).lineLimit(1)
                Text(verbatim: reading.error ?? kind.source).nfont(.caption)
                    .foregroundStyle(reading.error != nil ? NT.deny : NT.text3).lineLimit(1)
            }
            Spacer(minLength: 4)
            VStack(alignment: .trailing, spacing: 3) {
                ForEach(Array(reading.gauges.enumerated()), id: \.offset) { _, g in
                    HStack(spacing: 5) {
                        Text(verbatim: g.windowMins >= 1440 ? "wk" : g.label).nfont(.caption).foregroundStyle(NT.text3)
                        UsageGauge(gauge: g).environment(\.gaugeStyle, .bar)
                    }
                }
            }
            Button { remove(kind) } label: {
                Image(systemName: "xmark").font(.system(size: 9, weight: .bold)).foregroundStyle(NT.text3)
                    .frame(width: 18, height: 18).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Remove \(kind.name)")
            .accessibilityLabel(Text(verbatim: "Remove \(kind.name)"))
        }
    }

    private func offerRow(_ kind: UsageAccountKind) -> some View {
        HStack(spacing: 8) {
            icon(kind, dim: !kind.canAdd)
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: kind.name).nfont(.body).foregroundStyle(kind.canAdd ? NT.text1 : NT.text3)
                Text(verbatim: kind.offer).nfont(.caption).foregroundStyle(NT.text3)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 4)
            if kind.canAdd {
                TextPill(title: "Add", tint: NT.onAccent, background: NT.accent, height: 22) { add(kind) }
            }
        }
    }

    private func add(_ kind: UsageAccountKind) {
        adding = false
        switch kind {
        case .claudeApp:
            agent.webAccounts.insert(WebAccount(id: ClaudeAppSignIn.accountId, label: "Claude app"), at: 0)
            agent.webActive = ClaudeAppSignIn.accountId
            // The settings reach the core first; the reading follows them.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                model.refreshClaudeWeb([ClaudeAppSignIn.accountId], force: true)
            }
        case .claudeCode:
            agent.oauthUsage = true
            if !statusline { model.send(.statuslineInstall) }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { model.refreshClaudeCodeLogin() }
        case .codex:
            agent.codexUsage = true
        case .gemini:
            break
        }
    }

    private func remove(_ kind: UsageAccountKind) {
        switch kind {
        case .claudeApp:
            agent.webAccounts.removeAll { $0.id == ClaudeAppSignIn.accountId }
        case .claudeCode:
            agent.oauthUsage = false
            // Gives Claude Code its own status line back.
            if statusline { model.send(.statuslineUninstall) }
        case .codex:
            agent.codexUsage = false
        case .gemini:
            break
        }
    }
}

enum AccountsText {
    static let empty = "Add the AI apps you use. While one is in front, the notch shows its 5-hour and weekly limits."

    /// An account's two windows as gauges, or why there are none.
    static func reading(_ kind: UsageAccountKind, _ u: UsageSnapshot) -> (gauges: [LimitGauge], error: String?) {
        func gauges(_ five: RateWindow?, _ seven: RateWindow?) -> [LimitGauge] {
            [five.map { LimitGauge(label: "5h", usedPct: $0.usedPct, resetsAtMs: $0.resetsAtMs, windowMins: 300) },
             seven.map { LimitGauge(label: "7d", usedPct: $0.usedPct, resetsAtMs: $0.resetsAtMs, windowMins: 10_080) }]
                .compactMap { $0 }
        }
        switch kind {
        case .claudeApp:
            guard let w = u.web.first(where: { $0.id == ClaudeAppSignIn.accountId }) else { return ([], nil) }
            let g = gauges(w.fiveHour, w.sevenDay)
            return (g, g.isEmpty ? (w.error ?? "Not read yet") : nil)
        case .claudeCode:
            let g = gauges(u.fiveHour, u.sevenDay)
            return (g, g.isEmpty ? (u.oauth?.error ?? "Shows after your next Claude Code message") : nil)
        case .codex:
            let g = [u.codex?.primary, u.codex?.secondary].compactMap { $0 }.sorted { $0.windowMins < $1.windowMins }
                .map { LimitGauge(label: Format.windowName(minutes: $0.windowMins), usedPct: $0.usedPct, resetsAtMs: $0.resetsAtMs, windowMins: $0.windowMins) }
            return (g, g.isEmpty ? "Shows after Codex\u{2019}s next reply" : nil)
        case .gemini:
            return ([], nil)
        }
    }
}
