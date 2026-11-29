import XCTest

@testable import LiteNotchUI

final class ClaudeWebTests: XCTestCase {
    func testOnlyAPlainCookieValueIsTakenAsAKey() {
        let k = "sk-ant-sid01-" + String(repeating: "A", count: 40)
        XCTAssertEqual(ClaudeWeb.cleanKey("  \(k)\n"), k)
        XCTAssertEqual(ClaudeWeb.cleanKey("sessionKey=\(k); Path=/"), k)
        XCTAssertNil(ClaudeWeb.cleanKey("short"))
        XCTAssertNil(ClaudeWeb.cleanKey(k + "\r\nX-Evil: 1"), "nothing that could add a header")
        XCTAssertNil(ClaudeWeb.cleanKey(k + " é"))
    }

    func testOrganizationIdsMustBePlain() {
        let json = #"[{"uuid":"1b2c-3d"},{"uuid":"../admin"},{"name":"no id"},{"uuid":""}]"#
        XCTAssertEqual(ClaudeWeb.orgIds(Data(json.utf8)), ["1b2c-3d"])
        XCTAssertEqual(ClaudeWeb.orgIds(Data("{}".utf8)), [])
    }

    @MainActor
    func testRefreshSendsTheAnswerAndWaitsAMinuteUnlessForced() async throws {
        let bridge = MockBridge()
        let app = AppModel(bridge: bridge)
        var fetched = 0
        let r = app.claudeWeb
        r.loadKey = { $0 == "a" ? "key" : nil }
        r.fetch = { _ in fetched += 1; return (#"{"five_hour":{"utilization":1}}"#, nil) }
        r.refresh(["a", "b"])
        try await Task.sleep(nanoseconds: 100_000_000)
        r.refresh(["a"])
        try await Task.sleep(nanoseconds: 100_000_000)
        XCTAssertEqual(fetched, 1, "once a minute")
        r.refresh(["a"], force: true)
        try await Task.sleep(nanoseconds: 100_000_000)
        XCTAssertEqual(fetched, 2)
        let sent = bridge.sentObjects.filter { $0["cmd"] as? String == "claude_web_usage" }
        XCTAssertEqual(sent.count, 3)
        XCTAssertTrue(sent.contains { $0["account"] as? String == "b" && $0["error"] as? String == "No session key saved" })
        XCTAssertFalse(bridge.sentObjects.contains { "\($0)".contains("\"key\"") || $0.values.contains { "\($0)" == "key" } }, "the key is never sent")
    }
}
