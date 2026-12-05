import SwiftUI

/// Today's plant, by the core's stage (0 a seed … 4 in flower), drawn with
/// the same strokes as day progress's growing tree. It never withers.
struct PlantIcon: View {
    let stage: Int
    var size: CGFloat = 16
    var color: Color = NT.grow

    static func growth(_ stage: Int) -> GrowthStage {
        GrowthStage(rawValue: min(max(stage, 0), GrowthStage.allCases.count - 1)) ?? .seed
    }

    var body: some View {
        GrowthIcon(stage: Self.growth(stage), size: size, color: color)
            .accessibilityElement()
            .accessibilityLabel(Text(verbatim: Self.growth(stage).name))
    }
}

/// One mood face: a round outline, two eyes and a mouth from a frown (1)
/// to a smile (5). The selected face is filled with the accent.
struct MoodFace: View {
    let value: Int
    var selected = false
    var size: CGFloat = 24

    /// How far the mouth bends, −1 (frown) to 1 (smile).
    static func curve(_ value: Int) -> CGFloat { CGFloat(min(max(value, 1), 5) - 3) / 2 }

    var body: some View {
        Canvas { ctx, box in
            let r = min(box.width, box.height) / 2 - 1
            let c = CGPoint(x: box.width / 2, y: box.height / 2)
            let ink = selected ? NT.accentText : NT.text2
            let circle = Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r))
            if selected { ctx.fill(circle, with: .color(NT.accent.opacity(0.2))) }
            ctx.stroke(circle, with: .color(ink), lineWidth: 1.2)
            for dx in [-0.35, 0.35] {
                let e = CGRect(x: c.x + dx * r - r * 0.09, y: c.y - r * 0.28, width: r * 0.18, height: r * 0.18)
                ctx.fill(Path(ellipseIn: e), with: .color(ink))
            }
            let y = c.y + r * 0.32
            let bend = Self.curve(value) * r * 0.32
            var mouth = Path()
            mouth.move(to: CGPoint(x: c.x - r * 0.4, y: y - bend / 2))
            mouth.addQuadCurve(to: CGPoint(x: c.x + r * 0.4, y: y - bend / 2), control: CGPoint(x: c.x, y: y + bend))
            ctx.stroke(mouth, with: .color(ink), style: StrokeStyle(lineWidth: 1.2, lineCap: .round))
        }
        .frame(width: size, height: size)
    }
}

/// Five faces in a row; a click chooses one.
struct MoodPicker: View {
    let selected: Int?
    var size: CGFloat = 26
    var spacing: CGFloat = 6
    let pick: (Int) -> Void

    var body: some View {
        HStack(spacing: spacing) {
            ForEach(1...5, id: \.self) { v in
                Button {
                    pick(v)
                } label: {
                    MoodFace(value: v, selected: selected == v, size: size)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .help(WellnessText.moods[v - 1])
                .accessibilityLabel(Text(verbatim: "Mood \(v) of 5, \(WellnessText.moods[v - 1])"))
                .accessibilityAddTraits(selected == v ? .isSelected : [])
            }
        }
    }
}
