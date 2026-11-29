import XCTest

@testable import LiteNotchUI

final class SampleRendererTests: XCTestCase {
    func testPatterns() {
        XCTAssertTrue(SampleRenderer.matches("peek-track", ["peek-*"]))
        XCTAssertTrue(SampleRenderer.matches("pair", ["media", "pair"]))
        XCTAssertTrue(SampleRenderer.matches("usage-gauges-bar", ["usage-*-bar"]))
        XCTAssertFalse(SampleRenderer.matches("pomodoro", ["peek-*"]))
        XCTAssertFalse(SampleRenderer.matches("pair-x", ["pair"]))
        XCTAssertFalse(SampleRenderer.matches("ab", ["ab*b"]))
    }

    /// sample-sheet.py reads exactly these names; a rename here breaks it.
    @MainActor
    func testWritesEveryLayoutWithAndWithoutTheDot() throws {
        let fixtures = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Fixtures")
        let out = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: out) }
        let written = try SampleRenderer.renderAll(fixturesDir: fixtures, outDir: out, only: ["pair"])
        XCTAssertEqual(
            Set(written.map(\.lastPathComponent)),
            [
                "sample-pair.png", "sample-pair-dot.png", "sample-island-pair.png", "sample-island-pair-dot.png",
                "sample-notchless-pair.png", "sample-notchless-pair-dot.png",
                "sample-island-notchless-pair.png", "sample-island-notchless-pair-dot.png",
            ])
    }
}
