import SwiftUI

/// The week on Home's big card: a plant per day, the mood, the decisions
/// made in the notch and the screen hours; one thing noticed, one thing to
/// try, and a link to the two-week numbers. No streak, no score.
struct WeekCard: View {
    let wellness: WellnessView
    let nowMs: Int
    let openNumbers: () -> Void

    var body: some View {
        Card(padding: 10, expand: true) {
            NotchScroll {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        Text(verbatim: "Your week").nfont(.emphasis).foregroundStyle(NT.text1)
                        Spacer(minLength: 4)
                        PlantIcon(stage: wellness.today.plantStage, size: 16)
                    }
                    grid
                    if let n = WellnessText.noticed(wellness) {
                        line("Noticed", n.text)
                    }
                    if let t = WellnessText.tryThis(wellness) {
                        line("Try this week", t.text)
                    }
                    Button(action: openNumbers) {
                        Text(verbatim: "Your numbers \u{203A}").nfont(.caption).foregroundStyle(NT.accentText)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(verbatim: "Open your numbers"))
                }
            }
        }
    }

    private var grid: some View {
        HStack(alignment: .top, spacing: 2) {
            VStack(alignment: .leading, spacing: 3) {
                legend("")
                legend("").frame(height: 14)
                legend("Mood")
                legend("Decided")
                legend("Screen")
            }
            ForEach(Array(wellness.week.enumerated()), id: \.offset) { i, d in
                let isToday = i == wellness.week.count - 1
                let screen = isToday ? WellnessText.screenMs(wellness.today, nowMs: nowMs) : d.screenMs
                VStack(spacing: 3) {
                    Text(verbatim: WellnessText.weekday(d.dayMs))
                        .nfont(isToday ? .captionStrong : .caption)
                        .foregroundStyle(isToday ? NT.text1 : NT.text3)
                    PlantIcon(stage: d.plantStage, size: 14, color: d.plantStage == 0 ? NT.text3 : NT.grow)
                    cell(d.mood.map(String.init) ?? "\u{2013}")
                    cell("\(d.decisions)")
                    cell(screen == 0 ? "\u{2013}" : WellnessText.duration(screen).replacingOccurrences(of: " ", with: ""))
                }
                .frame(maxWidth: .infinity)
            }
        }
    }

    private func legend(_ s: String) -> some View {
        Text(verbatim: s).font(.system(size: 9.5)).foregroundStyle(NT.text3).lineLimit(1).fixedSize()
    }

    private func cell(_ s: String) -> some View {
        Text(verbatim: s).font(.system(size: 9.5)).monospacedDigit().foregroundStyle(NT.text2)
            .lineLimit(1).minimumScaleFactor(0.7)
    }

    private func line(_ title: String, _ text: String) -> some View {
        (Text(verbatim: title + ": ").font(NType.captionStrong.font).foregroundColor(NT.text2)
            + Text(verbatim: text).font(NType.caption.font).foregroundColor(NT.text2))
            .lineLimit(3).fixedSize(horizontal: false, vertical: true)
    }
}
