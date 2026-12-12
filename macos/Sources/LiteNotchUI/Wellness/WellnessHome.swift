import SwiftUI

/// The wide wellness pages of Home (v2 mockups): a big card on the left
/// and two cards on the right, in place of the timer, agents and inbox
/// list. That list stays on the other pages (now playing, the gauges).
enum WellnessLayout {
    /// The big card's width on a wellness page, nil on the others.
    /// The mockups' 372 pt (392 for the evening) of 600, scaled to the
    /// panel's 552.
    static func wideCard(_ shown: HomeCardShown, _ vm: ViewModel) -> CGFloat? {
        guard let w = vm.wellness else { return nil }
        switch shown {
        case .reflect where w.today.bookend == .evening: return 360
        case .reflect, .week: return 342
        case .day where vm.day != nil: return 342
        default: return nil
        }
    }
}

/// The eyebrow: a capitals label above a floating card's content, as in
/// the mockups; the one place capitals and letter spacing are allowed
/// (DESIGN.md, Text).
struct CardLabel: View {
    let text: String
    var color: Color = NT.text2
    var strong = false

    init(_ text: String, color: Color = NT.text2, strong: Bool = false) {
        self.text = text
        self.color = color
        self.strong = strong
    }

    var body: some View {
        Text(verbatim: text.uppercased())
            .nfont(strong ? .captionStrong : .caption)
            .tracking(NType.eyebrowTracking)
            .foregroundStyle(color)
            .lineLimit(1)
    }
}

/// Pure text for the wide pages, so it can be tested.
public enum WellnessHomeText {
    /// "9 approvals · 3 answers · 2 plans".
    public static func decisionParts(_ d: WellnessDecisions) -> String {
        [
            WellnessText.plural(d.allow + d.deny + d.pass, "approval"),
            WellnessText.plural(d.answers, "answer"),
            WellnessText.plural(d.plans, "plan"),
        ].joined(separator: " \u{b7} ")
    }

    /// The user's own average for a metric, if the numbers are on.
    public static func average(_ w: WellnessView, _ metric: String) -> Double? {
        w.series.first { $0.metric == metric }.map(\.average)
    }

    /// "avg 18", rounded.
    public static func avg(_ v: Double) -> String { "avg \(Int(v.rounded()))" }

    /// A decision-heavy day: over 1.3 × the user's own average, the rule the
    /// core uses to lean the next morning's prompt towards rest.
    public static func busyDecisions(_ w: WellnessView) -> Bool {
        guard let a = average(w, "decisions"), a > 0 else { return false }
        return Double(w.today.decisionsTotal) > a * 1.3
    }

    /// The closing line under "Today, plainly".
    public static func plainlyNote(_ w: WellnessView) -> String {
        busyDecisions(w)
            ? "Busy decision day. Tomorrow\u{2019}s prompt will lean toward rest."
            : "Facts go to the diary with your review."
    }

    /// "watered 3 times", "not watered yet".
    public static func watered(_ n: Int) -> String {
        switch n {
        case 0: return "not watered yet"
        case 1: return "watered once"
        default: return "watered \(n) times"
        }
    }

    /// "GOOD MORNING · SAT 5 DEC" (upper-cased by the label).
    public static func morningLabel(dayMs: Int, calendar: Calendar = .current, locale: Locale = .current) -> String {
        let d = Date(timeIntervalSince1970: TimeInterval(dayMs) / 1000)
        let style = Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone)
        return "Good morning \u{b7} " + d.formatted(style.weekday(.abbreviated).day().month(.abbreviated))
    }

    /// "10:00", minutes after midnight as the office hours are set.
    public static func clock(_ minutes: Int) -> String {
        let m = min(max(minutes, 0), 24 * 60)
        return String(format: "%02d:%02d", m / 60, m % 60)
    }

    /// "10:00 – 18:00", the office hours as set.
    public static func hours(_ c: DayConfig) -> String {
        "\(clock(c.startMin)) \u{2013} \(clock(c.endMin))"
    }

    /// A metric's value today, as the analytics list shows it.
    public static func today(_ s: WellnessSeries) -> String {
        guard let v = s.values.last else { return "\u{2013}" }
        if s.metric == "mood" {
            return (1...5).contains(v) ? WellnessText.moods[v - 1] : "\u{2013}"
        }
        return WellnessText.value(Double(v), unit: s.unit)
    }

    /// The label of a suggestion card: what it is about.
    public static func topic(_ i: WellnessInsight) -> String {
        switch i.id {
        case "long_sitting": return "Body"
        case "decision_heavy": return "Decisions"
        default: return i.kind == .noticed ? "Noticed" : "Try this"
        }
    }
}

// MARK: Day

/// Day progress with today's plant and the morning's intention.
struct WellnessDayCard: View {
    let day: DayView
    let config: DayConfig
    let today: WellnessToday
    /// Island: the intention is a strip of its own under the grid.
    @Environment(\.floatingCards) private var floating

    var body: some View {
        EverySecond(interval: 60) { now in
            let p = Format.dayPercent(startMs: day.startMs, endMs: day.endMs, nowMs: now)
            Card(padding: NSpace.l, expand: true) {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: NSpace.xxs) {
                            Text(verbatim: WellnessHomeText.hours(config)).nfont(.caption).foregroundStyle(NT.text2)
                            Text(verbatim: Format.dayProgress(p))
                                .nfont(.heroSmall)
                                .foregroundStyle(NT.text1).lineLimit(1)
                            Text(verbatim: "Today\u{2019}s plant \u{b7} " + WellnessHomeText.watered(today.waterings))
                                .nfont(.caption).foregroundStyle(NT.text2).lineLimit(1)
                        }
                        Spacer(minLength: NSpace.m)
                        PlantIcon(stage: today.plantStage, size: 64)
                    }
                    Spacer(minLength: NSpace.m)
                    if !floating && (today.intention != nil || today.moodAm != nil) {
                        Hairline()
                        VStack(alignment: .leading, spacing: NSpace.xxs) {
                            CardLabel(intentionLabel, color: NT.accentText, strong: true)
                            if let i = today.intention {
                                VText(i).nfont(.body).foregroundStyle(NT.text1)
                                    .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .padding(.top, NSpace.m)
                    }
                }
                .padding(.trailing, NSpace.l)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }
    }

    private var intentionLabel: String { Self.intentionLabel(today) }

    static func intentionLabel(_ today: WellnessToday) -> String {
        let mood = today.moodAm.flatMap { (1...5).contains($0) ? WellnessText.moods[$0 - 1] : nil }
        switch (today.intention, mood) {
        case (_?, let m?): return "Today\u{2019}s intention \u{b7} feeling \(m)"
        case (nil, let m?): return "This morning \u{b7} feeling \(m)"
        default: return "Today\u{2019}s intention"
        }
    }
}

/// Water and stretch as two thin bars, in their own colours.
struct GaugeBarsCard: View {
    let gauges: BodyView
    var note: String? = nil

    var body: some View {
        EverySecond(interval: 60) { now in
            Card(padding: NSpace.l) {
                VStack(alignment: .leading, spacing: NSpace.m) {
                    if let w = gauges.water { bar("Water", w, .systemBlue, now) }
                    if let s = gauges.stretch { bar("Stretch", s, .systemOrange, now) }
                    if let note {
                        Text(verbatim: note).nfont(.caption).foregroundStyle(NT.text3).lineLimit(1)
                    }
                }
            }
        }
    }

    private func bar(_ name: String, _ g: GaugeView, _ color: NSColor, _ now: Int) -> some View {
        let pct = BodyMath.percent(g, nowMs: now)
        return VStack(spacing: NSpace.xs) {
            HStack {
                Text(verbatim: name)
                Spacer()
                Text(verbatim: "\(pct)%").monospacedDigit()
            }
            .nfont(.caption).foregroundStyle(NT.text2)
            GeometryReader { box in
                ZStack(alignment: .leading) {
                    Capsule().fill(NT.fillHi)
                    Capsule().fill(Color(nsColor: color))
                        .frame(width: box.size.width * CGFloat(min(max(pct, 0), 100)) / 100)
                }
            }
            .frame(height: 6)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(name) \(pct)%"))
    }
}

/// Decisions made in the notch today, against the user's own average.
struct DecisionsCard: View {
    let wellness: WellnessView
    /// Island: three facts only; app switches are in the numbers.
    @Environment(\.floatingCards) private var floating

    var body: some View {
        let t = wellness.today
        Card(padding: NSpace.l, expand: true) {
            VStack(alignment: .leading, spacing: NSpace.xs) {
                HStack(alignment: .firstTextBaseline) {
                    CardLabel("Decisions today")
                    Spacer(minLength: NSpace.xs)
                    if let a = WellnessHomeText.average(wellness, "decisions") {
                        Text(verbatim: WellnessHomeText.avg(a)).nfont(.caption).foregroundStyle(NT.text3)
                    }
                }
                Text(verbatim: "\(t.decisionsTotal)")
                    .font(NType.display.font)
                    .foregroundStyle(NT.text1)
                Text(verbatim: WellnessHomeText.decisionParts(t.decisions))
                    .nfont(.caption).foregroundStyle(NT.text2).lineLimit(1).minimumScaleFactor(0.8)
                if !floating {
                    Text(verbatim: WellnessText.plural(t.appSwitches, "app switch", "app switches"))
                        .nfont(.caption).foregroundStyle(NT.text2).lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .help("Allow, Deny, Pass, answers and plans you chose in the notch")
    }
}

/// Before the day starts: how far off it is and today's plant.
struct DayStartCard: View {
    let day: DayView?
    let config: DayConfig
    let today: WellnessToday

    var body: some View {
        EverySecond(interval: 60) { now in
            Card(padding: NSpace.l) {
                VStack(alignment: .leading, spacing: NSpace.xxs) {
                    if let d = day {
                        let p = Format.dayPercent(startMs: d.startMs, endMs: d.endMs, nowMs: now)
                        Text(verbatim: p < 0 ? "Day starts \(WellnessHomeText.clock(config.startMin))" : WellnessHomeText.hours(config))
                            .nfont(.caption).foregroundStyle(NT.text2)
                        Text(verbatim: Format.dayProgress(p))
                            .font(NType.display.font)
                            .foregroundStyle(NT.text1)
                    }
                    HStack(spacing: NSpace.s) {
                        PlantIcon(stage: today.plantStage, size: 14)
                        Text(verbatim: PlantIcon.growth(today.plantStage).name + " \u{b7} " + WellnessHomeText.watered(today.waterings))
                            .nfont(.caption).foregroundStyle(NT.text3).lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}

// MARK: Evening

/// "Today, plainly": the day in facts, as a table.
struct PlainlyCard: View {
    let wellness: WellnessView
    let nowMs: Int

    var body: some View {
        let t = wellness.today
        let avg = WellnessHomeText.average(wellness, "decisions")
        Card(padding: NSpace.l, expand: true) {
            VStack(alignment: .leading, spacing: NSpace.xs) {
                CardLabel("Today, plainly")
                row("Screen time", WellnessText.duration(WellnessText.screenMs(t, nowMs: nowMs)))
                row("Longest stretch", WellnessText.duration(t.longestStretchMs))
                row("Breaks taken", "\(t.breaks)")
                row("Decisions", avg.map { "\(t.decisionsTotal) \u{b7} " + WellnessHomeText.avg($0) } ?? "\(t.decisionsTotal)")
                row("App switches", "\(t.appSwitches)")
                row("Plant", WellnessHomeText.watered(t.waterings))
                Spacer(minLength: NSpace.xxs)
                Text(verbatim: WellnessHomeText.plainlyNote(wellness))
                    .nfont(.caption).foregroundStyle(NT.text3)
                    .lineLimit(3).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
    }

    private func row(_ name: String, _ value: String) -> some View {
        HStack {
            Text(verbatim: name).foregroundStyle(NT.text2)
            Spacer(minLength: NSpace.s)
            Text(verbatim: value).monospacedDigit().foregroundStyle(NT.text1)
        }
        .nfont(.caption).lineLimit(1)
    }
}

/// Island: the morning's intention as a strip under the grid.
struct IntentionStrip: View {
    let today: WellnessToday

    var body: some View {
        HStack(spacing: NSpace.l) {
            CardLabel(WellnessDayCard.intentionLabel(today), color: NT.accentText, strong: true)
                .fixedSize()
            if let i = today.intention {
                VText(i).nfont(.body).foregroundStyle(NT.text1).lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, NSpace.xl)
        .frame(height: 36)
        .module(radius: ModuleGrid.rowRadius)
    }
}

/// Island: "Today, plainly" as three small cards of at most three facts:
/// the screen, decisions, the plant.
struct PlainlyCards: View {
    let wellness: WellnessView
    let nowMs: Int

    var body: some View {
        let t = wellness.today
        let avg = WellnessHomeText.average(wellness, "decisions")
        VStack(spacing: ModuleGrid.gap) {
            card("Screen") {
                row("Screen time", WellnessText.duration(WellnessText.screenMs(t, nowMs: nowMs)))
                row("Longest stretch", WellnessText.duration(t.longestStretchMs))
                row("Breaks taken", "\(t.breaks)")
            }
            card("Decisions") {
                row("Decisions", avg.map { "\(t.decisionsTotal) \u{b7} " + WellnessHomeText.avg($0) } ?? "\(t.decisionsTotal)")
                row("App switches", "\(t.appSwitches)")
            }
            card("Plant") {
                HStack(spacing: NSpace.s) {
                    PlantIcon(stage: t.plantStage, size: 14)
                    Text(verbatim: WellnessHomeText.watered(t.waterings)).nfont(.caption).foregroundStyle(NT.text1)
                }
                Text(verbatim: WellnessHomeText.plainlyNote(wellness))
                    .nfont(.caption).foregroundStyle(NT.text3).lineLimit(1)
            }
        }
    }

    private func card<C: View>(_ label: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: NSpace.xxs) {
            CardLabel(label)
            content()
        }
        .padding(.horizontal, NSpace.l)
        .padding(.vertical, NSpace.s)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .module()
    }

    private func row(_ name: String, _ value: String) -> some View {
        HStack {
            Text(verbatim: name).foregroundStyle(NT.text2)
            Spacer(minLength: 6)
            Text(verbatim: value).monospacedDigit().foregroundStyle(NT.text1)
        }
        .nfont(.caption).lineLimit(1)
    }
}

// MARK: Week

/// One line of what the week shows, in its own card.
struct NoticedCard: View {
    let insight: WellnessInsight?

    var body: some View {
        Card(padding: NSpace.l) {
            VStack(alignment: .leading, spacing: NSpace.xs) {
                IslandOr {
                    CardLabel("Noticed")
                } attached: {
                    Text(verbatim: "Noticed").nfont(.caption).foregroundStyle(NT.text2)
                }
                VText(insight?.text ?? "Nothing stands out yet. Patterns show after five days.")
                    .nfont(.body).foregroundStyle(insight == nil ? NT.text3 : NT.text1)
                    .lineLimit(4).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// One thing to try this week, and the way to the numbers.
struct TryThisCard: View {
    let insight: WellnessInsight?
    let openNumbers: () -> Void

    var body: some View {
        Card(padding: NSpace.l, expand: true) {
            VStack(alignment: .leading, spacing: NSpace.s) {
                CardLabel("Try this week", color: NT.accentText, strong: true)
                VText(insight?.text ?? "Keep going as you are.")
                    .nfont(.body).foregroundStyle(NT.text1)
                    .lineLimit(4).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Button(action: openNumbers) {
                    Text(verbatim: "Open wellness analytics \u{203A}")
                        .nfont(.captionStrong)
                        .foregroundStyle(NT.accentText)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(verbatim: "Open wellness analytics"))
            }
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
    }
}
