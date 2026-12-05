import AppKit
import UniformTypeIdentifiers

/// The system save panel for Export… (D9). Only the place the user picks
/// is passed on; the core writes the file.
enum SavePanel {
    static func ask(_ suggestedName: String, _ done: @escaping (URL?) -> Void) {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = suggestedName
        panel.allowedContentTypes = [.commaSeparatedText]
        panel.canCreateDirectories = true
        panel.isExtensionHidden = false
        panel.level = .modalPanel
        NSApp.activate(ignoringOtherApps: true)
        panel.begin { response in
            done(response == .OK ? panel.url : nil)
        }
    }
}
