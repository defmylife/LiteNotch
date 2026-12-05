import SwiftUI

/// The evening review on Home's big card: five faces, one of three
/// questions, two lines, Save or Skip tonight, and the day in plain facts.
/// Facts only: no score, no colour that judges (D6).
struct EveningReviewCard: View {
    let today: WellnessToday
    let nowMs: Int
    let send: (ShellCommand) -> Void
    var keyboard: (Bool) -> Void = { _ in }
    @State private var mood: Int?
    @State private var question = 0
    @State private var text = ""
    @FocusState private var focused: Bool
    @Environment(\.isSnapshot) private var snapshot

    var body: some View {
        Card(padding: 10, expand: true) {
            NotchScroll {
                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        Text(verbatim: "This evening").nfont(.emphasis).foregroundStyle(NT.text1)
                        Spacer(minLength: 4)
                        Button {
                            send(.wellnessSkip(slot: .pm))
                        } label: {
                            Text(verbatim: "Skip tonight").nfont(.caption).foregroundStyle(NT.text3)
                        }
                        .buttonStyle(.plain)
                    }
                    MoodPicker(selected: mood ?? today.moodPm, size: 24) { mood = $0 }
                    chips
                    field
                    HStack(spacing: 8) {
                        TextPill(
                            title: "Save", tint: NT.onAccent, background: NT.accent, height: 22, weight: .semibold
                        ) {
                            save()
                        }
                        CopyForNotionButton(send: send)
                        Spacer(minLength: 0)
                    }
                    Hairline().padding(.vertical, 1)
                    (Text(verbatim: "Today, plainly: ").font(NType.captionStrong.font)
                        + Text(verbatim: WellnessText.facts(today, nowMs: nowMs).joined(separator: " \u{b7} "))
                        .font(NType.caption.font))
                        .foregroundStyle(NT.text2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private var chips: some View {
        HStack(spacing: 4) {
            ForEach(WellnessText.questionChips.indices, id: \.self) { i in
                Button {
                    question = i
                } label: {
                    Text(verbatim: WellnessText.questionChips[i])
                        .nfont(.caption).lineLimit(1).fixedSize()
                        .foregroundStyle(question == i ? NT.onAccent : NT.text2)
                        .padding(.horizontal, 7).frame(height: 20)
                        .background(question == i ? NT.accent : NT.fillHi, in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(question == i ? .isSelected : [])
            }
        }
    }

    @ViewBuilder private var field: some View {
        // The chosen question is the field's own prompt, so it costs no line.
        let prompt = today.questions.indices.contains(question) ? today.questions[question] : "A line or two\u{2026}"
        Group {
            if snapshot {
                Text(verbatim: text.isEmpty ? (today.review?.text ?? prompt) : text)
                    .nfont(.body).foregroundStyle(NT.text3).lineLimit(2)
                    .frame(maxWidth: .infinity, minHeight: 34, alignment: .topLeading)
            } else {
                TextField(
                    "", text: $text, prompt: Text(verbatim: prompt).foregroundColor(NT.text3), axis: .vertical
                )
                .lineLimit(2...2)
                .textFieldStyle(.plain).font(NType.body.font).foregroundStyle(NT.text1)
                .focused($focused)
                .onChange(of: focused) { _, f in keyboard(f) }
                .accessibilityLabel(Text(verbatim: "Your answer"))
            }
        }
        .padding(.horizontal, 8).padding(.vertical, 5)
        .background(NT.fillHi, in: RoundedRectangle(cornerRadius: NT.radiusControl, style: .continuous))
    }

    private func save() {
        let commands = ReflectDraft.evening(mood: mood, question: question, text: text)
        guard !commands.isEmpty else { return }
        focused = false
        keyboard(false)
        commands.forEach(send)
    }
}
