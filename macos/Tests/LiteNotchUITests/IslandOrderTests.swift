import AppKit
import SwiftUI
import XCTest

@testable import LiteNotchUI

/// Island keeps Attached's order (Sea, 2026-12-12); the one exception is
/// where a page's sub-menu and the clipboard's search row go (Sea,
/// 2026-12-13): the tab bar's middle only when no hardware notch covers it.
@MainActor
final class IslandOrderTests: XCTestCase {
    func testSubMenusGoInTheBarOnlyOnAnIslandWithoutANotch() {
        let notch = CGSize(width: 185, height: 32)
        XCTAssertTrue(NotchLayout(style: .island, notch: NotchGeometry.fallbackSize, hasNotch: false).menuInBar)
        XCTAssertFalse(NotchLayout(style: .island, notch: notch, hasNotch: true).menuInBar)
        // Attached keeps its rows on the page either way.
        XCTAssertFalse(NotchLayout(style: .attached, notch: notch, hasNotch: true).menuInBar)
        XCTAssertFalse(NotchLayout(style: .attached, notch: NotchGeometry.fallbackSize, hasNotch: false).menuInBar)
    }

    // MARK: - The tab bar's row (Sea, 2026-12-14)

    private var keep: [AppModel] = []

    private func island(notch: CGSize?) throws -> PanelState {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Fixtures/idle.json")
        var vm = try ViewModel.decode(Data(contentsOf: url))
        vm.settings.appearance.notchStyle = .island
        vm.settings.calendar.enabled = true
        let model = AppModel(bridge: MockBridge())
        model.apply(vm)
        keep.append(model)
        let p = model.primary
        p.hasNotch = notch != nil
        p.notch = notch ?? NotchGeometry.fallbackSize
        p.menuBarHeight = 24
        return p
    }

    /// Every page the bar can be on: each tab, each sub-page, the
    /// wellness numbers.
    private func everyPage(_ p: PanelState, _ check: (String) -> Void) {
        for tab in Tab.allCases {
            p.tab = tab
            switch tab {
            case .timer:
                for pane in TimerPane.allCases { p.timerPane = pane; check("Timer › \(pane)") }
            case .agents:
                for pane in AgentsPane.allCases { p.agentsPane = pane; check("Agents › \(pane)") }
            case .home:
                for numbers in [false, true] { p.wellnessAnalytics = numbers; check("Home, numbers \(numbers)") }
                p.wellnessAnalytics = false
            default:
                check(tab.title)
            }
        }
    }

    /// The tab bar alone, as the open panel draws it, in pixels (2x).
    private func render(_ p: PanelState) -> NSBitmapImageRep? {
        let bar = TabBar(model: p, ear: NotchGeometry.expandedEar)
            .frame(width: NotchGeometry.expandedSize.width, height: NotchGeometry.islandHeaderHeight)
            .environment(\.floatingCards, true)
            .environment(\.isSnapshot, true)
            .environment(\.colorScheme, .dark)
        let r = ImageRenderer(content: bar)
        r.scale = 2
        return r.cgImage.map(NSBitmapImageRep.init(cgImage:))
    }

    /// Rows (in points) where anything is drawn in the column `x ± half`.
    private func drawnRows(_ img: NSBitmapImageRep, x: CGFloat, half: CGFloat) -> ClosedRange<Int>? {
        var rows: [Int] = []
        for py in 0..<img.pixelsHigh {
            for px in Int((x - half) * 2)..<Int((x + half) * 2) where (img.colorAt(x: px, y: py)?.alphaComponent ?? 0) > 0.05 {
                rows.append(py)
                break
            }
        }
        guard let lo = rows.first, let hi = rows.last else { return nil }
        return lo...hi
    }

    /// With a notch the bar's row sits level with the camera, so nothing
    /// may be drawn in the notch's column, on any page; the two pills must
    /// fit beside it, also beside a wide (200 pt) notch.
    func testWithANotchNothingIsDrawnInTheBarsMiddleOnAnyPage() throws {
        for width in [185.0, 200.0] {
            let p = try island(notch: CGSize(width: width, height: 32))
            XCTAssertFalse(p.layout.menuInBar)
            everyPage(p) { page in
                guard let img = render(p) else { return XCTFail("no image, \(page)") }
                XCTAssertNil(
                    drawnRows(img, x: NotchGeometry.expandedSize.width / 2, half: width / 2),
                    "something under a \(Int(width)) pt notch, \(page)")
            }
        }
        // The check sees a centre widget when there is one.
        let bare = try island(notch: nil)
        bare.tab = .clipboard
        let img = try XCTUnwrap(render(bare))
        XCTAssertNotNil(drawnRows(img, x: NotchGeometry.expandedSize.width / 2, half: 20))
    }

    /// Without a notch the widget in the middle (sub-menu, search row,
    /// title) is exactly as tall as the two tab groups beside it.
    func testTheBarsMiddleIsAsTallAsTheTabGroups() throws {
        let p = try island(notch: nil)
        everyPage(p) { page in
            guard let img = render(p) else { return XCTFail("no image, \(page)") }
            let mid = NotchGeometry.expandedSize.width / 2
            let left = drawnRows(img, x: NotchGeometry.expandedEar + 11 + 20, half: 1)
            let right = drawnRows(img, x: NotchGeometry.expandedSize.width - NotchGeometry.expandedEar - 11 - 20, half: 1)
            XCTAssertEqual(left.map { $0.count }, Int(NControl.bar * 2), "left group, \(page)")
            XCTAssertEqual(left, right, "right group, \(page)")
            if let center = drawnRows(img, x: mid, half: 1) {
                XCTAssertEqual(center, left, "middle widget, \(page)")
            }
        }
    }

    /// The open island panel sits near the top edge without touching it;
    /// beside a notch its content still starts below the camera.
    func testTheOpenIslandPanelSitsNearTheTopEdge() {
        let bare = NotchLayout(style: .island, notch: NotchGeometry.fallbackSize, hasNotch: false, menuBarHeight: 24)
        XCTAssertEqual(bare.top(for: .expanded), NotchGeometry.islandPanelTop)
        XCTAssertGreaterThan(NotchGeometry.islandPanelTop, 0, "not touching the edge")
        for h in [32.0, 37, 38] {
            let notched = NotchLayout(style: .island, notch: CGSize(width: 185, height: h), hasNotch: true)
            let top = notched.top(for: .expanded)
            XCTAssertGreaterThanOrEqual(top, NotchGeometry.islandPanelTop)
            XCTAssertGreaterThanOrEqual(
                top + NotchGeometry.islandHeaderHeight, h + NotchGeometry.islandPanelDrop, "content below a \(h) pt notch")
        }
    }
}
