import SwiftUI

/// One usage-limit window in the closed notch: a ring that fills with the
/// share used, then the percentage. It changes only when a new reading
/// arrives, so it costs nothing between readings.
struct UsageGauge: View {
    let gauge: LimitGauge

    private var fraction: Double { min(max(gauge.usedPct / 100, 0), 1) }
    /// Red from 90 %, when work is about to stop.
    private var tint: Color { gauge.usedPct >= 90 ? NT.deny : NT.accentText }

    var body: some View {
        HStack(spacing: 4) {
            ZStack {
                Circle().stroke(NT.text3.opacity(0.45), lineWidth: 2.2)
                Circle().trim(from: 0, to: fraction)
                    .stroke(tint, style: StrokeStyle(lineWidth: 2.2, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
            .frame(width: 12, height: 12)
            Text(verbatim: "\(Int(gauge.usedPct.rounded()))%")
                .font(.system(size: 12, weight: .semibold).monospacedDigit())
                .foregroundStyle(NT.text1)
                .lineLimit(1)
                .fixedSize()
        }
        .accessibilityLabel(Text(verbatim: "\(gauge.label) \(Int(gauge.usedPct.rounded())) percent used"))
    }
}
