import SwiftUI

/// The evening review on Home's big card (mockup v2): the title and the
/// morning's mood, five faces, three question chips, the chosen question,
/// two lines, Save to diary and Skip tonight. The day's facts sit beside it
/// (`PlainlyCard`). Facts only: no score, no colour that judges (D6).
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
        Card(padding: NSpace.l, expand: true) {
            VStack(alignment: .leading, spacing: NSpace.m) {
                HStack(alignment: .firstTextBaseline) {
                    Text(verbatim: "Evening review")
                        .nfont(.title).foregroundStyle(NT.text1)
                    Spacer(minLength: NSpace.xs)
                    if let m = today.moodAm, (1...5).contains(m) {
                        Text(verbatim: "This morning: \(WellnessText.moods[m - 1])")
                            .nfont(.caption).foregroundStyle(NT.text2)
                    }
                }
                MoodPicker(selected: mood ?? today.moodPm, size: 30, spacing: NSpace.m) { mood = $0 }
                chips
                Text(verbatim: questionText).nfont(.body).foregroundStyle(NT.text1)
                    .lineLimit(1).minimumScaleFactor(0.85)
                field
                // The full words where they fit; Island's half card is
                // narrower, so "Copy for Notion" says "Copy" there.
                ViewThatFits(in: .horizontal) {
                    buttons(short: false)
                    buttons(short: true)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    private func buttons(short: Bool) -> some View {
        HStack(spacing: short ? NSpace.s : NSpace.m) {
            TextPill(
                title: "Save to diary", tint: NT.onAccent, background: NT.accent, height: NControl.regular,
                weight: .semibold
            ) {
                save()
            }
            Button {
                send(.wellnessSkip(slot: .pm))
            } label: {
                Text(verbatim: "Skip tonight").nfont(.body).foregroundStyle(NT.text2).fixedSize()
            }
            .buttonStyle(.plain)
            Spacer(minLength: 0)
            CopyForNotionButton(send: send, short: short)
        }
    }

    private var questionText: String {
        today.questions.indices.contains(question) ? today.questions[question] : ""
    }

    private var chips: some View {
        HStack(spacing: NSpace.s) {
            ForEach(WellnessText.questionChips.indices, id: \.self) { i in
                let on = question == i
                Button {
                    question = i
                } label: {
                    Text(verbatim: WellnessText.questionChips[i])
                        .nfont(.caption).lineLimit(1).fixedSize()
                        .foregroundStyle(NT.text1)
                        .padding(.horizontal, NSpace.m).frame(height: NControl.small)
                        .background(on ? NT.accent.opacity(0.18) : Color.clear, in: Capsule())
                        .overlay(Capsule().strokeBorder(on ? NT.accent : NT.fillHi, lineWidth: 1))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }

    @ViewBuilder private var field: some View {
        let prompt = "A sentence or two"
        Group {
            if snapshot {
                Text(verbatim: text.isEmpty ? (today.review?.text ?? prompt) : text)
                    .nfont(.body).foregroundStyle(today.review == nil ? NT.text3 : NT.text1).lineLimit(2)
                    .frame(maxWidth: .infinity, minHeight: 32, alignment: .topLeading)
            } else {
                TextField(
                    "", text: $text, prompt: Text(verbatim: prompt).foregroundColor(NT.text3), axis: .vertical
                )
                .lineLimit(2...2)
                .textFieldStyle(.plain).font(NType.body.font).foregroundStyle(NT.text1)
                .focused($focused)
                .onChange(of: focused) { _, f in keyboard(f) }
                .accessibilityLabel(Text(verbatim: questionText.isEmpty ? "Your answer" : questionText))
            }
        }
        .padding(.horizontal, NSpace.m).padding(.vertical, NSpace.s)
        .controlSurface(RoundedRectangle(cornerRadius: NT.radiusControl, style: .continuous), fill: NT.fillHi)
    }

    private func save() {
        let commands = ReflectDraft.evening(mood: mood, question: question, text: text)
        guard !commands.isEmpty else { return }
        focused = false
        keyboard(false)
        commands.forEach(send)
    }
}
