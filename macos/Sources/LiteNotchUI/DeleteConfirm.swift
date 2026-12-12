import SwiftUI

/// A question asked before anything stored is deleted (D10, "warn before
/// deleting anything"): what goes, that it cannot be undone, Cancel and
/// the destructive button. Shown over the open panel by `PanelState.ask`;
/// closing the panel cancels it.
public struct DeleteConfirm {
    public let title: String
    public let detail: String
    public let confirm: String
    let action: () -> Void

    public init(title: String, detail: String, confirm: String = "Delete", action: @escaping () -> Void) {
        self.title = title
        self.detail = detail
        self.confirm = confirm
        self.action = action
    }
}

/// The words of each question, kept apart from the views so they are tested.
public enum DeleteText {
    static let undo = "This cannot be undone."

    static func plural(_ n: Int, _ one: String, _ many: String) -> String {
        "\(n) \(n == 1 ? one : many)"
    }

    /// Settings › Privacy › Clear counts.
    public static func analyticsClear(uses: Int) -> (String, String) {
        (
            "Clear usage statistics?",
            "Deletes every stored count (\(plural(uses, "use", "uses")) in the last 30 days). \(undo)"
        )
    }

    /// Turning "Usage statistics" off also deletes what was counted.
    public static func analyticsOff(uses: Int) -> (String, String) {
        (
            "Turn off usage statistics?",
            "Turning it off also deletes every stored count (\(plural(uses, "use", "uses")) in the last 30 days). \(undo)"
        )
    }

    /// Settings › Day › Wellness › Delete wellness history.
    public static func wellness(days: Int) -> (String, String) {
        (
            "Delete wellness history?",
            "Deletes \(plural(days, "day", "days")) of moods, check-ins, reviews and counts kept on this Mac. Export first to keep a copy. \(undo)"
        )
    }

    /// Clipboard › Clear history; `count` is nil when not all items are loaded.
    public static func clipboard(count: Int?) -> (String, String) {
        let what = count.map { plural($0, "item", "items") } ?? "every item"
        return ("Clear clipboard history?", "Deletes \(what) and the picked colours. Pinned items stay. \(undo)")
    }

    /// Inbox › Clear inbox.
    public static func inbox(count: Int) -> (String, String) {
        ("Clear inbox?", "Deletes \(plural(count, "notification", "notifications")). \(undo)")
    }

    /// Calendar › an event › Delete.
    public static func event(title: String, recurring: Bool) -> (String, String) {
        (
            recurring ? "Delete this occurrence?" : "Delete event?",
            "Deletes \u{201c}\(title)\u{201d} from your calendar\(recurring ? "; the other occurrences stay" : ""). \(undo)"
        )
    }

    /// Turning "Keep after restart" off: the history is deleted at quit.
    public static func clipsOnQuit(count: Int) -> (String, String) {
        (
            "Forget clipboard history on quit?",
            "When LiteNotch quits, \(plural(count, "item", "items")) and their saved files will be deleted. \(undo)"
        )
    }

    /// Lowering "History size" below what is kept drops the oldest.
    public static func historyShrink(drop: Int) -> (String, String) {
        ("Make history smaller?", "Deletes the \(plural(drop, "oldest item", "oldest items")). Pinned items stay. \(undo)")
    }
}

extension DeleteConfirm {
    init(_ text: (String, String), confirm: String = "Delete", action: @escaping () -> Void) {
        self.init(title: text.0, detail: text.1, confirm: confirm, action: action)
    }
}

/// The card drawn over the panel while a question is open.
struct DeleteConfirmCard: View {
    let question: DeleteConfirm
    /// Island: the panel has no background between its cards, so a
    /// full-size scrim showed as a dark rectangle; only catch clicks there.
    var floating = false
    let cancel: () -> Void
    let confirm: () -> Void

    var body: some View {
        ZStack {
            // Swallows clicks on the tab underneath.
            (floating ? Color.black.opacity(0.01) : NT.panel.opacity(0.9))
                .contentShape(Rectangle()).onTapGesture(perform: cancel)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: NSpace.m) {
                HStack(spacing: NSpace.s) {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(NT.deny)
                        .accessibilityHidden(true)
                    Text(verbatim: question.title).nfont(.emphasis).foregroundStyle(NT.text1)
                }
                VText(question.detail).nfont(.body).foregroundStyle(NT.text2)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: NSpace.m) {
                    Spacer(minLength: 0)
                    TextPill(title: "Cancel", tint: NT.text1, height: NControl.regular, action: cancel)
                    TextPill(
                        title: question.confirm, tint: .white, background: NT.deny, height: NControl.regular, weight: .semibold,
                        action: confirm)
                }
            }
            .padding(NSpace.l)
            .frame(maxWidth: 360)
            .background(NT.fill, in: RoundedRectangle(cornerRadius: NT.radiusContainer, style: .continuous))
            .background(NT.panel, in: RoundedRectangle(cornerRadius: NT.radiusContainer, style: .continuous))
            .accessibilityElement(children: .contain)
        }
    }
}

/// What `Command::ExportCsv` writes (`state::ExportKind`).
public enum ExportKind: String, Codable, CaseIterable {
    case wellness, analytics
}

public enum ExportName {
    /// `LiteNotch wellness 2026-12-05.csv`.
    public static func suggested(_ kind: ExportKind, today: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        let what = kind == .wellness ? "wellness" : "usage statistics"
        return "LiteNotch \(what) \(f.string(from: today)).csv"
    }
}

/// Captions and counts for the Settings rows that export or delete.
public enum SettingsText {
    public static func wellnessHistory(days: Int) -> String {
        days == 0
            ? "Nothing kept yet. Turning wellness off keeps what is kept."
            : "\(DeleteText.plural(days, "day", "days")) kept on this Mac. Turning wellness off keeps them."
    }

    /// Unpinned items a smaller history size would drop.
    public static func dropped(kept: Int, newSize: Int) -> Int { max(0, kept - newSize) }
}
