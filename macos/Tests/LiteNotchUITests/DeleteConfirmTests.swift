import AppKit
import SwiftUI
import XCTest

@testable import LiteNotchUI

private func fixture(_ name: String) throws -> ViewModel {
    let url = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Fixtures/\(name).json")
    return try ViewModel.decode(Data(contentsOf: url))
}

/// D10: nothing stored is deleted without a question that says what goes and
/// that it cannot be undone. D9: Export… sends only the path the user chose.
@MainActor
final class DeleteConfirmTests: XCTestCase {
    private var keep: [AppModel] = []

    private func panel(_ name: String) throws -> (ViewModel, PanelState, MockBridge) {
        let bridge = MockBridge()
        let model = AppModel(bridge: bridge)
        let vm = try fixture(name)
        model.apply(vm)
        keep.append(model)
        return (vm, model.primary, bridge)
    }

    func testEveryQuestionSaysWhatGoesAndThatItCannotBeUndone() {
        let all: [(String, String)] = [
            DeleteText.analyticsClear(uses: 12), DeleteText.analyticsOff(uses: 1),
            DeleteText.wellness(days: 30), DeleteText.clipboard(count: 3), DeleteText.clipboard(count: nil),
            DeleteText.inbox(count: 2), DeleteText.clipsOnQuit(count: 5), DeleteText.historyShrink(drop: 10),
            DeleteText.event(title: "Exam", recurring: true),
        ]
        for (title, detail) in all {
            XCTAssertTrue(title.hasSuffix("?"), title)
            XCTAssertTrue(detail.hasSuffix("This cannot be undone."), detail)
        }
        XCTAssertTrue(DeleteText.analyticsClear(uses: 1).1.contains("1 use in"))
        XCTAssertTrue(DeleteText.wellness(days: 30).1.contains("30 days"))
        XCTAssertTrue(DeleteText.clipboard(count: nil).1.contains("every item"))
        XCTAssertTrue(DeleteText.event(title: "Exam", recurring: true).1.contains("other occurrences stay"))
        XCTAssertFalse(DeleteText.event(title: "Exam", recurring: false).1.contains("occurrences"))
        XCTAssertEqual(SettingsText.dropped(kept: 25, newSize: 20), 5)
        XCTAssertEqual(SettingsText.dropped(kept: 5, newSize: 20), 0)
        XCTAssertTrue(SettingsText.wellnessHistory(days: 0).contains("keeps"))
        XCTAssertTrue(SettingsText.wellnessHistory(days: 1).hasPrefix("1 day kept"))
    }

    func testNothingIsDeletedUntilTheQuestionIsAnswered() throws {
        let (_, p, bridge) = try panel("wellness")
        var ran = 0
        p.ask(DeleteConfirm(DeleteText.wellness(days: 3)) { ran += 1 })
        XCTAssertNotNil(p.deleteConfirm)
        XCTAssertEqual(ran, 0)
        p.answerDelete(false)
        XCTAssertNil(p.deleteConfirm)
        XCTAssertEqual(ran, 0, "Cancel deletes nothing")
        p.ask(DeleteConfirm(DeleteText.wellness(days: 3)) { p.send(.wellnessClear) })
        p.answerDelete(true)
        XCTAssertEqual(bridge.sent.last, #"{"cmd":"wellness_clear"}"#)
        p.answerDelete(true)
        XCTAssertEqual(bridge.sent.filter { $0.contains("wellness_clear") }.count, 1, "answered once")
    }

    func testClosingThePanelCancelsTheQuestion() throws {
        let (_, p, _) = try panel("wellness")
        p.open()
        p.ask(DeleteConfirm(DeleteText.inbox(count: 1)) {})
        p.close()
        XCTAssertNil(p.deleteConfirm)
    }

    func testExportSendsOnlyThePathTheUserChose() throws {
        let (_, p, bridge) = try panel("wellness")
        var suggested: [String] = []
        var answer: URL? = nil
        p.chooseFile = { name, done in
            suggested.append(name)
            done(answer)
        }
        p.export(.wellness, includeText: true)
        XCTAssertFalse(bridge.sent.contains { $0.contains("export_csv") }, "cancelled: nothing")
        answer = URL(fileURLWithPath: "/Users/me/Desktop/w.csv")
        p.export(.wellness, includeText: true)
        p.export(.analytics)
        let exports = bridge.sent.filter { $0.contains("export_csv") }
        XCTAssertEqual(exports.count, 2)
        let first = try JSONSerialization.jsonObject(with: Data(exports[0].utf8)) as? [String: Any]
        XCTAssertEqual(first?["kind"] as? String, "wellness")
        XCTAssertEqual(first?["path"] as? String, "/Users/me/Desktop/w.csv")
        XCTAssertEqual(first?["include_text"] as? Bool, true)
        XCTAssertTrue(exports[1].contains(#""kind":"analytics""#))
        XCTAssertTrue(suggested[0].hasPrefix("LiteNotch wellness ") && suggested[0].hasSuffix(".csv"))
        XCTAssertTrue(suggested[2].hasPrefix("LiteNotch usage statistics "))
        let day = Date(timeIntervalSince1970: 1_794_787_200)
        XCTAssertTrue(ExportName.suggested(.wellness, today: day).hasSuffix("2026-11-16.csv"))
    }

    func testWellnessKeptDecodesAndIsZeroWhenLeftOut() throws {
        XCTAssertEqual(try fixture("idle").wellnessKept, 0)
        var json =
            try JSONSerialization.jsonObject(
                with: try Data(
                    contentsOf: URL(fileURLWithPath: #filePath)
                        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
                        .appendingPathComponent("Fixtures/idle.json"))) as! [String: Any]
        json["wellness_kept"] = 9
        let vm = try ViewModel.decode(try JSONSerialization.data(withJSONObject: json))
        XCTAssertEqual(vm.wellnessKept, 9)
    }

    func testTheQuestionAndTheTabsThatAskDraw() throws {
        let size = CGSize(width: 560, height: 200)
        let card = DeleteConfirmCard(
            question: DeleteConfirm(DeleteText.wellness(days: 30)) {}, cancel: {}, confirm: {})
        let renderer = ImageRenderer(content: card.frame(width: size.width, height: size.height))
        renderer.scale = 1
        XCTAssertEqual(renderer.nsImage?.size, size)
        let (vm, p, _) = try panel("wellness")
        for section in [SettingsSection.privacy, .clipboard, .day] {
            p.settingsSection = section
            let r = ImageRenderer(
                content: SettingsTab(vm: vm, model: p).environment(\.isSnapshot, true)
                    .frame(width: size.width, height: size.height))
            r.scale = 1
            XCTAssertEqual(r.nsImage?.size, size, "\(section)")
        }
        p.ask(DeleteConfirm(DeleteText.inbox(count: 2)) {})
        let root = ImageRenderer(
            content: InboxTab(vm: vm, model: p).frame(width: size.width, height: size.height))
        root.scale = 1
        XCTAssertEqual(root.nsImage?.size, size)
    }
}
