import Foundation

/// Closed-notch samples for before/after sheets (scripts/sample-sheet.py):
/// each chosen fixture in the four layouts (Attached or Island, with or
/// without a camera notch), with and without the waiting dot. Files are
/// `sample-[island-][notchless-]<fixture>[-dot].png`.
public enum SampleRenderer {
    public static let layouts: [(prefix: String, island: Bool, notchless: Bool)] = [
        ("", false, false), ("island-", true, false),
        ("notchless-", false, true), ("island-notchless-", true, true),
    ]

    /// `patterns` are fixture names, `*` matching any run of characters.
    public static func matches(_ name: String, _ patterns: [String]) -> Bool {
        patterns.contains { p in
            let parts = p.split(separator: "*", omittingEmptySubsequences: false).map(String.init)
            guard parts.count > 1 else { return name == p }
            guard name.hasPrefix(parts[0]), name.hasSuffix(parts[parts.count - 1]),
                name.count >= parts[0].count + parts[parts.count - 1].count
            else { return false }
            var rest = Substring(name.dropFirst(parts[0].count).dropLast(parts[parts.count - 1].count))
            for mid in parts.dropFirst().dropLast() where !mid.isEmpty {
                guard let r = rest.range(of: mid) else { return false }
                rest = rest[r.upperBound...]
            }
            return true
        }
    }

    @MainActor
    public static func renderAll(fixturesDir: URL, outDir: URL, only patterns: [String]) throws -> [URL] {
        try FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)
        let files = try FileManager.default.contentsOfDirectory(at: fixturesDir, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "json" && $0.lastPathComponent != "schema.json" }
            .filter { matches($0.deletingPathExtension().lastPathComponent, patterns) }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
        var written: [URL] = []
        for f in files {
            let name = f.deletingPathExtension().lastPathComponent
            let vm = try ViewModel.decode(Data(contentsOf: f))
            for layout in layouts {
                for dot in [false, true] {
                    var v = vm
                    if layout.island { v.settings.appearance.notchStyle = .island }
                    v.waiting = dot
                    let file = "sample-\(layout.prefix)\(name)\(dot ? "-dot" : "").png"
                    if let u = try SnapshotRenderer.write(
                        v, expanded: false, tab: .home, notchless: layout.notchless,
                        size: CGSize(width: 680, height: 110), to: outDir.appendingPathComponent(file))
                    {
                        written.append(u)
                    }
                }
            }
        }
        return written
    }
}
