import SwiftUI

/// Two weeks of the user's own numbers, in place of Home's dashboard
/// (there is no room for a sixth tab icon): a list of metrics, a bar per
/// day with a dashed line at the user's own average, and up to two
/// suggestions, each saying why and where the idea comes from. Never a
/// score or a warning colour (D6).
struct WellnessAnalyticsView: View {
    let wellness: WellnessView
    let back: () -> Void
    let send: (ShellCommand) -> Void
    @State private var metric = "screen"

    private var selected: WellnessSeries? {
        wellness.series.first { $0.metric == metric } ?? wellness.series.first
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Button(action: back) {
                    HStack(spacing: 3) {
                        Image(systemName: "chevron.left").glyph(NGlyph.small)
                        Text(verbatim: "Home").nfont(.caption)
                    }
                    .foregroundStyle(NT.accentText)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(verbatim: "Back to Home"))
                Text(verbatim: "Your numbers, last 14 days").nfont(.title).foregroundStyle(NT.text1)
                Spacer(minLength: 4)
                CopyForNotionButton(send: send)
            }
            if wellness.series.isEmpty {
                Text(verbatim: "Your numbers are off. Turn them on in Settings \u{203A} Day \u{203A} Wellness.")
                    .nfont(.body).foregroundStyle(NT.text2)
                Spacer(minLength: 0)
            } else {
                HStack(alignment: .top, spacing: 12) {
                    NotchScroll { metrics }
                        .frame(width: 170)
                    VStack(alignment: .leading, spacing: 8) {
                        if let s = selected { WellnessChart(series: s).frame(height: 74) }
                        NotchScroll { suggestions }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var metrics: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(wellness.series, id: \.metric) { s in
                let on = s.metric == (selected?.metric ?? "")
                Button {
                    metric = s.metric
                } label: {
                    HStack {
                        VText(s.label).nfont(on ? .emphasis : .body).foregroundStyle(on ? NT.text1 : NT.text2)
                            .lineLimit(1)
                        Spacer(minLength: 4)
                        Text(verbatim: WellnessText.value(s.average, unit: s.unit))
                            .nfont(.caption).monospacedDigit().foregroundStyle(NT.text3).lineLimit(1).fixedSize()
                    }
                    .padding(.horizontal, 6).frame(height: 22)
                    .background(
                        on ? NT.fillHi : Color.clear,
                        in: RoundedRectangle(cornerRadius: NT.radiusControl, style: .continuous)
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }

    @ViewBuilder private var suggestions: some View {
        let shown = Array(wellness.insights.prefix(2))
        VStack(alignment: .leading, spacing: 6) {
            if shown.isEmpty {
                Text(verbatim: "Suggestions show once there are five days with something counted.")
                    .nfont(.caption).foregroundStyle(NT.text3)
                    .fixedSize(horizontal: false, vertical: true)
            }
            ForEach(shown, id: \.id) { i in
                VStack(alignment: .leading, spacing: 2) {
                    VText(i.text).nfont(.body).foregroundStyle(NT.text1)
                        .fixedSize(horizontal: false, vertical: true)
                    VText("Why: \(i.why) (\(i.source))").nfont(.caption).foregroundStyle(NT.text3)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(NT.fill, in: RoundedRectangle(cornerRadius: NT.radiusControl, style: .continuous))
            }
        }
    }
}

/// Fourteen bars, oldest left, today in the accent, with a dashed line at
/// the user's own average. Still: drawn once per view model.
struct WellnessChart: View {
    let series: WellnessSeries

    /// The top of the scale: the highest bar or the average, never 0.
    static func top(_ s: WellnessSeries) -> Double {
        max(1, Double(s.values.max() ?? 0), s.average)
    }

    var body: some View {
        let top = Self.top(series)
        Canvas { ctx, box in
            let n = max(series.values.count, 1)
            let gap: CGFloat = 3
            let w = (box.width - gap * CGFloat(n - 1)) / CGFloat(n)
            for (i, v) in series.values.enumerated() {
                let h = max(v > 0 ? 2 : 0, box.height * CGFloat(Double(v) / top))
                let r = CGRect(x: CGFloat(i) * (w + gap), y: box.height - h, width: w, height: h)
                let fill = i == n - 1 ? NT.accent : NT.text3
                ctx.fill(Path(roundedRect: r, cornerRadius: 2), with: .color(fill))
            }
            let y = box.height * (1 - CGFloat(series.average / top))
            var line = Path()
            line.move(to: CGPoint(x: 0, y: y))
            line.addLine(to: CGPoint(x: box.width, y: y))
            ctx.stroke(line, with: .color(NT.text1), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
        }
        .accessibilityElement()
        .accessibilityLabel(
            Text(
                verbatim:
                    "\(series.label): your average is \(WellnessText.value(series.average, unit: series.unit))"
            ))
    }
}
