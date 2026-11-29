import SwiftUI

/// Settings › Agents › Claude.ai accounts: add an account by its session
/// key, choose the one the desktop app uses, remove one. The key goes
/// straight to the Keychain; only an id and a name enter the settings.
struct ClaudeWebSettings: View {
    @Binding var agent: AgentConfig
    let usage: [WebUsage]
    let model: PanelState
    @Environment(\.isSnapshot) private var snapshot
    @State private var label = ""
    @State private var key = ""
    @State private var problem: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: "Claude.ai accounts").nfont(.body).foregroundStyle(NT.text1)
                Text(verbatim: ClaudeWebText.intro).nfont(.caption).foregroundStyle(NT.text3)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !agent.webAccounts.contains(where: { $0.id == ClaudeAppSignIn.accountId }) {
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(verbatim: "Claude app").nfont(.body).foregroundStyle(NT.text1)
                        Text(verbatim: ClaudeWebText.appCaption).nfont(.caption).foregroundStyle(NT.text3)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 4)
                    TextPill(title: "Use its sign-in", tint: NT.onAccent, background: NT.accent, height: 22, action: useApp)
                }
            }
            ForEach(agent.webAccounts) { a in account(a) }
            if agent.webAccounts.count < 8 {
                Text(verbatim: "Or add an account by its session key").nfont(.caption).foregroundStyle(NT.text3)
                addForm
            }
        }
    }

    private func account(_ a: WebAccount) -> some View {
        let active = agent.webActive == a.id
        let reading = usage.first { $0.id == a.id }
        return HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: active ? "\(a.label) \u{00B7} desktop app" : a.label)
                    .nfont(.body).foregroundStyle(NT.text1).lineLimit(1)
                Text(verbatim: ClaudeWebText.status(reading))
                    .nfont(.caption).foregroundStyle(reading?.error != nil ? NT.deny : NT.text3).lineLimit(1)
            }
            Spacer(minLength: 4)
            if !active {
                TextPill(title: "Use", tint: NT.text1, height: 22) { agent.webActive = a.id }
                    .help("The Claude desktop app is signed in to this account")
            }
            TextPill(title: "Refresh", tint: NT.text2, height: 22) { model.refreshClaudeWeb([a.id], force: true) }
            TextPill(title: "Remove", tint: NT.text2, height: 22) {
                ClaudeWebKeychain.delete(account: a.id)
                agent.webAccounts.removeAll { $0.id == a.id }
            }
        }
    }

    private var addForm: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                field(TextField("", text: $label, prompt: Text(verbatim: "Name").foregroundColor(NT.text3)), "Name", text: label)
                    .frame(width: 90)
                field(SecureField("", text: $key, prompt: Text(verbatim: "Session key").foregroundColor(NT.text3)), "Session key", text: key.isEmpty ? "" : "\u{2022}\u{2022}\u{2022}\u{2022}")
                TextPill(title: "Add", tint: NT.text1, height: 22, action: add)
            }
            if let problem {
                Text(verbatim: problem).nfont(.caption).foregroundStyle(NT.deny)
            }
        }
    }

    @ViewBuilder private func field<F: View>(_ f: F, _ prompt: String, text: String) -> some View {
        Group {
            if snapshot {
                Text(verbatim: text.isEmpty ? prompt : text).nfont(.body)
                    .foregroundStyle(text.isEmpty ? NT.text3 : NT.text1).lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                f.textFieldStyle(.plain).font(NType.body.font).foregroundStyle(NT.text1)
                    .simultaneousGesture(TapGesture().onEnded { model.requestKeyboard(true) })
                    .accessibilityLabel(Text(verbatim: prompt))
            }
        }
        .padding(.horizontal, 7).frame(height: 22)
        .background(NT.fill, in: RoundedRectangle(cornerRadius: NT.radiusControl, style: .continuous))
    }

    private func useApp() {
        agent.webAccounts.insert(WebAccount(id: ClaudeAppSignIn.accountId, label: "Claude app"), at: 0)
        agent.webActive = ClaudeAppSignIn.accountId
        // The settings reach the core first; the reading follows them.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
            model.refreshClaudeWeb([ClaudeAppSignIn.accountId], force: true)
        }
    }

    private func add() {
        guard let clean = ClaudeWeb.cleanKey(key) else {
            problem = ClaudeWebText.badKey
            return
        }
        let id = UUID().uuidString
        guard ClaudeWebKeychain.save(clean, account: id) else {
            problem = "Could not save the key in the Keychain"
            return
        }
        let name = label.trimmingCharacters(in: .whitespaces)
        agent.webAccounts.append(WebAccount(id: id, label: name.isEmpty ? "Claude.ai" : name))
        if agent.webActive == nil { agent.webActive = id }
        label = ""
        key = ""
        problem = nil
        model.requestKeyboard(false)
        // The settings reach the core first; the reading follows them.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { model.refreshClaudeWeb([id], force: true) }
    }
}

enum ClaudeWebText {
    static let intro = "The 5-hour and weekly limits of the Claude app\u{2019}s account, from claude.ai. Read when you come to the Claude app, never on a timer. claude.ai\u{2019}s own interface, not documented: it may stop working."
    static let appCaption = "Reads the account the Claude app is signed in to, from its own cookies; nothing to paste. macOS asks once whether \u{201C}security\u{201D} may read \u{201C}Claude Safe Storage\u{201D}."
    static let badKey = "That does not look like a session key. Paste the value of the sessionKey cookie."

    static func oauthCaption(_ r: WebUsage?) -> String {
        let what = "The terminal account\u{2019}s 5-hour and weekly limits from Anthropic, read with Claude Code\u{2019}s saved login (never renewed) when the status line has none. Not documented: it may stop working."
        guard let r else { return what }
        return status(r)
    }

    static func status(_ r: WebUsage?) -> String {
        guard let r else { return "Not read yet" }
        if let e = r.error { return e }
        guard r.updatedMs != 0 else { return "Not read yet" }
        let parts = [r.fiveHour.map { "5h \(Int($0.usedPct.rounded()))%" }, r.sevenDay.map { "week \(Int($0.usedPct.rounded()))%" }]
        return parts.compactMap { $0 }.joined(separator: " \u{00B7} ")
    }
}
