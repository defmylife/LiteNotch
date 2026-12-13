import XCTest

@testable import LiteNotchUI

/// Island keeps Attached's order (Sea, 2026-12-12); the one exception is
/// where a page's sub-menu and the clipboard's search row go (Sea,
/// 2026-12-13): the tab bar's middle only when no hardware notch covers it.
final class IslandOrderTests: XCTestCase {
    func testSubMenusGoInTheBarOnlyOnAnIslandWithoutANotch() {
        let notch = CGSize(width: 185, height: 32)
        XCTAssertTrue(NotchLayout(style: .island, notch: NotchGeometry.fallbackSize, hasNotch: false).menuInBar)
        XCTAssertFalse(NotchLayout(style: .island, notch: notch, hasNotch: true).menuInBar)
        // Attached keeps its rows on the page either way.
        XCTAssertFalse(NotchLayout(style: .attached, notch: notch, hasNotch: true).menuInBar)
        XCTAssertFalse(NotchLayout(style: .attached, notch: NotchGeometry.fallbackSize, hasNotch: false).menuInBar)
    }

}
