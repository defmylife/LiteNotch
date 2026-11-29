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

    func testClaudeCodeLoginIsReadOnlyWhenUsable() {
        let tok = "sk-ant-oat01-" + String(repeating: "x", count: 30)
        func login(_ fields: String) -> Data { Data(#"{"claudeAiOauth":{"accessToken":"\#(tok)"\#(fields)}}"#.utf8) }
        XCTAssertEqual(ClaudeCodeLogin.parse(login(#","expiresAt":2000,"scopes":["user:inference","user:profile"]"#), nowMs: 1000).token, tok)
        XCTAssertNil(ClaudeCodeLogin.parse(login(#","expiresAt":1000"#), nowMs: 1000).token, "expired: Claude Code renews it, not us")
        XCTAssertNil(ClaudeCodeLogin.parse(login(#","scopes":["user:inference"]"#), nowMs: 0).token, "a setup token cannot read usage")
        XCTAssertNil(ClaudeCodeLogin.parse(Data("{}".utf8), nowMs: 0).token)
        let odd = Data(#"{"claudeAiOauth":{"accessToken":"\#(tok)\r\nX: y"}}"#.utf8)
        XCTAssertNil(ClaudeCodeLogin.parse(odd, nowMs: 0).token)
    }

    @MainActor
    func testLoginReadingWaitsThreeMinutesAndBacksOffAfterA429() async throws {
        let bridge = MockBridge()
        let app = AppModel(bridge: bridge)
        let r = app.claudeWeb
        var calls = 0
        var answer: (body: String?, error: String?, retryAfter: TimeInterval?) = (nil, "Anthropic asked to wait; trying again later", 0)
        r.fetchOAuth = { calls += 1; return answer }
        let t0 = Date()
        r.refreshOAuth(now: t0)
        try await Task.sleep(nanoseconds: 100_000_000)
        XCTAssertEqual(calls, 1)
        // retry-after 0 still waits the 5-minute minimum, even when forced.
        r.refreshOAuth(force: true, now: t0.addingTimeInterval(200))
        try await Task.sleep(nanoseconds: 100_000_000)
        XCTAssertEqual(calls, 1)
        answer = (#"{"five_hour":{"utilization":3}}"#, nil, nil)
        r.refreshOAuth(now: t0.addingTimeInterval(301))
        try await Task.sleep(nanoseconds: 100_000_000)
        XCTAssertEqual(calls, 2)
        r.refreshOAuth(now: t0.addingTimeInterval(400))
        try await Task.sleep(nanoseconds: 100_000_000)
        XCTAssertEqual(calls, 2, "3 minutes between readings")
        let sent = bridge.sentObjects.filter { $0["cmd"] as? String == "claude_oauth_usage" }
        XCTAssertEqual(sent.count, 2)
        XCTAssertFalse(sent.contains { "\($0)".contains("sk-ant") }, "the token never leaves the shell")
    }
}
