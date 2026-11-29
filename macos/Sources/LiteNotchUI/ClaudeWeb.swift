import Foundation
import Security

/// Claude.ai accounts' usage limits, read with the session key the user
/// pasted in Settings › Agents (opt-in; nothing happens without a key).
///
/// The key lives only in the Keychain and in this file's requests: it is
/// never sent to the core, saved in the settings or shown. Requests go to
/// claude.ai only, over HTTPS, without cookies of their own, and are made
/// when the user comes to the Claude desktop app, adds an account or asks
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
        return list.compactMap { $0["uuid"] as? String }
            .filter { id in !id.isEmpty && id.count <= 64 && id.unicodeScalars.allSatisfy { $0.isASCII && (CharacterSet.alphanumerics.contains($0) || $0 == "-") } }
    }

    static let session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.httpCookieStorage = nil
        c.httpShouldSetCookies = false
        c.urlCache = nil
        c.timeoutIntervalForRequest = 10
        c.timeoutIntervalForResource = 20
        return URLSession(configuration: c)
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

    /// The usage answer's body for the account behind `key`, or why there is none.
    public static func fetch(key: String) async -> (body: String?, error: String?) {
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
    var fetch: (String) async -> (body: String?, error: String?) = ClaudeWeb.fetch(key:)
    var loadKey: (String) -> String? = ClaudeWebKeychain.load(account:)

    init(model: AppModel) { self.model = model }

    /// Main thread.
    public func refresh(_ ids: [String], force: Bool = false) {
        for id in ids where !running.contains(id) {
            if !force, let t = last[id], Date().timeIntervalSince(t) < 60 { continue }
            guard let key = loadKey(id) else {
                model?.send(.claudeWebUsage(account: id, body: nil, error: "No session key saved"))
                continue
            }
            running.insert(id)
            last[id] = Date()
            Task { @MainActor [weak self, fetch] in
                let r = await fetch(key)
                self?.running.remove(id)
                self?.model?.send(.claudeWebUsage(account: id, body: r.body, error: r.error))
            }
        }
    }

    /// The account the Claude desktop app uses.
    public func refreshActive() {
        guard let id = model?.view?.settings.agent.webActive else { return }
        refresh([id])
    }
}
