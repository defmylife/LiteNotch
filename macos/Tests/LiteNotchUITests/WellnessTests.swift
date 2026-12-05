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

final class WellnessModelTests: XCTestCase {
    func testTheCoresWellnessDecodes() throws {
        let vm = try fixture("wellness")
        let w = try XCTUnwrap(vm.wellness)
        XCTAssertEqual(w.today.bookend, .day)
        XCTAssertEqual(w.today.moodAm, 4)
        XCTAssertEqual(w.week.count, 7)
        XCTAssertEqual(w.series.count, 7)
        XCTAssertTrue(w.series.allSatisfy { $0.values.count == 14 })
        XCTAssertNotNil(w.today.prompt)
        XCTAssertEqual(w.today.questions.count, 3)
        XCTAssertEqual(vm.settings.wellness?.enabled, true)
        XCTAssertNotNil(WellnessText.noticed(w))
        XCTAssertNotNil(WellnessText.tryThis(w))
    }

    func testOffThereIsNoWellnessAndTheSettingStaysOut() throws {
        let vm = try fixture("idle")
        XCTAssertNil(vm.wellness)
        XCTAssertNil(vm.settings.wellness)
        XCTAssertEqual(vm.settings.wellnessConfig, .default)
        var s = vm.settings
        s.wellnessConfig.enabled = true
        XCTAssertEqual(s.wellness?.enabled, true)
        s.wellnessConfig.enabled = false
        XCTAssertNil(s.wellness, "back to the defaults, the key is left out again")
        let json = ShellCommand.setSettings(vm.settings).encode()
        XCTAssertFalse(json.contains("wellness"))
    }

    func testUnknownValuesFromANewerCoreDoNotFail() throws {
        let d = JSONDecoder()
        XCTAssertEqual(try d.decode([Bookend].self, from: Data(#"["noon"]"#.utf8)), [.unknown])
        XCTAssertEqual(try d.decode([WellnessTheme].self, from: Data(#"["x"]"#.utf8)), [.unknown])
        XCTAssertEqual(try d.decode([InsightKind].self, from: Data(#"["x"]"#.utf8)), [.unknown])
    }

    func testAutoShowsTheCheckInWhileDueAndTheWeekWhenNothingElseHasSomethingToShow() throws {
        let morning = try fixture("wellness-morning")
        XCTAssertEqual(HomeCardPick.card(morning, nowMs: 0), .reflect)
        XCTAssertEqual(HomeCardPick.pages(morning), [.reflect, .week, .media])
        let evening = try fixture("wellness-evening")
        XCTAssertEqual(HomeCardPick.card(evening, nowMs: 0), .reflect)
        let day = try fixture("wellness")
        XCTAssertEqual(HomeCardPick.card(day, nowMs: 0), .week)
        XCTAssertEqual(HomeCardPick.pages(day), [.week, .media])
        // A held page that is no longer due falls back.
        XCTAssertEqual(HomeCardPick.card(day, nowMs: 0, held: .reflect), .week)
        // Wellness off: as before.
        let idle = try fixture("idle")
        XCTAssertEqual(HomeCardPick.pages(idle), [.media])
        XCTAssertEqual(HomeCardPick.card(idle, nowMs: 0), .media)
        // A fixed choice is kept.
        var fixed = morning
        fixed.settings.day.homeCard = .media
        XCTAssertEqual(HomeCardPick.card(fixed, nowMs: 0), .media)
        XCTAssertEqual(CardPageDots.name(.reflect), "Check-in")
        XCTAssertEqual(CardPageDots.name(.week), "Your week")
    }

    func testNothingIsSentUntilSaveAndOnlyWhatWasGiven() {
        XCTAssertEqual(ReflectDraft.morning(mood: nil, text: "  "), [])
        XCTAssertEqual(ReflectDraft.morning(mood: 3, text: ""), [.wellnessMood(slot: .am, value: 3)])
        XCTAssertEqual(
            ReflectDraft.morning(mood: 4, text: " Walk "),
            [.wellnessMood(slot: .am, value: 4), .wellnessIntention("Walk")])
        XCTAssertEqual(ReflectDraft.evening(mood: nil, question: 2, text: "Sun"), [.wellnessReview(question: 2, text: "Sun")])
        XCTAssertEqual(ReflectDraft.evening(mood: 2, question: 0, text: ""), [.wellnessMood(slot: .pm, value: 2)])
    }

    func testTheCommandsHaveTheCoresWireFormat() {
        XCTAssertEqual(ShellCommand.wellnessMood(slot: .am, value: 3).encode(), #"{"cmd":"wellness_mood","slot":"am","value":3}"#)
        XCTAssertEqual(ShellCommand.wellnessIntention("x").encode(), #"{"cmd":"wellness_intention","text":"x"}"#)
        XCTAssertEqual(
            ShellCommand.wellnessReview(question: 1, text: "y").encode(),
            #"{"cmd":"wellness_review","question":1,"text":"y"}"#)
        XCTAssertEqual(ShellCommand.wellnessPromptNext.encode(), #"{"cmd":"wellness_prompt_next"}"#)
        XCTAssertEqual(ShellCommand.wellnessSkip(slot: .pm).encode(), #"{"cmd":"wellness_skip","slot":"pm"}"#)
        XCTAssertEqual(ShellCommand.wellnessCopyDiary.encode(), #"{"cmd":"wellness_copy_diary"}"#)
    }

    func testText() throws {
        XCTAssertEqual(WellnessText.duration(40 * 60_000), "40 min")
        XCTAssertEqual(WellnessText.duration(270 * 60_000), "4.5 h")
        XCTAssertEqual(WellnessText.value(52, unit: "min"), "52 min")
        XCTAssertEqual(WellnessText.value(3.1, unit: "/5"), "3.1/5")
        XCTAssertEqual(WellnessText.value(14, unit: ""), "14")
        XCTAssertEqual(WellnessText.plural(1, "break"), "1 break")
        XCTAssertEqual(WellnessText.plural(2, "app switch", "app switches"), "2 app switches")
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        cal.locale = Locale(identifier: "en_US")
        // Monday 2026-11-16 03:00 UTC.
        XCTAssertEqual(WellnessText.weekday(1_794_798_000_000, calendar: cal), "M")
        let t = try XCTUnwrap(try fixture("wellness").wellness?.today)
        let since = try XCTUnwrap(t.screenSinceMs)
        XCTAssertEqual(WellnessText.screenMs(t, nowMs: since + 60_000), t.screenMs + 60_000)
        XCTAssertEqual(WellnessText.screenMs(t, nowMs: since - 5), t.screenMs, "never less")
        let facts = WellnessText.facts(t, nowMs: since)
        XCTAssertEqual(facts.count, 6)
        XCTAssertTrue(facts[0].hasSuffix("at the screen"))
        for word in ["too ", "should", "score", "bad"] {
            XCTAssertFalse(facts.joined().lowercased().contains(word), word)
        }
    }

    func testFacesAndPlants() {
        XCTAssertEqual(MoodFace.curve(1), -1)
        XCTAssertEqual(MoodFace.curve(3), 0)
        XCTAssertEqual(MoodFace.curve(5), 1)
        XCTAssertEqual(MoodFace.curve(9), 1)
        XCTAssertEqual(PlantIcon.growth(0), .seed)
        XCTAssertEqual(PlantIcon.growth(4), .tree)
        XCTAssertEqual(PlantIcon.growth(-1), .seed)
        XCTAssertEqual(PlantIcon.growth(7), .tree)
    }

    func testTheChartScaleNeverDividesByZero() throws {
        let s = WellnessSeries(metric: "m", label: "M", unit: "", values: Array(repeating: 0, count: 14), average: 0)
        XCTAssertEqual(WellnessChart.top(s), 1)
        let w = try XCTUnwrap(try fixture("wellness").wellness)
        let screen = try XCTUnwrap(w.series.first { $0.metric == "screen" })
        XCTAssertGreaterThanOrEqual(WellnessChart.top(screen), screen.average)
    }
}

/// The four wellness views drawn off-screen, as `OffscreenViewTests` does:
/// each must come out the size it was given.
@MainActor
final class WellnessViewTests: XCTestCase {
    private var keep: [AppModel] = []

    private func draw<V: View>(_ view: V, _ what: String, size: CGSize, file: StaticString = #filePath, line: UInt = #line) {
        let renderer = ImageRenderer(content: view.frame(width: size.width, height: size.height))
        renderer.scale = 1
        XCTAssertEqual(renderer.nsImage?.size, size, what, file: file, line: line)
    }

    private func panel(_ name: String) throws -> (ViewModel, PanelState, MockBridge) {
        let bridge = MockBridge()
        let model = AppModel(bridge: bridge)
        let vm = try fixture(name)
        model.apply(vm)
        keep.append(model)
        return (vm, model.primary, bridge)
    }

    func testEachCardDraws() throws {
        let card = CGSize(width: 236, height: 190)
        let morning = try XCTUnwrap(try fixture("wellness-morning").wellness)
        let evening = try XCTUnwrap(try fixture("wellness-evening").wellness)
        let week = try XCTUnwrap(try fixture("wellness").wellness)
        let now = week.today.screenSinceMs ?? 0
        for snapshot in [true, false] {
            draw(
                CheckInCard(today: morning.today, send: { _ in }).environment(\.isSnapshot, snapshot),
                "check-in", size: card)
            draw(
                EveningReviewCard(today: evening.today, nowMs: now, send: { _ in }).environment(\.isSnapshot, snapshot),
                "evening", size: card)
            draw(WeekCard(wellness: week, nowMs: now) {}.environment(\.isSnapshot, snapshot), "week", size: card)
            draw(
                WellnessAnalyticsView(wellness: week, back: {}, send: { _ in }).environment(\.isSnapshot, snapshot),
                "numbers", size: CGSize(width: 560, height: 200))
        }
        var off = week
        off.series = []
        off.insights = []
        draw(WellnessAnalyticsView(wellness: off, back: {}, send: { _ in }), "numbers off", size: CGSize(width: 560, height: 200))
        draw(MoodPicker(selected: 3) { _ in }, "faces", size: CGSize(width: 160, height: 30))
        draw(PlantIcon(stage: 2), "plant", size: CGSize(width: 16, height: 16))
        draw(CopyForNotionButton(send: { _ in }), "copy", size: CGSize(width: 120, height: 24))
    }

    func testHomeShowsEachWellnessPage() throws {
        for name in ["wellness", "wellness-morning", "wellness-evening"] {
            let (vm, p, _) = try panel(name)
            draw(HomeTab(vm: vm, model: p).environment(\.isSnapshot, true), "Home, \(name)", size: CGSize(width: 560, height: 200))
            p.wellnessAnalytics = true
            draw(HomeTab(vm: vm, model: p).environment(\.isSnapshot, true), "numbers, \(name)", size: CGSize(width: 560, height: 200))
        }
    }

    func testSettingsDayDrawsTheWellnessSwitches() throws {
        let (vm, p, _) = try panel("wellness")
        p.settingsSection = .day
        draw(SettingsTab(vm: vm, model: p).environment(\.isSnapshot, true), "Settings › Day", size: CGSize(width: 560, height: 200))
    }
}
