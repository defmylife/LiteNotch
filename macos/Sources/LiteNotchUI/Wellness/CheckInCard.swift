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

/// The morning check-in on Home's big card (mockup B1): the date, "How are
/// you feeling?", five faces; once a face is chosen, the day's Stoic prompt,
/// one line of intention, Save to diary and Another prompt.
struct CheckInCard: View {
    let today: WellnessToday
    let send: (ShellCommand) -> Void
    var keyboard: (Bool) -> Void = { _ in }
    @State private var mood: Int?
    @State private var text = ""
    @FocusState private var focused: Bool
    @Environment(\.isSnapshot) private var snapshot

    private var picked: Int? { mood ?? today.moodAm }

    var body: some View {
        Card(padding: NSpace.l, expand: true) {
            VStack(alignment: .leading, spacing: NSpace.m) {
                HStack {
                    CardLabel(WellnessHomeText.morningLabel(dayMs: today.dayMs))
                    Spacer(minLength: NSpace.xs)
                    Button {
                        send(.wellnessSkip(slot: .am))
                    } label: {
                        Text(verbatim: "Not today").nfont(.caption).foregroundStyle(NT.text3)
                    }
                    .buttonStyle(.plain)
                }
                Text(verbatim: "How are you feeling?")
                    .nfont(.title).foregroundStyle(NT.text1)
                MoodPicker(selected: picked, size: 34, spacing: NSpace.m) { mood = $0 }
                if picked != nil {
                    if let p = today.prompt {
                        (Text(verbatim: p.label + " \u{b7} ").font(NType.emphasis.font)
                            .foregroundColor(NT.accentText)
                            + Text(verbatim: p.text).font(NType.body.font).foregroundColor(NT.text1))
                            .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                    }
                    field
                    HStack(spacing: NSpace.m) {
                        TextPill(
                            title: "Save to diary", tint: NT.onAccent, background: NT.accent, height: NControl.regular,
                            weight: .semibold
                        ) {
                            save()
                        }
                        Button {
                            send(.wellnessPromptNext)
                        } label: {
                            Text(verbatim: "Another prompt").nfont(.body).foregroundStyle(NT.text2)
                        }
                        .buttonStyle(.plain)
                        Spacer(minLength: 0)
                    }
                } else {
                    Text(verbatim: "Not recorded today \u{b7} tap a face to start")
                        .nfont(.body).foregroundStyle(NT.text3)
                }
                Spacer(minLength: 0)
            }
            .padding(.trailing, NSpace.m)
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
    }

    @ViewBuilder private var field: some View {
        let prompt = "One line is enough"
        Group {
            if snapshot {
                Text(verbatim: text.isEmpty ? (today.intention ?? prompt) : text)
                    .nfont(.body).foregroundStyle(today.intention == nil ? NT.text3 : NT.text1).lineLimit(1)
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
        .padding(.horizontal, NSpace.m).frame(height: NControl.regular)
        .controlSurface(RoundedRectangle(cornerRadius: NT.radiusControl, style: .continuous), fill: NT.fillHi)
    }

    private func save() {
        let commands = ReflectDraft.morning(mood: mood, text: text)
        guard !commands.isEmpty else { return }
        focused = false
        keyboard(false)
        commands.forEach(send)
    }
}
