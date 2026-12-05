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
        // The fixtures have day progress and the gauges on too; without
        // them the wellness pages are all there is.
        func bare(_ name: String) throws -> ViewModel {
            var vm = try fixture(name)
            vm.day = nil
            vm.body = nil
            return vm
        }
        let full = try fixture("wellness")
        XCTAssertEqual(HomeCardPick.pages(full), [.day, .body, .week, .media])
        XCTAssertEqual(HomeCardPick.card(full, nowMs: 0), .day)
        let morning = try bare("wellness-morning")
        XCTAssertEqual(HomeCardPick.card(morning, nowMs: 0), .reflect)
        XCTAssertEqual(HomeCardPick.pages(morning), [.reflect, .week, .media])
        let evening = try bare("wellness-evening")
        XCTAssertEqual(HomeCardPick.card(evening, nowMs: 0), .reflect)
        let day = try bare("wellness")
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
            draw(WeekCard(wellness: week, nowMs: now).environment(\.isSnapshot, snapshot), "week", size: card)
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

    func testEachWidePageCardDraws() throws {
        let vm = try fixture("wellness")
        let w = try XCTUnwrap(vm.wellness)
        let day = try XCTUnwrap(vm.day)
        let gauges = try XCTUnwrap(vm.body)
        let now = w.today.screenSinceMs ?? 0
        var picked = try XCTUnwrap(try fixture("wellness-morning").wellness).today
        picked.moodAm = 3
        var bare = w.today
        bare.intention = nil
        bare.moodAm = nil
        let left = CGSize(width: 342, height: 220)
        let right = CGSize(width: 198, height: 104)
        for snapshot in [true, false] {
            draw(WellnessDayCard(day: day, config: vm.settings.day, today: w.today).environment(\.isSnapshot, snapshot), "day", size: left)
            draw(
                WellnessDayCard(day: day, config: vm.settings.day, today: bare).environment(\.isSnapshot, snapshot), "day, nothing written",
                size: left)
            draw(CheckInCard(today: picked, send: { _ in }).environment(\.isSnapshot, snapshot), "check-in, a face picked", size: left)
            draw(
                GaugeBarsCard(gauges: gauges, note: "Gauges start at half each morning").environment(\.isSnapshot, snapshot), "gauges",
                size: right)
            draw(DecisionsCard(wellness: w).environment(\.isSnapshot, snapshot), "decisions", size: right)
            draw(
                DayStartCard(day: day, config: vm.settings.day, today: w.today).environment(\.isSnapshot, snapshot), "day start",
                size: right)
            draw(DayStartCard(day: nil, config: vm.settings.day, today: w.today).environment(\.isSnapshot, snapshot), "no day", size: right)
            draw(PlainlyCard(wellness: w, nowMs: now).environment(\.isSnapshot, snapshot), "plainly", size: CGSize(width: 180, height: 220))
            draw(NoticedCard(insight: WellnessText.noticed(w)), "noticed", size: right)
            draw(NoticedCard(insight: nil), "nothing noticed", size: right)
            draw(TryThisCard(insight: WellnessText.tryThis(w)) {}, "try this", size: right)
            draw(TryThisCard(insight: nil) {}, "nothing to try", size: right)
        }
        var lone = w
        lone.insights = []
        draw(
            WellnessAnalyticsView(wellness: lone, back: {}, send: { _ in }), "numbers, no suggestions",
            size: CGSize(width: 552, height: 220))
        draw(CardLabel("This week", color: NT.accentText, strong: true), "label", size: CGSize(width: 100, height: 14))
    }

    func testHomeShowsTheWeekPageWithItsCards() throws {
        let (vm, p, _) = try panel("wellness")
        var week = vm
        week.day = nil
        week.body = nil
        draw(HomeTab(vm: week, model: p).environment(\.isSnapshot, true), "Home, week", size: CGSize(width: 552, height: 220))
        p.showHomeCard(.body, from: .day)
        draw(HomeTab(vm: vm, model: p).environment(\.isSnapshot, true), "Home, gauges with the list", size: CGSize(width: 552, height: 220))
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

    // MARK: Home's wide pages (v2)

    func testDecisionPartsCountApprovalsAnswersAndPlans() {
        let d = WellnessDecisions(allow: 6, deny: 2, pass: 1, answers: 3, plans: 1)
        XCTAssertEqual(WellnessHomeText.decisionParts(d), "9 approvals \u{b7} 3 answers \u{b7} 1 plan")
    }

    func testOfficeHoursAreTheSettingNotATimeZone() {
        XCTAssertEqual(WellnessHomeText.clock(600), "10:00")
        XCTAssertEqual(WellnessHomeText.clock(-5), "00:00")
        var c = DayConfig.default
        c.startMin = 9 * 60 + 30
        XCTAssertEqual(WellnessHomeText.hours(c), "09:30 \u{2013} 18:00")
    }

    func testWateredSaysOnceAndNotYet() {
        XCTAssertEqual(WellnessHomeText.watered(0), "not watered yet")
        XCTAssertEqual(WellnessHomeText.watered(1), "watered once")
        XCTAssertEqual(WellnessHomeText.watered(6), "watered 6 times")
    }

    func testBusyDecisionDayIsOverOnePointThreeTimesTheAverage() throws {
        var w = try XCTUnwrap(try fixture("wellness").wellness)
        let i = try XCTUnwrap(w.series.firstIndex { $0.metric == "decisions" })
        w.series[i].average = 10
        w.today.decisionsTotal = 13
        XCTAssertFalse(WellnessHomeText.busyDecisions(w))
        XCTAssertEqual(WellnessHomeText.plainlyNote(w), "Facts go to the diary with your review.")
        w.today.decisionsTotal = 14
        XCTAssertTrue(WellnessHomeText.busyDecisions(w))
        XCTAssertTrue(WellnessHomeText.plainlyNote(w).hasPrefix("Busy decision day."))
        w.series = []
        XCTAssertFalse(WellnessHomeText.busyDecisions(w), "no numbers, no average, no claim")
    }

    func testTodaysValueAndTopic() {
        let mood = WellnessSeries(metric: "mood", label: "Mood", unit: "/5", values: [3, 4], average: 3.5)
        XCTAssertEqual(WellnessHomeText.today(mood), "Good")
        let none = WellnessSeries(metric: "mood", label: "Mood", unit: "/5", values: [3, 0], average: 3)
        XCTAssertEqual(WellnessHomeText.today(none), "\u{2013}")
        let screen = WellnessSeries(metric: "screen", label: "Screen time", unit: "min", values: [90], average: 90)
        XCTAssertEqual(WellnessHomeText.today(screen), "1.5 h")
        let sit = WellnessInsight(id: "long_sitting", kind: .suggestion, text: "", why: "", source: "")
        XCTAssertEqual(WellnessHomeText.topic(sit), "Body")
        let seen = WellnessInsight(id: "mood_screen", kind: .noticed, text: "", why: "", source: "")
        XCTAssertEqual(WellnessHomeText.topic(seen), "Noticed")
    }

    func testWellnessPagesAreWideAndTheOthersKeepTheList() throws {
        let vm = try fixture("wellness")
        XCTAssertEqual(WellnessLayout.wideCard(.day, vm), 342)
        XCTAssertEqual(WellnessLayout.wideCard(.week, vm), 342)
        XCTAssertNil(WellnessLayout.wideCard(.media, vm))
        XCTAssertNil(WellnessLayout.wideCard(.body, vm))
        XCTAssertEqual(WellnessLayout.wideCard(.reflect, try fixture("wellness-evening")), 360)
        var off = vm
        off.wellness = nil
        XCTAssertNil(WellnessLayout.wideCard(.day, off), "wellness off: Home as before")
    }
}
