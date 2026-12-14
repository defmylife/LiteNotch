import SwiftUI

struct ClipboardTab: View {
    let vm: ViewModel
    @ObservedObject var model: PanelState
    /// Set by the ⇧⌘V window (`ClipboardPopupController`): called after a
    /// copy so it can close and paste. It also turns on the search field's
    /// focus at once and ↑ ↓ Return over the rows.
    var afterCopy: (() -> Void)? = nil

    @Environment(\.isSnapshot) private var snapshot
    @Environment(\.clockOffsetMs) private var offset
    @State private var query = ""
    @State private var queryWork: DispatchWorkItem?
    @State private var copiedId: Int?
    /// The row whose copy area the pointer is on.
    @State private var hoverCopyId: Int?
    /// The row ↑ ↓ point at; only with `afterCopy`.
    @State private var selection = 0
    @FocusState private var focused: Bool
    @Environment(\.menuInBar) private var menuInBar

    private var items: [ClipView] { vm.clipboard.items }
    private var hasUnpinned: Bool { Self.hasUnpinned(vm) }

    /// Whether Clear history has anything to remove.
    static func hasUnpinned(_ vm: ViewModel) -> Bool {
        vm.clipboard.items.contains { !$0.pinned } || !vm.colors.isEmpty
    }

    var body: some View {
        if let id = model.clipPreview, let item = items.first(where: { $0.id == id }),
            let source = Thumbnails.source(of: item)
        {
            ClipPreview(item: item, source: source, copy: { copy(item) }, close: { model.clipPreview = nil })
                .block()
        } else {
            // The same page in both styles (Sea, 2026-12-12): the search
            // row, then the colours and the clips. Island: each control a
            // small card, the colours and clips one list card; without a
            // notch the search row is in the tab bar (`ClipboardSearchBar`).
            list
        }
    }

    /// Island: one list card. The picked colours are its first row, the
    /// clips hairline rows under it.
    private var islandList: some View {
        let colors = Array(vm.colors.compactMap(ColorMath.normalize).prefix(8))
        return VStack(alignment: .leading, spacing: 0) {
            if !colors.isEmpty {
                swatchRow(colors)
                Hairline().padding(.vertical, NSpace.xs)
            }
            if items.isEmpty {
                empty.frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                NotchScroll {
                    HairlineRows(items, spacing: 0) { item in
                        row(item, now: nowMs(Date(), offset: offset))
                    }
                }
            }
        }
        .block(padding: NSpace.m)
    }

    /// Island: the picked colours as the list's first row, the latest's
    /// hex at the right; a click on either copies it again.
    private func swatchRow(_ colors: [String]) -> some View {
        HStack(spacing: NSpace.s) {
            Image(systemName: "eyedropper").glyph(NGlyph.small)
                .foregroundStyle(NT.text3)
                .help("Colours you picked from the screen")
            ForEach(Array(colors.enumerated()), id: \.offset) { _, hex in swatch(hex) }
            Spacer(minLength: NSpace.xs)
            if let first = colors.first {
                Button {
                    model.send(.colorPicked(hex: first))
                } label: {
                    Text(verbatim: "\(first) \u{00B7} click to copy")
                        .nfont(.caption).monospaced().foregroundStyle(NT.text3).lineLimit(1).fixedSize()
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Copy \(first)")
                .accessibilityLabel(Text(verbatim: "Copy \(first)"))
            }
        }
        .padding(.horizontal, NSpace.xs)
        .frame(height: NControl.regular)
    }

    private func swatch(_ hex: String) -> some View {
        Button {
            model.send(.colorPicked(hex: hex))
        } label: {
            Circle().fill(NT.color(hex))
                .frame(width: 18, height: 18)
                .overlay(Circle().strokeBorder(NT.hairline, lineWidth: 1))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help("Copy \(hex)")
        .accessibilityLabel(Text(verbatim: "Copy \(hex)"))
    }

    private var list: some View {
        VStack(spacing: NSpace.m) {
            if !menuInBar {
                HStack(spacing: NSpace.m) {
                    searchField
                    IconButton(
                        symbol: "eyedropper", label: "Pick a colour from the screen", size: NGlyph.regular, frame: 30,
                        help: "Pick a colour from anywhere on the screen and copy it as #RRGGBB"
                    ) { model.pickColor() }
                    .modifier(IslandPill())
                    TextPill(title: "Clear history", tint: hasUnpinned ? NT.text2 : NT.text3, height: 30) {
                        model.ask(DeleteConfirm(DeleteText.clipboard(count: clearCount)) { model.send(.clipClear) })
                    }
                    .disabled(!hasUnpinned)
                    .help("Remove everything except pinned items, and the picked colours")
                }
            }
            IslandOr {
                islandList
            } attached: {
                swatches
                if items.isEmpty {
                    empty
                } else {
                    NotchScroll {
                        let now = nowMs(Date(), offset: offset)
                        ForEach(Array(items.enumerated()), id: \.element.id) { idx, item in
                            row(item, now: now)
                            if idx < items.count - 1 { Hairline().padding(.horizontal, NSpace.s) }
                        }
                        .padding(.horizontal, NSpace.s)
                    }
                    // Rows reach 6 pt past the column so their hover fill has
                    // room while the text stays aligned with the search field.
                    .padding(.horizontal, -6)
                }
            }
        }
        .onAppear {
            query = vm.clipboard.query
            if afterCopy != nil { focused = true }
        }
        .onChange(of: vm.clipboard.query) { _, _ in selection = 0 }
        .onKeyPress(.downArrow) { step(1) }
        .onKeyPress(.upArrow) { step(-1) }
        .onChange(of: focused) { _, f in model.requestKeyboard(f) }
        .onDisappear { model.requestKeyboard(false) }
    }

    private var searchField: some View {
        HStack(spacing: NSpace.s) {
            Image(systemName: "magnifyingglass").glyph(NGlyph.small)
                .foregroundStyle(NT.text3)
            if snapshot {
                Text(verbatim: query.isEmpty ? "Search clipboard" : query)
                    .nfont(.body).foregroundStyle(NT.text3)
                Spacer(minLength: 0)
            } else {
                TextField(
                    "", text: $query,
                    prompt: Text(verbatim: "Search clipboard").foregroundColor(NT.text3)
                )
                .textFieldStyle(.plain)
                .font(NType.body.font)
                .foregroundStyle(NT.text1)
                .focused($focused)
                .onChange(of: query) { _, q in debounce(q) }
                .onSubmit {
                    if afterCopy != nil, let item = ClipPick.picked(items, selection) {
                        copy(item)
                    } else {
                        focused = false
                    }
                }
                .simultaneousGesture(TapGesture().onEnded { model.requestKeyboard(true) })
                .accessibilityLabel(Text(verbatim: "Search clipboard"))
            }
            if !query.isEmpty && !snapshot {
                IconButton(symbol: "xmark.circle.fill", label: "Clear search", size: NGlyph.small, frame: 24) { query = "" }
            }
        }
        .padding(.horizontal, NSpace.m)
        .frame(height: 30)
        .modifier(SearchSurface())
    }

    /// Colours picked from the screen; a click copies one again.
    @ViewBuilder private var swatches: some View {
        let colors = vm.colors.compactMap(ColorMath.normalize).prefix(8)
        if !colors.isEmpty {
            HStack(spacing: NSpace.s) {
                Image(systemName: "eyedropper").glyph(NGlyph.small)
                    .foregroundStyle(NT.text3)
                    .help("Colours you picked from the screen")
                ForEach(Array(colors.enumerated()), id: \.offset) { _, hex in swatch(hex) }
                Spacer(minLength: 4)
                if let first = colors.first {
                    VText(first).nfont(.caption).monospaced().foregroundStyle(NT.text3)
                }
            }
            .padding(.horizontal, NSpace.xs)
            .frame(height: 20)
        }
    }

    private func copyPlain(_ item: ClipView) {
        model.send(.clipCopyPlain(id: item.id))
        flashCopied(item)
        afterCopy?()
    }

    private func copy(_ item: ClipView) {
        model.send(.clipCopy(id: item.id))
        flashCopied(item)
        afterCopy?()
    }

    private func step(_ by: Int) -> KeyPress.Result {
        guard afterCopy != nil else { return .ignored }
        selection = ClipPick.move(selection, by: by, count: items.count)
        return .handled
    }

    private func flashCopied(_ item: ClipView) {
        copiedId = item.id
        let id = item.id
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.3) { if copiedId == id { copiedId = nil } }
    }

    private func debounce(_ q: String) {
        queryWork?.cancel()
        let work = DispatchWorkItem { model.send(.clipQuery(q)) }
        queryWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15, execute: work)
    }

    @ViewBuilder private var empty: some View {
        if vm.clipboard.query.isEmpty {
            EmptyState(
                symbol: "doc.on.clipboard", title: "Nothing copied yet",
                hint: "Copy something and it appears here.")
        } else {
            EmptyState(
                symbol: "magnifyingglass", title: "No matches",
                hint: "Try fewer words, or clear the search.")
        }
    }

    /// Items Clear would remove, when the list shows all of them.
    private var clearCount: Int? { Self.clearCount(vm) }

    static func clearCount(_ vm: ViewModel) -> Int? {
        let items = vm.clipboard.items
        guard vm.clipboard.query.isEmpty, items.count == vm.clipboard.total else { return nil }
        return items.filter { !$0.pinned }.count
    }

    private func icon(_ k: ClipKind) -> String {
        switch k {
        case .text, .unknown: return "text.alignleft"
        case .files: return "folder"
        case .image: return "photo"
        }
    }

    private func row(_ item: ClipView, now: Int) -> some View {
        HStack(alignment: .center, spacing: NSpace.xxs) {
            let source = Thumbnails.source(of: item)
            Button {
                copy(item)
            } label: {
                HStack(spacing: NSpace.m) {
                    if let source {
                        ClipThumb(source: source)
                    } else {
                        Image(systemName: icon(item.kind))
                            .glyph(NGlyph.small, .medium).foregroundStyle(NT.text2)
                            .frame(width: 24, height: 24)
                            .background(NT.fill, in: RoundedRectangle(cornerRadius: NT.radiusControl, style: .continuous))
                            // Same column as the thumbnails.
                            .frame(width: 34, alignment: .leading)
                    }
                    VStack(alignment: .leading, spacing: NSpace.xxs) {
                        VText(item.preview).nfont(.body).foregroundStyle(NT.text1)
                            .lineLimit(2).multilineTextAlignment(.leading)
                        if copiedId == item.id {
                            HStack(spacing: NSpace.xs) {
                                Image(systemName: "checkmark").glyph(NGlyph.tiny, .bold)
                                Text(verbatim: "Copied")
                            }
                            .nfont(.captionStrong).foregroundStyle(NT.accentText)
                        } else if let app = item.sourceApp, !app.isEmpty {
                            VText(app).nfont(.caption).foregroundStyle(NT.text3).lineLimit(1)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    // The time gives way to a "Copy" cue under the pointer; the
                    // time stays in the layout (hidden) so the text does not reflow.
                    let hovering = hoverCopyId == item.id && copiedId != item.id
                    Text(verbatim: Format.relative(from: item.createdMs, nowMs: now))
                        .nfont(.caption).foregroundStyle(NT.text3).lineLimit(1).fixedSize()
                        .opacity(hovering ? 0 : 1)
                        .overlay(alignment: .trailing) {
                            if hovering {
                                HStack(spacing: NSpace.xs) {
                                    Image(systemName: "doc.on.doc").glyph(NGlyph.tiny, .semibold)
                                    Text(verbatim: "Copy")
                                }
                                .nfont(.captionStrong).foregroundStyle(NT.accentText)
                                .fixedSize()
                            }
                        }
                        .padding(.trailing, NSpace.xs)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onHover { inside in
                if inside {
                    hoverCopyId = item.id
                    NSCursor.pointingHand.push()
                } else {
                    if hoverCopyId == item.id { hoverCopyId = nil }
                    NSCursor.pop()
                }
            }
            .help("Click to copy")
            .accessibilityLabel(Text(verbatim: "Copy: \(item.preview)"))
            let actions = ClipActions.of(item, hasPreview: source != nil)
            if actions.contains(.copyPlain) {
                IconButton(
                    symbol: "textformat", label: "Copy as plain text", size: NGlyph.small,
                    tint: item.rich ? NT.text2 : NT.text3, help: "Copy without formatting"
                ) {
                    copyPlain(item)
                }
            }
            if actions.contains(.preview) {
                IconButton(symbol: "eye", label: "Preview", size: NGlyph.small, tint: NT.text3) {
                    model.requestKeyboard(false)
                    model.clipPreview = item.id
                }
            }
            IconButton(
                symbol: item.pinned ? "pin.fill" : "pin", label: item.pinned ? "Unpin" : "Pin",
                size: NGlyph.small, tint: item.pinned ? NT.accent : NT.text3,
                help: item.pinned ? "Unpin" : "Pin: keep it when the history is cleared"
            ) {
                model.send(.clipPin(id: item.id, pinned: !item.pinned))
            }
            IconButton(
                symbol: "xmark", label: "Delete", size: NGlyph.small, tint: NT.text3,
                help: "Remove from history"
            ) {
                model.send(.clipRemove(id: item.id))
            }
        }
        .padding(.vertical, NSpace.xs)
        .background(
            afterCopy != nil && items.firstIndex(where: { $0.id == item.id }) == selection ? NT.fillHi : .clear,
            in: RoundedRectangle(cornerRadius: NT.radiusControl, style: .continuous)
        )
        .rowHover()
    }
}

/// The buttons a clipboard row offers besides copying, pin and delete.
public enum ClipActions: Equatable {
    case copyPlain, preview

    /// Every text clip can be copied as plain text, formatted or not; a
    /// clip with a thumbnail (image or files) can be previewed.
    public static func of(_ item: ClipView, hasPreview: Bool) -> [ClipActions] {
        var out: [ClipActions] = []
        if item.kind == .text { out.append(.copyPlain) }
        if hasPreview { out.append(.preview) }
        return out
    }
}

/// Island without a notch: the clipboard's search row in the tab bar's
/// middle (`NotchLayout.menuInBar`): the search field, then the eyedropper
/// and Clear history. The page under it is the list (`ClipboardTab`);
/// ↑ ↓ Return belong to the ⇧⌘V window only, which keeps its own field.
/// With a notch the page draws the row itself.
struct ClipboardSearchBar: View {
    let vm: ViewModel
    @ObservedObject var model: PanelState
    @Environment(\.isSnapshot) private var snapshot
    @State private var query: String
    @State private var queryWork: DispatchWorkItem?
    @FocusState private var focused: Bool

    init(vm: ViewModel, model: PanelState) {
        self.vm = vm
        _model = ObservedObject(wrappedValue: model)
        _query = State(initialValue: vm.clipboard.query)
    }

    var body: some View {
        let hasUnpinned = ClipboardTab.hasUnpinned(vm)
        HStack(spacing: NSpace.s) {
            Image(systemName: "magnifyingglass").glyph(NGlyph.small)
                .foregroundStyle(NT.text3)
            if snapshot {
                Text(verbatim: query.isEmpty ? "Search clipboard" : query)
                    .nfont(.body).foregroundStyle(query.isEmpty ? NT.text3 : NT.text1).lineLimit(1)
                Spacer(minLength: 0)
            } else {
                TextField(
                    "", text: $query,
                    prompt: Text(verbatim: "Search clipboard").foregroundColor(NT.text3)
                )
                .textFieldStyle(.plain)
                .font(NType.body.font)
                .foregroundStyle(NT.text1)
                .focused($focused)
                .onChange(of: query) { _, q in debounce(q) }
                .onSubmit { focused = false }
                .simultaneousGesture(TapGesture().onEnded { model.requestKeyboard(true) })
                .accessibilityLabel(Text(verbatim: "Search clipboard"))
            }
            if !query.isEmpty && !snapshot {
                IconButton(symbol: "xmark.circle.fill", label: "Clear search", size: NGlyph.small, frame: 24) { query = "" }
            }
            VHairline().frame(height: NSpace.l)
            IconButton(
                symbol: "eyedropper", label: "Pick a colour from the screen", size: NGlyph.small, frame: 24,
                help: "Pick a colour from anywhere on the screen and copy it as #RRGGBB"
            ) { model.pickColor() }
            Button {
                model.ask(DeleteConfirm(DeleteText.clipboard(count: ClipboardTab.clearCount(vm))) { model.send(.clipClear) })
            } label: {
                Text(verbatim: "Clear")
                    .nfont(.emphasis).foregroundStyle(hasUnpinned ? NT.text1 : NT.text3)
                    .padding(.horizontal, NSpace.s)
                    .frame(height: NControl.regular)
                    .contentShape(Capsule())
                    .controlHover(Capsule())
            }
            .buttonStyle(.plain)
            .disabled(!hasUnpinned)
            .help("Remove everything except pinned items, and the picked colours")
            .accessibilityLabel(Text(verbatim: "Clear history"))
        }
        .padding(.leading, NSpace.m)
        .padding(.trailing, NSpace.xs)
        .frame(maxWidth: 320)
        .frame(height: NControl.bar)
        .modulePill()
        .onChange(of: focused) { _, f in model.requestKeyboard(f) }
        .onDisappear { model.requestKeyboard(false) }
    }

    private func debounce(_ q: String) {
        queryWork?.cancel()
        let work = DispatchWorkItem { model.send(.clipQuery(q)) }
        queryWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15, execute: work)
    }
}

/// The search field's surface: the filled box in Attached, a floating pill
/// in Island.
private struct SearchSurface: ViewModifier {
    func body(content: Content) -> some View {
        IslandOr {
            content.modulePill()
        } attached: {
            content.background(NT.fill, in: RoundedRectangle(cornerRadius: NT.radiusControl, style: .continuous))
        }
    }
}

/// Island: a bare control (the eyedropper) as a small floating card of its
/// own. Attached: unchanged.
private struct IslandPill: ViewModifier {
    func body(content: Content) -> some View {
        IslandOr {
            content.modulePill()
        } attached: {
            content
        }
    }
}
