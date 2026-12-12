import SwiftUI

/// Which gauges Home's big card shows (pick two of Water, Stretch and
/// Wander), then wander on or off. Shown in Settings › Wellness; its rows
/// join the parent's stack. `body.show` is the same setting as before,
/// only drawn as chips.
struct WanderSettings: View {
    @Binding var config: BodyConfig

    enum HomeGauge: CaseIterable {
        case water, stretch, wander
        var title: String {
            switch self {
            case .water: return "Water"
            case .stretch: return "Stretch"
            case .wander: return "Wander"
            }
        }
    }

    var body: some View {
        let choices = Self.choices(config)
        if choices.count >= 2 {
            row("Show on Home", caption: "Pick two. Wander is the new blank-time gauge.") {
                HStack(spacing: NSpace.xs) {
                    ForEach(HomeGauge.allCases, id: \.self) { g in chip(g, choices) }
                }
            }
        }
        row("Wander", caption: "Runs down at the Mac, fills while you\u{2019}re away. Nothing to tap: only time off-screen counts.") {
            NotchToggle(isOn: $config.wander, label: "Wander")
        }
    }

    private func chip(_ g: HomeGauge, _ choices: [BodyShow]) -> some View {
        let on = Self.gauges(config.show).contains(g)
        let next = Self.tap(g, show: config.show, choices: choices)
        return TextPill(
            title: g.title, tint: on ? NT.onAccent : NT.text1, background: on ? NT.accent : NT.fill,
            height: NControl.small, weight: .semibold
        ) {
            if let next { config.show = next }
        }
        .disabled(next == nil)
        .opacity(next == nil && !on ? NT.disabledOpacity : 1)
        .accessibilityAddTraits(on ? .isSelected : [])
        .help(on ? "Shown on Home" : "Show \(g.title.lowercased()) on Home")
    }

    /// What Home can be set to show: with wander on, the pairs whose
    /// gauges are both on; with it off, water alone or water and stretch.
    static func choices(_ c: BodyConfig) -> [BodyShow] {
        if let pairs = options(c) { return pairs }
        if c.wander { return [] }
        return c.waterMins > 0 && c.stretchMins > 0 ? [.water, .both] : []
    }

    static func gauges(_ s: BodyShow) -> Set<HomeGauge> {
        switch s {
        case .water: return [.water]
        case .both: return [.water, .stretch]
        case .waterWander: return [.water, .wander]
        case .stretchWander: return [.stretch, .wander]
        }
    }

    /// The choice a tap on `g` makes: a shown gauge gives way to the one
    /// left out; one left out joins, keeping the most of what was shown.
    /// Nil when no choice fits.
    static func tap(_ g: HomeGauge, show: BodyShow, choices: [BodyShow]) -> BodyShow? {
        let now = gauges(show)
        if now.contains(g) {
            return choices.first { !gauges($0).contains(g) }
        }
        return choices.filter { gauges($0).contains(g) }
            .max { gauges($0).intersection(now).count < gauges($1).intersection(now).count }
    }

    /// With wander on, the pairs whose gauges are both on; nil when off or
    /// fewer than two (one or two gauges on: the card shows them all).
    static func options(_ c: BodyConfig) -> [BodyShow]? {
        guard c.wander else { return nil }
        let (w, s) = (c.waterMins > 0, c.stretchMins > 0)
        let pairs = [(BodyShow.both, w && s), (.waterWander, w), (.stretchWander, s)]
            .filter(\.1).map(\.0)
        return pairs.count >= 2 ? pairs : nil
    }

    static func title(_ s: BodyShow) -> String {
        switch s {
        case .water: return "Water"
        case .both: return "Water + stretch"
        case .waterWander: return "Water + wander"
        case .stretchWander: return "Stretch + wander"
        }
    }

    /// The same row as the rest of Settings.
    private func row<C: View>(_ title: String, caption: String, @ViewBuilder _ control: () -> C) -> some View {
        HStack(alignment: .center, spacing: NSpace.m) {
            VStack(alignment: .leading, spacing: NSpace.xxs) {
                Text(verbatim: title).nfont(.body).foregroundStyle(NT.text1).lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                if !caption.isEmpty {
                    Text(verbatim: caption).nfont(.caption).foregroundStyle(NT.text3)
                        .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 4)
            control()
        }
        .frame(minHeight: 22)
    }
}
