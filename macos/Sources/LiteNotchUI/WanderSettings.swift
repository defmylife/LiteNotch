import SwiftUI

/// Wander on or off, and which two gauges Home's big card shows while it
/// is on. One block with one call site (Settings › Day today), so it can
/// move to a Wellness menu later by moving that call. Its rows join the
/// parent's stack. With wander off, Day's own "Show" row is as before.
struct WanderSettings: View {
    @Binding var config: BodyConfig

    var body: some View {
        row("Wander", caption: "Runs down at the Mac, fills while you\u{2019}re away. Nothing to tap: only time off-screen counts.") {
            NotchToggle(isOn: $config.wander, label: "Wander")
        }
        if let options = Self.options(config) {
            // Title above, choices below (as Eye break): three pairs do not
            // fit beside a title.
            VStack(alignment: .leading, spacing: NSpace.xs) {
                VStack(alignment: .leading, spacing: NSpace.xxs) {
                    Text(verbatim: "Home shows").nfont(.body).foregroundStyle(NT.text1)
                    Text(verbatim: "Two gauges at most.").nfont(.caption).foregroundStyle(NT.text3)
                }
                SegmentedPill(
                    options: options.map { ($0, Self.title($0)) },
                    selection: $config.show, label: "Home shows", height: NControl.small)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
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
