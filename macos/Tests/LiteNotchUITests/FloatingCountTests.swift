import XCTest

/// D2 (Sea, 2026-12-12): Island versus Attached is decided in one place,
/// `Module.swift` (`IslandOr`, `block()`, `barBlock()`). A page that reads
/// `floatingCards` itself is one that can forget to put a block on a card,
/// which left bare text over the window behind in the live build of
/// 7cc1692. The number of files that still do must not grow.
final class FloatingCountTests: XCTestCase {
    /// Files outside Module.swift that read `floatingCards`; lower it as
    /// pages move to the blocks, never raise it.
    static let limit = 15

    func testFewerFilesDecideTheStyleThemselves() throws {
        let sources = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Sources/LiteNotchUI")
        let files =
            FileManager.default.enumerator(at: sources, includingPropertiesForKeys: nil)?
            .compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" } ?? []
        let readers = try files.filter { url in
            guard url.lastPathComponent != "Module.swift" else { return false }
            return try String(contentsOf: url, encoding: .utf8).contains("\\.floatingCards")
        }
        let names = readers.map(\.lastPathComponent).sorted()
        print("floatingCards readers outside Module.swift: \(names.count) \(names)")
        XCTAssertLessThanOrEqual(names.count, Self.limit, "\(names)")
    }
}
