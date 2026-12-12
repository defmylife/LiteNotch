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

    /// The width of `span` of the four columns.
    static func width(_ span: Int, in width: CGFloat = contentWidth) -> CGFloat {
        let column = (width - CGFloat(columns - 1) * gap) / CGFloat(columns)
        return column * CGFloat(span) + gap * CGFloat(span - 1)
    }
}

private struct PanelGlassKey: EnvironmentKey { static let defaultValue = false }
private struct InModuleKey: EnvironmentKey { static let defaultValue = false }
private struct FloatingCardsKey: EnvironmentKey { static let defaultValue = false }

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
            #if compiler(>=6.2)
                if glass, #available(macOS 26, *) {
                    inner.glassEffect(.regular, in: shape)
                } else {
                    inner.background(NT.fill, in: shape)
                }
            #else
                inner.background(NT.fill, in: shape)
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
