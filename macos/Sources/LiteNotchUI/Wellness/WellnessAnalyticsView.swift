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
    /// Island: "All numbers", one level down.
    var allNumbers = false
    var openAll: () -> Void = {}
    var closeAll: () -> Void = {}
    @State private var metric = "decisions"

    private var selected: WellnessSeries? {
        wellness.series.first { $0.metric == metric } ?? wellness.series.first
    }

    var body: some View {
        IslandOr {
            island.detailPage(back: back)
        } attached: {
            page
        }
    }

    // MARK: Island (D2): three cards, all the numbers one level down

    /// Island: today against the user's usual, the chart, and one card with
    /// what to try and what was noticed. "All numbers" lies one level down
    /// (`allNumbers`; a swipe down or the link). The title is in the bar.
    @ViewBuilder private var island: some View {
        if wellness.series.isEmpty {
            Text(verbatim: "Your numbers are off. Turn them on in Settings \u{203A} Day \u{203A} Wellness.")
                .nfont(.body).foregroundStyle(NT.text2)
                .floatingCard()
        } else if allNumbers {
            allNumbersCard
        } else {
            VStack(spacing: ModuleGrid.gap) {
                HStack(spacing: ModuleGrid.gap) {
                    usualCard
                    if let s = selected { chartCardIsland(s) }
                }
                .frame(height: Self.topRow)
                insightsCard
            }
        }
    }

    /// Height of the top row (today vs usual, the chart).
    static let topRow: CGFloat = 118

    private func series(_ metric: String) -> WellnessSeries? {
        wellness.series.first { $0.metric == metric }
    }

    /// The average as context: "usual 6.0 h", "avg 14.2".
    private func usual(_ s: WellnessSeries, _ word: String = "usual") -> String {
        if s.metric == "mood" {
            let i = Int(s.average.rounded())
            return (1...5).contains(i) ? WellnessText.moods[i - 1] : "\u{2013}"
        }
        return word + " " + WellnessText.value(s.average, unit: s.unit)
    }

    /// One row: the name (a click charts it), the user's own average, today
    /// in bold.
    private func numberRow(_ s: WellnessSeries, name: String? = nil, context: String) -> some View {
        let on = s.metric == (selected?.metric ?? "")
        return Button {
            metric = s.metric
            if allNumbers { closeAll() }
        } label: {
            HStack(spacing: NSpace.s) {
                VText(name ?? s.label).nfont(.body).foregroundStyle(on ? NT.text1 : NT.text2).lineLimit(1)
                Spacer(minLength: NSpace.s)
                Text(verbatim: context).nfont(.caption).monospacedDigit().foregroundStyle(NT.text3).lineLimit(1)
                Text(verbatim: WellnessHomeText.today(s))
                    .nfont(.emphasis).monospacedDigit().foregroundStyle(NT.text1)
                    .lineLimit(1).fixedSize()
                    .frame(minWidth: 44, alignment: .trailing)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Chart \(s.label.lowercased())")
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private var usualCard: some View {
        let rows: [(String, String, String)] = [
            ("screen", "Screen time", "usual"), ("decisions", "Decisions", "avg"), ("breaks", "Breaks", "usual"),
        ]
        return VStack(alignment: .leading, spacing: NSpace.s) {
            CardLabel("Today vs your usual")
            HairlineRows(rows.compactMap { r in series(r.0).map { (r, $0) } }, spacing: NSpace.xs) { item in
                numberRow(item.1, name: item.0.1, context: usual(item.1, item.0.2))
            }
            Spacer(minLength: 0)
        }
        .floatingCard()
    }

    private func chartCardIsland(_ s: WellnessSeries) -> some View {
        VStack(alignment: .leading, spacing: NSpace.s) {
            HStack(alignment: .firstTextBaseline) {
                CardLabel(s.label)
                Spacer(minLength: NSpace.xs)
                Text(verbatim: "14 days").nfont(.caption).foregroundStyle(NT.text3)
            }
            WellnessChart(series: s)
        }
        .floatingCard()
        .help("Your average " + WellnessText.value(s.average, unit: s.unit))
    }

    private var insightsCard: some View {
        let tryThis = WellnessText.tryThis(wellness)
        let noticed = WellnessText.noticed(wellness)
        return VStack(alignment: .leading, spacing: NSpace.xs) {
            if tryThis == nil && noticed == nil {
                Text(verbatim: "Suggestions show once there are five days with something counted.")
                    .nfont(.caption).foregroundStyle(NT.text3)
            } else {
                HStack(alignment: .top, spacing: NSpace.xl) {
                    if let i = tryThis { insightHalf(i, label: "Try this", color: NT.accentText) }
                    if let i = noticed { insightHalf(i, label: "Noticed", color: NT.text2) }
                }
            }
            Spacer(minLength: 0)
            HStack {
                Spacer()
                Button(action: openAll) {
                    Text(verbatim: "All \(wellness.series.count) numbers \u{203A}")
                        .nfont(.captionStrong).foregroundStyle(NT.accentText)
                }
                .buttonStyle(.plain)
                .help("Every number, today and your 14-day average (or swipe down)")
                .accessibilityLabel(Text(verbatim: "All numbers"))
            }
        }
        .floatingCard()
    }

    private func insightHalf(_ i: WellnessInsight, label: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: NSpace.xxs) {
            CardLabel(label, color: color, strong: true)
            VText(i.text).nfont(.body).foregroundStyle(NT.text1)
                .lineLimit(3).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .help("\(i.why) (\(i.source))")
    }

    /// One level down: every number as one list card.
    private var allNumbersCard: some View {
        VStack(alignment: .leading, spacing: NSpace.xs) {
            HStack(alignment: .firstTextBaseline) {
                CardLabel("All numbers")
                Spacer(minLength: NSpace.xs)
                Text(verbatim: "14-day average \u{b7} today").nfont(.caption).foregroundStyle(NT.text3)
            }
            NotchScroll {
                HairlineRows(wellness.series, spacing: NSpace.xs) { s in
                    numberRow(
                        s, name: s.metric == "decisions" ? "Decisions" : nil, context: usual(s, "").trimmingCharacters(in: .whitespaces))
                }
            }
        }
        .floatingCard()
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
