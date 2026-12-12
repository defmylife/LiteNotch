import SwiftUI

/// Two weeks of the user's own numbers, in place of Home's dashboard
/// (there is no room for a sixth tab icon), as in the v2 mockup: a list of
/// metrics with today's value, a bar per day with a dashed line at the
/// user's own average, and up to two suggestions side by side, each saying
/// why and where the idea comes from. Never a score.
struct WellnessAnalyticsView: View {
    let wellness: WellnessView
    let back: () -> Void
    let send: (ShellCommand) -> Void
    @State private var metric = "decisions"
    @Environment(\.floatingCards) private var floating

    private var selected: WellnessSeries? {
        wellness.series.first { $0.metric == metric } ?? wellness.series.first
    }

    var body: some View {
        if floating {
            tiles.detailPage(back: back)
        } else {
            page
        }
    }

    /// Island: one fact per small tile, four to a row; the chart across two
    /// columns and the suggestions beside it. No back button: Home peeks
    /// at the left edge (`detailPage`).
    private var tiles: some View {
        VStack(alignment: .leading, spacing: NSpace.l) {
            HStack(alignment: .firstTextBaseline, spacing: NSpace.s) {
                Text(verbatim: "Wellness analytics").nfont(.emphasis).foregroundStyle(NT.text1)
                Text(verbatim: "14 days").nfont(.caption).foregroundStyle(NT.text3)
                Spacer(minLength: 4)
                DetailHint(parent: "Home")
            }
            if wellness.series.isEmpty {
                Text(verbatim: "Your numbers are off. Turn them on in Settings \u{203A} Day \u{203A} Wellness.")
                    .nfont(.body).foregroundStyle(NT.text2)
                    .floatingCard()
            } else {
                let columns = Array(repeating: GridItem(.flexible(), spacing: NSpace.m), count: 4)
                LazyVGrid(columns: columns, spacing: NSpace.m) {
                    ForEach(wellness.series, id: \.metric) { tile($0) }
                }
                HStack(alignment: .top, spacing: NSpace.m) {
                    if let s = selected {
                        VStack(alignment: .leading, spacing: NSpace.s) {
                            HStack {
                                VText(s.label).nfont(.captionStrong).foregroundStyle(NT.text1)
                                Spacer(minLength: 4)
                                Text(verbatim: "your average " + WellnessText.value(s.average, unit: s.unit))
                                    .nfont(.caption).foregroundStyle(NT.text3)
                            }
                            .lineLimit(1)
                            WellnessChart(series: s)
                        }
                        .floatingCard(padding: NSpace.l)
                        // Two of the four columns, as the tiles above.
                        .frame(width: 2 * Self.column + NSpace.m)
                    }
                    let shown = Array(wellness.insights.prefix(2))
                    if shown.isEmpty { insightPlaceholder }
                    ForEach(shown, id: \.id) { insightCard($0) }
                }
                .frame(maxHeight: .infinity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    /// One of the four tile columns, beside Home's sliver.
    static let column = (ModuleGrid.contentWidth - 12 - NSpace.m - 3 * NSpace.m) / 4

    private func tile(_ s: WellnessSeries) -> some View {
        let on = s.metric == (selected?.metric ?? "")
        return Button {
            metric = s.metric
        } label: {
            VStack(alignment: .leading, spacing: NSpace.xxs) {
                VText(s.label).nfont(.caption).foregroundStyle(on ? NT.text1 : NT.text2).lineLimit(1)
                Text(verbatim: WellnessHomeText.today(s))
                    .nfont(.emphasis).monospacedDigit().foregroundStyle(NT.text1).lineLimit(1)
            }
            .padding(.horizontal, NSpace.l)
            .padding(.vertical, NSpace.s)
            .frame(maxWidth: .infinity, alignment: .leading)
            .module(radius: ModuleGrid.rowRadius)
            .overlay(
                RoundedRectangle(cornerRadius: ModuleGrid.rowRadius, style: .continuous)
                    .strokeBorder(on ? NT.text3 : Color.clear, lineWidth: 1)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    @ViewBuilder private var page: some View {
        if wellness.series.isEmpty {
            VStack(alignment: .leading, spacing: NSpace.m) {
                backRow
                Text(verbatim: "Your numbers are off. Turn them on in Settings \u{203A} Day \u{203A} Wellness.")
                    .nfont(.body).foregroundStyle(NT.text2)
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        } else {
            HStack(alignment: .top, spacing: NSpace.l) {
                VStack(alignment: .leading, spacing: NSpace.xs) {
                    backRow.padding(.horizontal, NSpace.xxs).padding(.bottom, NSpace.xxs)
                    metrics
                    Spacer(minLength: 0)
                }
                .frame(width: 160)
                VStack(spacing: NSpace.m) {
                    if let s = selected { chartCard(s) }
                    HStack(alignment: .top, spacing: NSpace.m) {
                        let shown = Array(wellness.insights.prefix(2))
                        if shown.isEmpty {
                            insightPlaceholder
                        }
                        ForEach(shown, id: \.id) { insightCard($0) }
                    }
                    .frame(maxHeight: .infinity)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    private var backRow: some View {
        HStack {
            Button(action: back) {
                Text(verbatim: "\u{2039} Home").nfont(.body).foregroundStyle(NT.text2)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(verbatim: "Back to Home"))
            Spacer(minLength: NSpace.xs)
            Text(verbatim: "14 days").nfont(.caption).foregroundStyle(NT.text3)
        }
    }

    private var metrics: some View {
        VStack(spacing: NSpace.xxs) {
            ForEach(wellness.series, id: \.metric) { s in
                let on = s.metric == (selected?.metric ?? "")
                Button {
                    metric = s.metric
                } label: {
                    HStack {
                        VText(s.label).nfont(.caption).foregroundStyle(on ? NT.text1 : NT.text2).lineLimit(1)
                        Spacer(minLength: NSpace.xs)
                        Text(verbatim: WellnessHomeText.today(s))
                            .font(NType.emphasis.font).monospacedDigit()
                            .foregroundStyle(NT.text1).lineLimit(1).fixedSize()
                    }
                    .padding(.horizontal, NSpace.m).frame(height: NControl.small)
                    .background(on ? NT.fillHi : NT.fill, in: RoundedRectangle(cornerRadius: NT.radiusControl, style: .continuous))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }

    private func chartCard(_ s: WellnessSeries) -> some View {
        Card(padding: NSpace.l) {
            VStack(alignment: .leading, spacing: NSpace.s) {
                HStack {
                    VText(s.label).font(NType.captionStrong.font).foregroundStyle(NT.text1)
                    Spacer(minLength: NSpace.xs)
                    Text(verbatim: "your average " + WellnessText.value(s.average, unit: s.unit))
                        .nfont(.caption).foregroundStyle(NT.text3)
                }
                .lineLimit(1)
                WellnessChart(series: s).frame(height: 62)
            }
        }
    }

    private var insightPlaceholder: some View {
        Card(padding: NSpace.l, expand: true) {
            Text(verbatim: "Suggestions show once there are five days with something counted.")
                .nfont(.caption).foregroundStyle(NT.text3)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    private func insightCard(_ i: WellnessInsight) -> some View {
        let topic = WellnessHomeText.topic(i)
        let tint: Color =
            i.id == "long_sitting" ? Color(nsColor: .systemOrange) : (i.kind == .noticed ? NT.text2 : NT.accentText)
        return Card(padding: NSpace.l, expand: true) {
            VStack(alignment: .leading, spacing: NSpace.xs) {
                CardLabel(topic, color: tint, strong: true)
                VText(i.text).nfont(.caption).foregroundStyle(NT.text1)
                    .lineLimit(3).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                VText("Why: \(i.source)").nfont(.caption).foregroundStyle(NT.text3)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .help("\(i.why) (\(i.source))")
    }
}

/// Fourteen bars, oldest left, today in the accent, days well above the
/// user's own average (over 1.3 ×) in orange, with a dashed line at that
/// average. Still: drawn once per view model.
struct WellnessChart: View {
    let series: WellnessSeries

    /// The top of the scale: the highest bar or the average, never 0.
    static func top(_ s: WellnessSeries) -> Double {
        max(1, Double(s.values.max() ?? 0), s.average)
    }

    /// Well above the user's own average, as the mockup marks it.
    static func high(_ v: Int, _ s: WellnessSeries) -> Bool {
        s.average > 0 && Double(v) > s.average * 1.3
    }

    var body: some View {
        // A little room above the highest bar, as in the mockup.
        let top = Self.top(series) * 1.1
        Canvas { ctx, box in
            let n = max(series.values.count, 1)
            let gap: CGFloat = 4
            let w = (box.width - gap * CGFloat(n - 1)) / CGFloat(n)
            for (i, v) in series.values.enumerated() {
                let h = max(2, box.height * CGFloat(Double(v) / top))
                let r = CGRect(x: CGFloat(i) * (w + gap), y: box.height - h, width: w, height: h)
                let fill =
                    i == n - 1
                    ? NT.accent : (Self.high(v, series) ? Color(nsColor: .systemOrange) : NT.text3.opacity(0.45))
                ctx.fill(Path(roundedRect: r, cornerRadius: 3), with: .color(fill))
            }
            let y = box.height * (1 - CGFloat(series.average / top))
            var line = Path()
            line.move(to: CGPoint(x: 0, y: y))
            line.addLine(to: CGPoint(x: box.width, y: y))
            ctx.stroke(line, with: .color(NT.text3), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
        }
        .accessibilityElement()
        .accessibilityLabel(
            Text(
                verbatim:
                    "\(series.label) per day, last 14 days: your average is \(WellnessText.value(series.average, unit: series.unit))"
            ))
    }
}
