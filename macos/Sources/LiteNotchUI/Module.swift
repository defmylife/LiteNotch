import SwiftUI

/// Floating cards (this fork, Sea, Dec 2026): the open panel has no
/// background of its own; every block is a card of its own, Liquid Glass
/// with Glass chosen, the solid card colour otherwise. Apple's "Adopting
/// Liquid Glass" says not to layer glass on glass, and one glass panel with
/// cards on it looked muddy, so the cards float on the desktop instead.
///
/// A card inside a card (a tab's own `Card` inside the card the tab sits
/// on) is the plain fill it always was, never a second glass.
enum ModuleGrid {
    /// Space between cards: `NSpace.l` (was 14, off the scale; a tie
    /// rounds down, as in DESIGN.md).
    static let gap: CGFloat = NSpace.l
    /// Corners of a floating card, concentric with what sits in it: a
    /// `Card` (corners `NT.radiusContainer`) `inset` in from its edge gets
    /// `radiusContainer + inset`. Was 26 for cards and 22 for a tab's,
    /// which left a tab's inner cards rounder than their surface.
    static let inset: CGFloat = NSpace.l
    static let radius: CGFloat = NT.radiusContainer + inset
    static let columns = 4
    /// The width tab content gets (see `ExpandedView`).
    static let contentWidth = NotchGeometry.expandedSize.width - 2 * (NotchGeometry.expandedEar + 14)

    /// Corners of a slim card in a list (a clip, a notification).
    static let rowRadius: CGFloat = 18
    /// Inside padding of a floating card: its `inset`, so corners stay
    /// concentric.
    static let pad: CGFloat = inset
    /// Height a tab's content gets below the tab bar (280 − 32 − 8 − 20).
    static let contentHeight: CGFloat = 220
    /// One of three equal columns (the Usage page, the session cards).
    static let third = (contentWidth - 2 * gap) / 3
    /// Height of `rows` equal rows in `height`, `gap` apart.
    static func rowHeight(_ rows: Int, in height: CGFloat = contentHeight) -> CGFloat {
        (height - CGFloat(rows - 1) * gap) / CGFloat(rows)
    }

    /// The width of `span` of the four columns.
    static func width(_ span: Int, in width: CGFloat = contentWidth) -> CGFloat {
        let column = (width - CGFloat(columns - 1) * gap) / CGFloat(columns)
        return column * CGFloat(span) + gap * CGFloat(span - 1)
    }
}

private struct PanelGlassKey: EnvironmentKey { static let defaultValue = false }
private struct InModuleKey: EnvironmentKey { static let defaultValue = false }
private struct FloatingCardsKey: EnvironmentKey { static let defaultValue = false }
private struct MenuInBarKey: EnvironmentKey { static let defaultValue = false }

extension EnvironmentValues {
    /// The open panel draws its cards as Liquid Glass (Glass chosen and
    /// drawable, no approval waiting). Never in snapshots.
    var panelGlass: Bool {
        get { self[PanelGlassKey.self] }
        set { self[PanelGlassKey.self] = newValue }
    }
    /// The open panel lays its blocks out as floating cards: the Island
    /// style only. Attached (and every test that hosts a tab on its own)
    /// keeps the one panel with one card, pixel for pixel (Sea, 2026-12-11).
    var floatingCards: Bool {
        get { self[FloatingCardsKey.self] }
        set { self[FloatingCardsKey.self] = newValue }
    }
    /// A page's sub-menu (Sessions | Usage, Focus | Meeting | Timer) and
    /// the clipboard's search row sit in the middle of the tab bar, not on
    /// the page: Island on a screen without a notch only
    /// (`NotchLayout.menuInBar`). With a notch that middle is the camera.
    var menuInBar: Bool {
        get { self[MenuInBarKey.self] }
        set { self[MenuInBarKey.self] = newValue }
    }
    /// Inside a floating card: a card here is a plain fill.
    var inModule: Bool {
        get { self[InModuleKey.self] }
        set { self[InModuleKey.self] = newValue }
    }
}

/// The surface of one card: glass or the solid card colour, or the plain
/// fill when it sits inside another card.
private struct ModuleSurface<S: Shape>: ViewModifier {
    let shape: S
    /// Drawn inside another card instead of `shape`.
    let nestedShape: RoundedRectangle
    @Environment(\.panelGlass) private var glass
    @Environment(\.inModule) private var nested
    @Environment(\.floatingCards) private var floating

    func body(content: Content) -> some View {
        let inner = content.environment(\.inModule, true)
        // Not floating (Attached): the card as it always was.
        if nested || !floating {
            inner.background(NT.fill, in: nestedShape)
        } else {
            // D2 dense: dark enough to read over a white window.
            #if compiler(>=6.2)
                if glass, #available(macOS 26, *) {
                    inner.glassEffect(.regular.tint(NT.glassTint), in: shape)
                } else {
                    inner.background(NT.cardDense, in: shape)
                }
            #else
                inner.background(NT.cardDense, in: shape)
            #endif
        }
    }
}

extension View {
    /// A floating card with continuous corners.
    func module(radius: CGFloat = ModuleGrid.radius) -> some View {
        modifier(
            ModuleSurface(
                shape: RoundedRectangle(cornerRadius: radius, style: .continuous),
                nestedShape: RoundedRectangle(cornerRadius: NT.radiusContainer, style: .continuous)))
    }

    /// A floating pill, for one row of controls (the tab bar's groups).
    func modulePill() -> some View {
        modifier(
            ModuleSurface(
                shape: Capsule(),
                nestedShape: RoundedRectangle(cornerRadius: NT.radiusContainer, style: .continuous)))
    }
}

extension View {
    /// Content on a floating card of its own: padded, filling the space it
    /// is given, aligned top-leading.
    func floatingCard(
        padding: CGFloat = ModuleGrid.pad, radius: CGFloat = ModuleGrid.radius,
        alignment: Alignment = .topLeading
    ) -> some View {
        self.padding(padding)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: alignment)
            .module(radius: radius)
    }
}

/// The surface of a control (a pill, a segmented switch). Attached: its
/// fill as always. Island, on the panel: a floating pill of its own.
/// Island, inside a card: an outline only, never a second platter.
struct ControlSurface<S: InsettableShape>: ViewModifier {
    let shape: S
    var fill: Color = NT.fill
    @Environment(\.floatingCards) private var floating
    @Environment(\.inModule) private var nested

    func body(content: Content) -> some View {
        if !floating {
            content.background(fill, in: shape)
        } else if nested {
            content.overlay(shape.strokeBorder(NT.hairline, lineWidth: 1))
        } else {
            content.modifier(
                ModuleSurface(
                    shape: shape,
                    nestedShape: RoundedRectangle(cornerRadius: NT.radiusContainer, style: .continuous)))
        }
    }
}

extension View {
    func controlSurface<S: InsettableShape>(_ shape: S, fill: Color = NT.fill) -> some View {
        modifier(ControlSurface(shape: shape, fill: fill))
    }
}

/// Island: one row of a list (a notification, a notice) as a slim card of
/// its own. Elsewhere: unchanged.
struct RowCard: ViewModifier {
    var horizontal: CGFloat = NSpace.l
    var vertical: CGFloat = NSpace.xs
    @Environment(\.floatingCards) private var floating
    func body(content: Content) -> some View {
        if floating {
            content.padding(.horizontal, horizontal).padding(.vertical, vertical)
                .module(radius: ModuleGrid.rowRadius)
        } else {
            content
        }
    }
}

/// Island: a detail page (wellness numbers, a calendar event) has no back
/// button. It lies over its parent, a sliver of which peeks at the left
/// edge with a grab bar; a click there, or a swipe right, goes back.
struct DetailSliver: View {
    let back: () -> Void

    var body: some View {
        Button(action: back) {
            Capsule().fill(NT.text3).frame(width: 3, height: 28)
                .frame(width: 12)
                .frame(maxHeight: .infinity)
                .module(radius: NSpace.s)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Back (or swipe right)")
        .accessibilityLabel(Text(verbatim: "Back"))
    }
}

extension View {
    /// Island: `self` as a detail page beside its parent's sliver.
    func detailPage(back: @escaping () -> Void) -> some View {
        HStack(spacing: NSpace.m) {
            DetailSliver(back: back)
            self
        }
    }
}

/// "Swipe right for …", shown the first three times a detail page opens
/// (the count is kept in `UserDefaults`), always in snapshots.
struct DetailHint: View {
    let parent: String
    static let key = "detailBackHints"
    static let times = 3
    @Environment(\.isSnapshot) private var snapshot
    @State private var shown: Bool?

    var body: some View {
        Group {
            if shown ?? snapshot {
                Text(verbatim: "Swipe right for \(parent) \u{203A}\u{203A}")
                    .nfont(.caption).foregroundStyle(NT.text3).lineLimit(1).fixedSize()
            }
        }
        .onAppear {
            guard !snapshot, shown == nil else { return }
            let seen = UserDefaults.standard.integer(forKey: Self.key)
            shown = seen < Self.times
            if seen < Self.times { UserDefaults.standard.set(seen + 1, forKey: Self.key) }
        }
    }
}

/// Groups the open panel's glass cards, so the system renders them
/// together; nothing when the cards are solid.
struct ModuleContainer<Content: View>: View {
    let glass: Bool
    @ViewBuilder var content: Content

    var body: some View {
        #if compiler(>=6.2)
            if glass, #available(macOS 26, *) {
                // Small spacing: cards a gap apart must not melt together.
                GlassEffectContainer(spacing: 2) { content }
            } else {
                content
            }
        #else
            content
        #endif
    }
}

// MARK: - D2 blocks (this fork, Sea, 2026-12-12)
//
// Pages declare their blocks once; Island draws each as a dense card of
// its own, Attached as it always drew. Island versus Attached is decided
// here, so a page file need not read `floatingCards` itself
// (`FloatingCountTests` keeps the number of files that do from growing).

/// Island or Attached, decided in one place.
struct IslandOr<Island: View, Attached: View>: View {
    @ViewBuilder var island: Island
    @ViewBuilder var attached: Attached
    @Environment(\.floatingCards) private var floating

    var body: some View {
        if floating { island } else { attached }
    }
}

extension View {
    /// Island: `self` as one dense card (`floatingCard`). Attached: `self`
    /// unchanged.
    func block(padding: CGFloat = ModuleGrid.pad, alignment: Alignment = .topLeading) -> some View {
        modifier(BlockCard(padding: padding, alignment: alignment))
    }

    /// Island: `self` as a floating pill (a row of controls on the panel).
    /// Attached: unchanged.
    func barBlock() -> some View { modifier(BarBlock()) }
}

private struct BlockCard: ViewModifier {
    let padding: CGFloat
    let alignment: Alignment
    @Environment(\.floatingCards) private var floating
    func body(content: Content) -> some View {
        if floating { content.floatingCard(padding: padding, alignment: alignment) } else { content }
    }
}

private struct BarBlock: ViewModifier {
    @Environment(\.floatingCards) private var floating
    func body(content: Content) -> some View {
        if floating { content.padding(.horizontal, NSpace.s).padding(.vertical, 3).modulePill() } else { content }
    }
}

/// The thin line between the columns of one card (the calendar event's
/// When | Where | Guests).
struct VHairline: View {
    var body: some View {
        Rectangle().fill(NT.hairline).frame(width: 1)
    }
}

/// Rows of one list card, a hairline between each two.
struct HairlineRows<Data: RandomAccessCollection, Row: View>: View {
    let data: Data
    var spacing: CGFloat = NSpace.s
    @ViewBuilder let row: (Data.Element) -> Row

    init(_ data: Data, spacing: CGFloat = NSpace.s, @ViewBuilder row: @escaping (Data.Element) -> Row) {
        self.data = data
        self.spacing = spacing
        self.row = row
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(data.enumerated()), id: \.offset) { i, e in
                if i > 0 { Hairline().padding(.vertical, spacing) }
                row(e)
            }
        }
    }
}
