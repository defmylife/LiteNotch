import XCTest

@testable import LiteNotchUI

/// A peek's shape follows its own text in every layout, not only beside a
/// notch with nothing else showing.
final class PeekFitTests: XCTestCase {
    private let notch = CGSize(width: 185, height: 32)

    private func eye(_ line: String) -> CompactView {
        CompactView(kind: .nudge, title: "Eye break", value: line, endsAtMs: nil, totalSecs: nil, count: 0, peek: .eyeBreak)
    }

    private func layout(_ style: NotchStyle, hasNotch: Bool) -> NotchLayout {
        NotchLayout(style: style, notch: notch, hasNotch: hasNotch, menuBarHeight: 32)
    }

    /// With an agent waiting, the eye break kept fitted wings: the dot after
    /// the text, not the 141 + 141 of a fixed peek.
    func testPeekBesideNotchStaysFittedWithTheDot() {
        for style in [NotchStyle.attached, .island] {
            let l = layout(style, hasNotch: true)
            let plain = l.wings(for: ClosedContent(primary: eye("Blink")))
            let dotted = l.wings(for: ClosedContent(primary: eye("Blink"), waiting: true))
            XCTAssertEqual(dotted.left, plain.left, "\(style)")
            XCTAssertEqual(dotted.right, plain.right + NotchGeometry.waitingDotSpace, "\(style)")
            XCTAssertLessThan(dotted.right, 80, "\(style)")
        }
    }

    /// Without a notch, a short line makes a short row and a long one scrolls
    /// in at most `rowPeekTextMax`.
    func testPeekInARowIsAsWideAsItsLine() {
        for island in [false, true] {
            func row(_ line: String) -> CGFloat {
                NotchGeometry.rowWidth(for: ClosedContent(primary: eye(line)), island: island)
            }
            XCTAssertLessThan(row("Blink"), row("Look away"), "island \(island)")
            XCTAssertLessThan(row("Look away"), row(String(repeating: "Look away ", count: 10)), "island \(island)")
            XCTAssertEqual(
                NotchGeometry.rowValueWidth(eye(String(repeating: "x", count: 200))), NotchGeometry.rowPeekTextMax)
        }
    }
}
