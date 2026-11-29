import Foundation
import Security

/// Claude.ai accounts' usage limits, read with the session key the user
/// pasted in Settings › Agents (opt-in; nothing happens without a key).
///
/// The key lives only in the Keychain and in this file's requests: it is
/// never sent to the core, saved in the settings or shown. Requests go to
/// claude.ai only, over HTTPS, without cookies of their own, and are made
/// when the user comes to Claude Desktop, adds an account or asks
/// for a refresh; never on a timer. The core gets the answer's body and
/// does all the reading (`usage::parse_claude_web`). The interface is
/// claude.ai's own and undocumented, so it may stop working.
public enum ClaudeWeb {
    public static let host = "claude.ai"
    static let maxBody = 64 * 1024

    /// The key as pasted, either bare or as `sessionKey=…`; nil unless it
    /// looks like one (a cookie value, nothing that could add a header).
    public static func cleanKey(_ raw: String) -> String? {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("sessionKey=") { s.removeFirst("sessionKey=".count) }
        if let semi = s.firstIndex(of: ";") { s = String(s[..<semi]) }
        let ok = s.unicodeScalars.allSatisfy { CharacterSet.alphanumerics.contains($0) && $0.isASCII || $0 == "-" || $0 == "_" }
        return ok && (20...512).contains(s.count) ? s : nil
    }

    /// An organization id from claude.ai, accepted only in its plain form
    /// so it can go into a URL path.
    static func orgIds(_ data: Data) -> [String] {
        guard let list = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return [] }
        return list.compactMap { $0["uuid"] as? String }.filter(plainId)
    }

    /// Letters, digits and `-` only, 1 to 64 characters: safe in a URL path.
    static func plainId(_ id: String) -> Bool {
        !id.isEmpty && id.count <= 64
            && id.unicodeScalars.allSatisfy { $0.isASCII && (CharacterSet.alphanumerics.contains($0) || $0 == "-") }
    }

    static let session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.httpCookieStorage = nil
        c.httpShouldSetCookies = false
        c.urlCache = nil
        c.timeoutIntervalForRequest = 10
        c.timeoutIntervalForResource = 20
        return URLSession(configuration: c, delegate: NoRedirects(), delegateQueue: nil)
    }()

    private static func get(_ path: String, key: String) async -> (Int, Data)? {
        guard let url = URL(string: "https://\(host)\(path)") else { return nil }
        var r = URLRequest(url: url)
        r.setValue("sessionKey=\(key)", forHTTPHeaderField: "Cookie")
        r.setValue("application/json", forHTTPHeaderField: "Accept")
        guard let (data, response) = try? await session.data(for: r),
              let http = response as? HTTPURLResponse,
              http.url?.host == host, http.url?.scheme == "https",
              data.count <= maxBody
        else { return nil }
        return (http.statusCode, data)
    }

    /// The usage answer's body for the account behind `key`, or why there
    /// is none. `org`: the organization to ask first (the one Claude Desktop
    /// uses), when known.
    public static func fetch(key: String, org: String? = nil) async -> (body: String?, error: String?) {
        if let org, let (s, body) = await get("/api/organizations/\(org)/usage", key: key), s == 200,
           let text = String(data: body, encoding: .utf8), text.contains("five_hour") || text.contains("limits") {
            return (text, nil)
        }
        guard let (status, data) = await get("/api/organizations", key: key) else {
            return (nil, "Could not reach claude.ai")
        }
        if status == 401 || status == 403 { return (nil, "Session key expired or not accepted") }
        guard status == 200 else { return (nil, "claude.ai answered \(status)") }
        // An account can belong to several organizations; the one with a
        // subscription is the one whose usage answer has the windows.
        for org in orgIds(data).prefix(4) {
            if let (s, body) = await get("/api/organizations/\(org)/usage", key: key), s == 200,
               let text = String(data: body, encoding: .utf8), text.contains("five_hour") {
                return (text, nil)
            }
        }
        return (nil, "No usage limits on this account")
    }
}

/// Refuses every redirect. The requests carry a session key or a token in
/// their headers; following a redirect could send it to another host before
/// the answer's host is checked. A redirect is returned as the answer
/// instead, and its status is reported as an error.
/// Unit-tested only: neither server has been seen to redirect.
final class NoRedirects: NSObject, URLSessionTaskDelegate {
    func urlSession(
        _ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void
    ) {
        completionHandler(nil)
    }
}

/// Claude Code's own login, used read-only to ask Anthropic's usage
/// endpoint for the terminal account's limits (opt-in, Settings › Agents).
/// The status line gives them only while a session is busy, and drops the
/// 5-hour window once it resets; this fills the gaps.
///
/// The token is read with Apple's `security` tool from Claude Code's
/// Keychain item (so macOS asks about `security`, once, not about each
/// LiteNotch build), kept in memory for one request, never sent to the
/// core, and never renewed: renewing it would sign Claude Code out. An
/// expired token waits for Claude Code to renew it. Requests go to
/// api.anthropic.com only. The endpoint is undocumented.
public enum ClaudeCodeLogin {
    public static let host = "api.anthropic.com"
    static let service = "Claude Code-credentials"

    /// The access token in Claude Code's saved login, or why there is none.
    static func parse(_ data: Data, nowMs: Int) -> (token: String?, error: String?) {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let login = obj["claudeAiOauth"] as? [String: Any],
              let token = login["accessToken"] as? String
        else { return (nil, "Claude Code\u{2019}s login is not in a known form") }
        if let expires = (login["expiresAt"] as? NSNumber)?.int64Value, expires <= Int64(nowMs) {
            return (nil, "Claude Code\u{2019}s login expired; it renews on its next request")
        }
        if let scopes = login["scopes"] as? [String], !scopes.contains("user:profile") {
            return (nil, "This Claude Code login cannot read usage")
        }
        let plain = token.unicodeScalars.allSatisfy {
            $0.isASCII && (CharacterSet.alphanumerics.contains($0) || $0 == "-" || $0 == "_" || $0 == ".")
        }
        guard plain, (20...4096).contains(token.count) else { return (nil, "Claude Code\u{2019}s login is not in a known form") }
        return (token, nil)
    }

    static func readToken() -> (token: String?, error: String?) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/security")
        p.arguments = ["find-generic-password", "-s", service, "-w"]
        let out = Pipe()
        p.standardOutput = out
        p.standardError = FileHandle.nullDevice
        do { try p.run() } catch { return (nil, "Could not read Claude Code\u{2019}s login") }
        let data = out.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        guard p.terminationStatus == 0 else { return (nil, "Claude Code\u{2019}s login is not in the Keychain") }
        return parse(data, nowMs: Int(Date().timeIntervalSince1970 * 1000))
    }

    /// The usage answer's body, or why there is none; `retryAfter` when
    /// asked to wait (429).
    public static func fetch() async -> (body: String?, error: String?, retryAfter: TimeInterval?) {
        let read = await Task.detached { readToken() }.value
        guard let token = read.token else { return (nil, read.error, nil) }
        guard let url = URL(string: "https://\(host)/api/oauth/usage") else { return (nil, "Bad address", nil) }
        var r = URLRequest(url: url)
        r.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        r.setValue("oauth-2025-04-20", forHTTPHeaderField: "anthropic-beta")
        r.setValue("application/json", forHTTPHeaderField: "Accept")
        guard let (data, response) = try? await ClaudeWeb.session.data(for: r),
              let http = response as? HTTPURLResponse, http.url?.host == host
        else { return (nil, "Could not reach Anthropic", nil) }
        switch http.statusCode {
        case 200 where data.count <= ClaudeWeb.maxBody:
            return (String(data: data, encoding: .utf8), nil, nil)
        case 429:
            let wait = Double(http.value(forHTTPHeaderField: "Retry-After") ?? "") ?? 0
            return (nil, "Anthropic asked to wait; trying again later", wait)
        case 401, 403:
            return (nil, "Claude Code\u{2019}s login was not accepted", nil)
        default:
            return (nil, "Anthropic answered \(http.statusCode)", nil)
        }
    }
}

/// One Keychain item per account (service `dev.litenotch.claude-web`).
/// An ad-hoc signed build is a new app to the Keychain after each rebuild,
/// so macOS may ask once more whether LiteNotch may read the key.
public enum ClaudeWebKeychain {
    static let service = "dev.litenotch.claude-web"

    private static func query(_ account: String) -> [CFString: Any] {
        [kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: account]
    }

    @discardableResult
    public static func save(_ key: String, account: String) -> Bool {
        delete(account: account)
        var q = query(account)
        q[kSecValueData] = Data(key.utf8)
        q[kSecAttrAccessible] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        q[kSecAttrLabel] = "LiteNotch Claude.ai session key"
        return SecItemAdd(q as CFDictionary, nil) == errSecSuccess
    }

    public static func load(account: String) -> String? {
        var q = query(account)
        q[kSecReturnData] = true
        q[kSecMatchLimit] = kSecMatchLimitOne
        var out: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let data = out as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    public static func delete(account: String) {
        SecItemDelete(query(account) as CFDictionary)
    }
}

/// Reads accounts when asked, at most once a minute each unless forced.
public final class ClaudeWebRefresher {
    private weak var model: AppModel?
    private var last: [String: Date] = [:]
    private var running: Set<String> = []
    /// Swapped in tests.
    var fetch: (String, String?) async -> (body: String?, error: String?) = ClaudeWeb.fetch(key:org:)
    /// The session key (and organization) for an account: Claude Desktop's
    /// own sign-in, read fresh each time, or a pasted key from the Keychain.
    var loadKey: (String) -> (key: String?, org: String?, error: String?) = { id in
        if id == ClaudeAppSignIn.accountId { return ClaudeAppSignIn.read() }
        return ClaudeWebKeychain.load(account: id).map { ($0, nil, nil) } ?? (nil, nil, "No session key saved")
    }

    init(model: AppModel) { self.model = model }

    /// Main thread.
    public func refresh(_ ids: [String], force: Bool = false) {
        for id in ids where !running.contains(id) {
            if !force, let t = last[id], Date().timeIntervalSince(t) < 60 { continue }
            running.insert(id)
            last[id] = Date()
            Task { @MainActor [weak self, fetch, loadKey] in
                // Off the main thread: `security` may wait for the user.
                let login = await Task.detached { loadKey(id) }.value
                guard let key = login.key else {
                    self?.running.remove(id)
                    self?.model?.send(.claudeWebUsage(account: id, body: nil, error: login.error ?? "No session key saved"))
                    return
                }
                let r = await fetch(key, login.org)
                self?.running.remove(id)
                self?.model?.send(.claudeWebUsage(account: id, body: r.body, error: r.error))
            }
        }
    }

    // MARK: Claude Code's login

    private var oauthLast: Date?
    private var oauthBlockedUntil: Date?
    private var oauthBackoff: TimeInterval = 300
    private var oauthRunning = false
    /// Swapped in tests.
    var fetchOAuth: () async -> (body: String?, error: String?, retryAfter: TimeInterval?) = ClaudeCodeLogin.fetch

    /// At most once every 3 minutes; after a 429 not before the wait is
    /// over (at least 5 minutes, doubling to 30), even when forced. The
    /// backoff is unit-tested only: no real 429 has been seen yet.
    public func refreshOAuth(force: Bool = false, now: Date = Date()) {
        guard !oauthRunning else { return }
        if let until = oauthBlockedUntil, now < until { return }
        if !force, let t = oauthLast, now.timeIntervalSince(t) < 180 { return }
        oauthRunning = true
        oauthLast = now
        Task { @MainActor [weak self, fetchOAuth] in
            let r = await fetchOAuth()
            guard let self else { return }
            self.oauthRunning = false
            if let wait = r.retryAfter {
                self.oauthBlockedUntil = now.addingTimeInterval(max(wait, self.oauthBackoff))
                self.oauthBackoff = min(self.oauthBackoff * 2, 1800)
            } else if r.body != nil {
                self.oauthBackoff = 300
            }
            self.model?.send(.claudeOauthUsage(body: r.body, error: r.error))
        }
    }

    /// An app came to the front. The Claude desktop app: read its
    /// Claude.ai account. A terminal running a Claude Code session, with
    /// the login reading on: read it unless the status line has both
    /// windows, current, from the last 3 minutes.
    public func appCameForward(_ bundleId: String?) {
        guard let bundleId, let vm = model?.view else { return }
        if bundleId == "com.anthropic.claudefordesktop" {
            refreshActive()
            return
        }
        let agent = vm.settings.agent
        let latest = vm.agents.sessions.filter { $0.app == bundleId && $0.status != .ended }
            .max { $0.lastEventMs < $1.lastEventMs }
        let claude = latest.map { !$0.id.contains(":") } ?? Self.terminalApps.contains(bundleId)
        guard agent.oauthUsage, agent.usageGauges, claude else { return }
        let now = Int(Date().timeIntervalSince1970 * 1000)
        let current = [vm.usage.fiveHour, vm.usage.sevenDay].allSatisfy { ($0?.resetsAtMs ?? 0) > now }
        if !(current && now - vm.usage.updatedMs < 180_000) { refreshOAuth() }
    }

    /// Mirrors `state::TERMINAL_APPS` (checked by `ParityTests`).
    public static let terminalApps: [String] = [
        "com.apple.Terminal", "com.googlecode.iterm2", "com.mitchellh.ghostty", "com.github.wez.wezterm",
        "dev.warp.Warp-Stable", "net.kovidgoyal.kitty", "org.alacritty", "co.zeit.hyper",
        "com.microsoft.VSCode", "com.todesktop.230313mzl4w4u92", "dev.zed.Zed", "com.jetbrains.intellij",
    ]

    /// The account Claude Desktop uses.
    public func refreshActive() {
        guard let id = model?.view?.settings.agent.webActive else { return }
        refresh([id])
    }
}
