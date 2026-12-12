import SwiftUI

/// The week on Home's big card (mockup v2): per day the plant, the mood as
/// a face, the decisions made in the notch, the screen hours and the
/// weekday, today in bright text. What it noticed and one thing to try sit
/// beside it (`NoticedCard`, `TryThisCard`). No streak, no score.
struct WeekCard: View {
    let wellness: WellnessView
    let nowMs: Int
    /// Island's half card: no legend column; one line under the days says
    /// what the rows are.
    @Environment(\.floatingCards) private var floating

    var body: some View {
        Card(padding: NSpace.l, expand: true) {
            VStack(alignment: .leading, spacing: NSpace.s) {
                CardLabel("This week \u{b7} garden")
                Spacer(minLength: 0)
                grid
                Spacer(minLength: 0)
                if floating {
                    legend("Rows: mood \u{b7} decisions \u{b7} screen")
                }
            }
            .padding(.trailing, floating ? 0 : NSpace.l)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: "Week: plant, mood, decisions and screen hours per day"))
    }

    private var grid: some View {
        HStack(alignment: .top, spacing: floating ? NSpace.xxs : NSpace.xs) {
            if !floating {
                VStack(alignment: .trailing, spacing: NSpace.xs) {
                    Color.clear.frame(width: 1, height: 32)
                    legend("mood").frame(height: 16)
                    legend("decisions").frame(height: 15)
                    legend("screen").frame(height: 13)
                }
            }
            ForEach(Array(wellness.week.enumerated()), id: \.offset) { i, d in
                let isToday = i == wellness.week.count - 1
                let screen = isToday ? WellnessText.screenMs(wellness.today, nowMs: nowMs) : d.screenMs
                let empty = d.mood == nil && d.decisions == 0 && screen == 0
                VStack(spacing: NSpace.xs) {
                    PlantIcon(stage: d.plantStage, size: 32, color: isToday ? NT.grow : NT.grow.opacity(0.7))
                    Group {
                        if let m = d.mood {
                            MoodFace(value: m, size: 16)
                        } else {
                            Color.clear
                        }
                    }
                    .frame(width: 16, height: 16)
                    Text(verbatim: empty ? "\u{2013}" : "\(d.decisions)")
                        .font(NType.emphasis.font).monospacedDigit()
                        .foregroundStyle(empty ? NT.text3 : NT.text1)
                        .frame(height: 15)
                    Text(verbatim: screen == 0 ? "\u{2013}" : WellnessText.duration(screen).replacingOccurrences(of: " ", with: ""))
                        .nfont(.caption).monospacedDigit().foregroundStyle(NT.text3)
                        .lineLimit(1).minimumScaleFactor(0.7)
                        .frame(height: 13)
                    Text(verbatim: WellnessText.weekdayShort(d.dayMs))
                        .nfont(.caption).foregroundStyle(isToday ? NT.text1 : NT.text3)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity)
            }
        }
    }

    private func legend(_ s: String) -> some View {
        Text(verbatim: s).nfont(.caption).foregroundStyle(NT.text3).lineLimit(1).fixedSize()
    }
}
