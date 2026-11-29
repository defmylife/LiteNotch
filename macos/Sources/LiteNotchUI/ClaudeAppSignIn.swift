import CommonCrypto
import Foundation
import SQLite3

/// The Claude desktop app's own claude.ai sign-in, read from its cookie
/// store when the user chose "Use Claude Desktop's sign-in" (Settings ›
/// Agents). Nothing to paste, and it follows the account the app is signed
/// in to.
///
/// Like any Chromium-based app, Claude keeps its cookies in
/// `~/Library/Application Support/Claude/Cookies`, each value encrypted with
/// a key held in the Keychain item `Claude Safe Storage`. That key is read
/// with Apple's `security` tool (macOS asks once whether `security` may),
/// the database is opened read-only, and only two cookies for claude.ai are
/// decrypted: `sessionKey` and `lastActiveOrg` (the organization the app
/// uses). They stay in memory for one request; nothing is stored.
public enum ClaudeAppSignIn {
    /// The account id that means "Claude Desktop's sign-in".
    public static let accountId = "claude-app"
    static let safeStorage = "Claude Safe Storage"

    static var cookiesPath: String {
        NSHomeDirectory() + "/Library/Application Support/Claude/Cookies"
    }

    public static func read() -> (key: String?, org: String?, error: String?) {
        guard FileManager.default.fileExists(atPath: cookiesPath) else {
            return (nil, nil, "Claude Desktop is not signed in on this Mac")
        }
        guard let secret = securityPassword(service: safeStorage) else {
            return (nil, nil, "LiteNotch was not allowed to read Claude Desktop\u{2019}s sign-in")
        }
        guard let rows = cookies(path: cookiesPath) else {
            return (nil, nil, "Could not open Claude Desktop\u{2019}s cookies")
        }
        let key = rows.cookies["sessionKey"].flatMap { decrypt($0, password: secret, version: rows.version) }
            .flatMap(ClaudeWeb.cleanKey)
        let org = rows.cookies["lastActiveOrg"].flatMap { decrypt($0, password: secret, version: rows.version) }
            .flatMap { ClaudeWeb.plainId($0) ? $0 : nil }
        guard let key else { return (nil, nil, "Claude Desktop is not signed in to claude.ai") }
        return (key, org, nil)
    }

    /// A Keychain password read with Apple's `security` tool.
    static func securityPassword(service: String) -> String? {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/security")
        p.arguments = ["find-generic-password", "-s", service, "-w"]
        let out = Pipe()
        p.standardOutput = out
        p.standardError = FileHandle.nullDevice
        do { try p.run() } catch { return nil }
        let data = out.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        guard p.terminationStatus == 0 else { return nil }
        let s = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .newlines)
        return s?.isEmpty == false ? s : nil
    }

    /// The two cookies' encrypted values and the database's version.
    static func cookies(path: String) -> (cookies: [String: Data], version: Int)? {
        let uri = URL(fileURLWithPath: path).absoluteString + "?mode=ro&immutable=1"
        var db: OpaquePointer?
        guard sqlite3_open_v2(uri, &db, SQLITE_OPEN_READONLY | SQLITE_OPEN_URI, nil) == SQLITE_OK else {
            sqlite3_close(db)
            return nil
        }
        defer { sqlite3_close(db) }
        var version = 0
        var stmt: OpaquePointer?
        if sqlite3_prepare_v2(db, "SELECT value FROM meta WHERE key = 'version'", -1, &stmt, nil) == SQLITE_OK,
            sqlite3_step(stmt) == SQLITE_ROW, let v = sqlite3_column_text(stmt, 0)
        {
            version = Int(String(cString: v)) ?? 0
        }
        sqlite3_finalize(stmt)
        let sql =
            "SELECT name, encrypted_value FROM cookies WHERE host_key IN ('.claude.ai', 'claude.ai') "
            + "AND name IN ('sessionKey', 'lastActiveOrg') ORDER BY expires_utc DESC"
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return nil }
        defer { sqlite3_finalize(stmt) }
        var found: [String: Data] = [:]
        while sqlite3_step(stmt) == SQLITE_ROW {
            guard let n = sqlite3_column_text(stmt, 0), let blob = sqlite3_column_blob(stmt, 1) else { continue }
            let name = String(cString: n)
            if found[name] == nil {
                found[name] = Data(bytes: blob, count: Int(sqlite3_column_bytes(stmt, 1)))
            }
        }
        return (found, version)
    }

    /// Chromium's macOS cookie encryption: `v10`, then AES-128-CBC with a
    /// key from PBKDF2-SHA1(password, "saltysalt", 1003) and an IV of 16
    /// spaces. From database version 24 the plain text starts with the
    /// SHA-256 of the cookie's domain (32 bytes), which is dropped.
    static func decrypt(_ blob: Data, password: String, version: Int) -> String? {
        guard blob.count > 3, blob.prefix(3) == Data("v10".utf8) else { return nil }
        let body = blob.dropFirst(3)
        var key = [UInt8](repeating: 0, count: kCCKeySizeAES128)
        let salt = Array("saltysalt".utf8)
        let derived = password.withCString { pw in
            CCKeyDerivationPBKDF(
                CCPBKDFAlgorithm(kCCPBKDF2), pw, strlen(pw), salt, salt.count,
                CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA1), 1003, &key, key.count)
        }
        guard derived == kCCSuccess else { return nil }
        let iv = [UInt8](repeating: 0x20, count: kCCBlockSizeAES128)
        var out = [UInt8](repeating: 0, count: body.count + kCCBlockSizeAES128)
        var moved = 0
        let status = body.withUnsafeBytes { input in
            CCCrypt(
                CCOperation(kCCDecrypt), CCAlgorithm(kCCAlgorithmAES), CCOptions(kCCOptionPKCS7Padding),
                key, key.count, iv, input.baseAddress, body.count, &out, out.count, &moved)
        }
        guard status == kCCSuccess else { return nil }
        var plain = Array(out.prefix(moved))
        if version >= 24 {
            guard plain.count > 32 else { return nil }
            plain.removeFirst(32)
        }
        return String(bytes: plain, encoding: .utf8)
    }
}
