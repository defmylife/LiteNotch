import SwiftUI

/// What the check-in and review forms send on Save, in order. Pure, so the
/// rule is tested: nothing is sent until Save, so choosing a face does not
/// end the bookend (and swap the card away) before the line is written.
public enum ReflectDraft {
    public static func morning(mood: Int?, text: String) -> [ShellCommand] {
        var out: [ShellCommand] = []
        if let mood { out.append(.wellnessMood(slot: .am, value: mood)) }
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if !t.isEmpty { out.append(.wellnessIntention(t)) }
        return out
    }

    public static func evening(mood: Int?, question: Int, text: String) -> [ShellCommand] {
        var out: [ShellCommand] = []
        if let mood { out.append(.wellnessMood(slot: .pm, value: mood)) }
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if !t.isEmpty { out.append(.wellnessReview(question: question, text: t)) }
        return out
    }
}

/// The morning check-in on Home's big card: five faces, the day's Stoic
/// prompt, one line of intention, Save and Another prompt.
struct CheckInCard: View {
    let today: WellnessToday
    let send: (ShellCommand) -> Void
    var keyboard: (Bool) -> Void = { _ in }
    @State private var mood: Int?
    @State private var text = ""
    @FocusState private var focused: Bool
    @Environment(\.isSnapshot) private var snapshot

    var body: some View {
        Card(padding: 10, expand: true) {
            VStack(alignment: .leading, spacing: 7) {
                HStack {
                    Text(verbatim: "Good morning").nfont(.emphasis).foregroundStyle(NT.text1)
                    Spacer(minLength: 4)
                    Button {
                        send(.wellnessSkip(slot: .am))
                    } label: {
                        Text(verbatim: "Not today").nfont(.caption).foregroundStyle(NT.text3)
                    }
                    .buttonStyle(.plain)
                }
                MoodPicker(selected: mood ?? today.moodAm) { mood = $0 }
                if let p = today.prompt {
                    VText(p.text).nfont(.body).foregroundStyle(NT.text2)
                        .lineLimit(3).fixedSize(horizontal: false, vertical: true)
                        .help(p.label)
                }
                field
                HStack(spacing: 8) {
                    TextPill(
                        title: "Save", tint: NT.onAccent, background: NT.accent, height: 22, weight: .semibold
                    ) {
                        save()
                    }
                    Button {
                        send(.wellnessPromptNext)
                    } label: {
                        Text(verbatim: "Another prompt").nfont(.caption).foregroundStyle(NT.accentText)
                    }
                    .buttonStyle(.plain)
                    Spacer(minLength: 0)
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
    }

    @ViewBuilder private var field: some View {
        let prompt = "One thing for today\u{2026}"
        Group {
            if snapshot {
                Text(verbatim: text.isEmpty ? (today.intention ?? prompt) : text)
                    .nfont(.body).foregroundStyle(NT.text3).lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                TextField("", text: $text, prompt: Text(verbatim: prompt).foregroundColor(NT.text3))
                    .textFieldStyle(.plain).font(NType.body.font).foregroundStyle(NT.text1)
                    .focused($focused)
                    .onChange(of: focused) { _, f in keyboard(f) }
                    .onSubmit(save)
                    .accessibilityLabel(Text(verbatim: "Intention for today"))
            }
        }
        .padding(.horizontal, 8).frame(height: 24)
        .background(NT.fillHi, in: RoundedRectangle(cornerRadius: NT.radiusControl, style: .continuous))
    }

    private func save() {
        let commands = ReflectDraft.morning(mood: mood, text: text)
        guard !commands.isEmpty else { return }
        focused = false
        keyboard(false)
        commands.forEach(send)
    }
}
