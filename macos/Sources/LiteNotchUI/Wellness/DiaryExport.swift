import SwiftUI

/// "Copy for Notion" (fork-only, D5): the core writes today as Markdown and
/// puts it on the pasteboard. Nothing is sent anywhere; writing to Notion
/// itself is phase 2.
struct CopyForNotionButton: View {
    let send: (ShellCommand) -> Void
    @State private var copied = false

    var body: some View {
        TextPill(title: copied ? "Copied" : "Copy for Notion", height: NControl.small) {
            send(.wellnessCopyDiary)
            copied = true
        }
        .help("Copies today as Markdown, to paste into your diary")
    }
}
