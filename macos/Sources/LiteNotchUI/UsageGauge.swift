import SwiftUI

/// One usage-limit window in the closed notch, drawn as a ring with the
/// percentage or as a bar (`settings.agent.gauge_style`). Either carries a
/// line where the window's time has got to: at the start just after a
/// reset, at the end when it is about to reset. The share used changes
/// only with a new reading; the line moves once a minute.
struct UsageGauge: View {
    let gauge: LimitGauge
    @Environment(\.gaugeStyle) private var style

    static let barWidth: CGFloat = 44

    var body: some View {
        EverySecond(interval: 60) { now in
            let elapsed = Self.elapsed(gauge, nowMs: now)
            if style == .bar { bar(elapsed) } else { ring(elapsed) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(gauge.label) \(Int(gauge.usedPct.rounded())) percent used"))
    }

    /// How far through its window the gauge is, 0 to 1; nil when the reset
    /// time is unknown or already passed.
    static func elapsed(_ g: LimitGauge, nowMs: Int) -> Double? {
        guard let reset = g.resetsAtMs, g.windowMins > 0, reset > nowMs else { return nil }
        let window = Double(g.windowMins) * 60_000
        return min(max(1 - Double(reset - nowMs) / window, 0), 1)
    }

    private var fraction: Double { min(max(gauge.usedPct / 100, 0), 1) }

    /// The bar: green, amber from 70 %, red from 90 %, when work is about
    /// to stop. The ring keeps the accent until 90 %.
    private var barTint: Color { gauge.usedPct >= 90 ? NT.deny : gauge.usedPct >= 70 ? NT.warning : NT.grow }
    private var ringTint: Color { gauge.usedPct >= 90 ? NT.deny : NT.accentText }

    private func ring(_ elapsed: Double?) -> some View {
        HStack(spacing: 4) {
            ZStack {
                Circle().stroke(NT.text3.opacity(0.45), lineWidth: 2.2)
                Circle().trim(from: 0, to: fraction)
                    .stroke(ringTint, style: StrokeStyle(lineWidth: 2.2, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                if let elapsed {
                    Capsule().fill(NT.text1)
                        .frame(width: 1.5, height: 4.5)
                        .offset(y: -6)
                        .rotationEffect(.degrees(elapsed * 360))
                }
            }
            .frame(width: 12, height: 12)
            Text(verbatim: "\(Int(gauge.usedPct.rounded()))%")
                .font(.system(size: 12, weight: .semibold).monospacedDigit())
                .foregroundStyle(NT.text1)
                .lineLimit(1)
                .fixedSize()
        }
    }

    private func bar(_ elapsed: Double?) -> some View {
        let w = Self.barWidth
        return ZStack(alignment: .leading) {
            Capsule().fill(NT.text3.opacity(0.35))
            Capsule().fill(barTint).frame(width: max(fraction > 0 ? 7 : 0, w * fraction))
            if let elapsed {
                Capsule().fill(NT.text1)
                    .frame(width: 2, height: 11)
                    .offset(x: min(max(w * elapsed - 1, 0), w - 2))
            }
        }
        .frame(width: w, height: 7)
        .frame(height: 11)
    }
}

private struct GaugeStyleKey: EnvironmentKey {
    static let defaultValue = GaugeStyle.ring
}

extension EnvironmentValues {
    /// How the closed notch draws usage gauges (`settings.agent.gauge_style`).
    var gaugeStyle: GaugeStyle {
        get { self[GaugeStyleKey.self] }
        set { self[GaugeStyleKey.self] = newValue }
    }
}
