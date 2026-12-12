import SwiftUI

struct InboxTab: View {
    let vm: ViewModel
    @ObservedObject var model: PanelState
    @Environment(\.clockOffsetMs) private var offset

    private var send: (ShellCommand) -> Void { model.send }

    private var rows: [NotificationItem] {
        var r = vm.inbox.history
        if let b = vm.inbox.banner {
            r.removeAll { $0.id == b.id }
            r.insert(b, at: 0)
        }
        return r
    }

    var body: some View {
        let now = nowMs(Date(), offset: offset)
        IslandOr {
            island(now: now)
        } attached: {
            VStack(spacing: NSpace.m) {
                header
                systemRow
                if rows.isEmpty {
                    empty
                } else {
                    NotchScroll {
                        ForEach(Array(rows.enumerated()), id: \.element.id) { i, n in
                            row(n, isBanner: n.id == vm.inbox.banner?.id, now: now)
                            if i < rows.count - 1 { Hairline().padding(.horizontal, NSpace.s) }
                        }
                        .padding(.horizontal, NSpace.s)
                    }
                    .padding(.horizontal, -6)
                }
            }
        }
    }

    /// Island: a header card (the count, Mark all read, Clear inbox), the
    /// prompt card when it shows, then one list card with hairline rows.
    private func island(now: Int) -> some View {
        VStack(spacing: ModuleGrid.gap) {
            header
                .padding(.leading, NSpace.l).padding(.trailing, NSpace.s)
                .frame(height: 40)
                .module(radius: ModuleGrid.rowRadius)
            systemRow
            if rows.isEmpty {
                empty.block(alignment: .center)
            } else {
                // The card hugs a short list and scrolls a long one.
                ViewThatFits(in: .vertical) {
                    islandRows(now: now)
                    NotchScroll { islandRows(now: now) }
                }
                .padding(.horizontal, NSpace.s).padding(.vertical, NSpace.xs)
                .module(radius: ModuleGrid.rowRadius)
                .frame(maxHeight: .infinity, alignment: .top)
            }
        }
    }

    private func islandRows(now: Int) -> some View {
        HairlineRows(rows, spacing: 0) { n in
            row(n, isBanner: n.id == vm.inbox.banner?.id, now: now)
        }
    }

    private var header: some View {
        HStack(spacing: NSpace.m) {
            if vm.inbox.dnd {
                Image(systemName: "moon.fill").glyph(NGlyph.small).foregroundStyle(NT.accentText)
                Text(verbatim: "Focus: less urgent notifications wait until it ends")
                    .nfont(.body).foregroundStyle(NT.text2).lineLimit(1)
            } else {
                Text(verbatim: vm.inbox.unread > 0 ? "\(vm.inbox.unread) unread" : rows.isEmpty ? "All caught up" : "All read")
                    .nfont(.body).foregroundStyle(NT.text3)
            }
            Spacer(minLength: 4)
            if vm.inbox.unread > 0 {
                TextPill(title: "Mark all read", height: NControl.regular) { send(.notifyMarkRead) }
            }
            TextPill(title: "Clear inbox", tint: rows.isEmpty ? NT.text3 : NT.text2, height: 24) {
                model.ask(DeleteConfirm(DeleteText.inbox(count: rows.count)) { send(.notifyClear) })
            }
            .disabled(rows.isEmpty)
            .help("Remove every notification")
        }
        .frame(height: NControl.regular)
    }

    private var empty: some View {
        EmptyState(
            symbol: "bell", title: "No notifications",
            hint: vm.settings.notify.system
                ? "Notifications from LiteNotch, Claude Code and other apps appear here."
                : "Notifications from LiteNotch and Claude Code appear here.")
    }

    /// Offers other apps' notifications, or says what is still missing.
    @ViewBuilder private var systemRow: some View {
        if !vm.settings.notify.system {
            notice(
                symbol: "app.badge", text: "Also show notifications from other apps", action: "Turn on",
                help: "LiteNotch reads other apps\u{2019} banners through Accessibility"
            ) {
                var s = vm.settings
                s.notify.system = true
                send(.setSettings(s))
            }
        } else if model.accessibilityNeeded {
            notice(
                symbol: "exclamationmark.triangle.fill",
                text: "Allow LiteNotch to read other apps\u{2019} notifications in System Settings",
                action: "Open Settings", warning: true,
                help: "Opens Privacy & Security \u{203A} Accessibility"
            ) { model.app?.onOpenAccessibilitySettings() }
            notice(
                symbol: "arrow.clockwise",
                text: "Already allowed it?",
                action: "Reset and ask again", primary: false,
                help: "macOS forgets the permission when LiteNotch is updated"
            ) { model.app?.onResetAccessibility() }
        }
    }

    /// One line with one button. Only the `primary` one is filled with the
    /// accent, so a screen has one call to action.
    private func notice(
        symbol: String, text: String, action: String, primary: Bool = true,
        warning: Bool = false, help: String, run: @escaping () -> Void
    ) -> some View {
        HStack(spacing: NSpace.m) {
            Image(systemName: symbol).glyph(NGlyph.small)
                .foregroundStyle(warning ? NT.warning : (primary ? NT.accentText : NT.text3))
                .frame(width: 16)
            Text(verbatim: text).nfont(.body).foregroundStyle(warning ? NT.warning : NT.text2)
                .lineLimit(1).minimumScaleFactor(0.85)
            Spacer(minLength: 4)
            if primary {
                TextPill(
                    title: action, tint: NT.onAccent, background: NT.accent, height: NControl.small, weight: .semibold,
                    action: run
                )
                .help(help)
            } else {
                TextPill(title: action, tint: NT.text1, height: NControl.small, action: run)
                    .help(help)
            }
        }
        .padding(.leading, NSpace.m).padding(.trailing, NSpace.xs)
        .frame(height: 32)
        .modifier(NoticeSurface())
    }

    private func row(_ n: NotificationItem, isBanner: Bool, now: Int) -> some View {
        HStack(alignment: .top, spacing: NSpace.m) {
            Circle().fill(n.read ? Color.clear : NT.accent).frame(width: 7, height: 7).padding(.top, NSpace.xs)
                .accessibilityLabel(Text(verbatim: n.read ? "Read" : "Unread"))
            Button {
                model.openNotification(n, isBanner: isBanner)
            } label: {
                content(n, now: now)
            }
            .buttonStyle(.plain)
            .help(Format.openHelp(n.open))
            IconButton(symbol: "xmark", label: "Dismiss", size: NGlyph.small, tint: NT.text3) {
                send(isBanner ? .notifyDismissBanner : .notifyDismiss(id: n.id))
            }
            .padding(.top, -6)
        }
        .padding(.vertical, NSpace.s)
        .rowHover()
    }

    /// Title and time on the first line, the message below, the source
    /// as a quiet tag after the title.
    private func content(_ n: NotificationItem, now: Int) -> some View {
        VStack(alignment: .leading, spacing: NSpace.xxs) {
            HStack(alignment: .firstTextBaseline, spacing: NSpace.s) {
                VText(n.title).nfont(.emphasis).foregroundStyle(NT.text1).lineLimit(1)
                    .layoutPriority(1)
                if let tag = Format.sourceTag(n.source) {
                    VText(tag).nfont(.caption).foregroundStyle(NT.text3).lineLimit(1)
                }
                Spacer(minLength: 4)
                Text(verbatim: Format.relative(from: n.createdMs, nowMs: now))
                    .nfont(.caption).foregroundStyle(NT.text3).lineLimit(1).fixedSize()
                if n.open != nil {
                    Image(systemName: "arrow.up.forward").glyph(NGlyph.tiny)
                        .foregroundStyle(NT.text3)
                        .accessibilityHidden(true)
                }
            }
            if !n.body.isEmpty {
                VText(n.body).nfont(.body).foregroundStyle(NT.text2).lineLimit(2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
}

/// The turn-on prompt: a card of its own in the Island style.
private struct NoticeSurface: ViewModifier {
    func body(content: Content) -> some View {
        IslandOr {
            content.padding(.horizontal, NSpace.xs).frame(height: 40).module(radius: ModuleGrid.rowRadius)
        } attached: {
            content.background(NT.fill, in: RoundedRectangle(cornerRadius: NT.radiusControl, style: .continuous))
        }
    }
}
