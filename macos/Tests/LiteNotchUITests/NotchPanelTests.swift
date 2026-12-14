import AppKit
import XCTest

@testable import LiteNotchUI

/// The panel claims the active appearance through AppKit's private hook,
/// so Liquid Glass draws its active look without the panel being key.
/// AppKit asks by selector, so a rename of either method breaks it silently.
@MainActor
final class NotchPanelTests: XCTestCase {
    func testClaimsActiveAppearanceWithoutBeingKey() {
        let panel = NotchPanel(contentRect: NSRect(x: 0, y: 0, width: 10, height: 10))
        XCTAssertFalse(panel.isKeyWindow)
        for name in ["_hasActiveAppearance", "_hasActiveAppearanceIgnoringKeyFocus"] {
            let sel = NSSelectorFromString(name)
            XCTAssertTrue(panel.responds(to: sel), name)
        }
        XCTAssertTrue(panel._hasActiveAppearance())
        XCTAssertTrue(panel._hasActiveAppearanceIgnoringKeyFocus())
    }
}
