import Foundation
import SQLite3

enum DouyinDestination: String, CaseIterable {
    case home = "抖音首页"
    case profile = "我的主页"
    case creator = "创作者中心"
    case live = "抖音直播"

    func url(secUID: String? = nil) -> URL? {
        switch self {
        case .home:
            return URL(string: "https://www.douyin.com/")
        case .profile:
            if let secUID, DouyinIdentity.validSecUID(secUID) {
                return URL(string: "https://www.douyin.com/user/" + secUID)
            }
            return URL(string: "https://www.douyin.com/user/self")
        case .creator:
            return URL(string: "https://creator.douyin.com/")
        case .live:
            return URL(string: "https://live.douyin.com/")
        }
    }
}

enum DouyinIdentity {
    enum State: String, Codable {
        case active = "已登录"
        case loggedInUnknown = "已登录 · 待核对昵称"
        case signedOut = "会话已过期"
        case missing = "未检测到登录"
    }

    struct ExtractedUser: Equatable {
        var nickname: String?
        var uniqueID: String?
        var uid: String?
        var secUID: String?
        var score: Int = 0

        var hasIdentity: Bool {
            nickname != nil || uniqueID != nil || uid != nil
        }

        mutating func merge(_ other: ExtractedUser) {
            if nickname == nil { nickname = other.nickname }
            if uniqueID == nil { uniqueID = other.uniqueID }
            if uid == nil { uid = other.uid }
            if secUID == nil { secUID = other.secUID }
            score = max(score, other.score)
        }
    }

    struct DetectionResult: Equatable {
        let state: State
        let nickname: String?
        let uniqueID: String?
        let uid: String?
        let secUID: String?
        let source: String
        let lastActivity: Date?
        let checkedAt: Date
        let blocked: Bool

        var displayUser: String {
            if let nickname, !nickname.isEmpty {
                if let uniqueID, !uniqueID.isEmpty, uniqueID.caseInsensitiveCompare(nickname) != .orderedSame {
                    return "\(nickname)（抖音号：\(uniqueID)）"
                }
                return nickname
            }
            if let uniqueID, !uniqueID.isEmpty { return "抖音号：\(uniqueID)" }
            if let uid, !uid.isEmpty { return "UID \(uid)" }
            return "已登录抖音账户"
        }

        var hasIdentity: Bool {
            (nickname?.isEmpty == false) || (uniqueID?.isEmpty == false) || (uid?.isEmpty == false)
        }
    }

    static let authCookieNames: Set<String> = [
        "sessionid", "sessionid_ss", "sid_tt", "uid_tt", "uid_tt_ss", "sid_guard",
        "passport_assist_user", "passport_auth_status", "passport_auth_status_ss",
    ]
    static let unknownPlaceholder = "已登录抖音账户"

    static func validSecUID(_ text: String) -> Bool {
        let s = text.trimmed
        guard (10...128).contains(s.count) else { return false }
        return s.unicodeScalars.allSatisfy {
            ("a"..."z").contains($0) || ("A"..."Z").contains($0) || ("0"..."9").contains($0)
                || $0 == "_" || $0 == "-"
        }
    }

    static func isDouyinHost(_ rawHost: String) -> Bool {
        let host = rawHost.trimmed.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "."))
        return host == "douyin.com" || host.hasSuffix(".douyin.com")
    }

    static func isDouyinOrigin(_ origin: String) -> Bool {
        guard let url = URL(string: origin), let host = url.host else { return false }
        return isDouyinHost(host)
    }

    static func chromiumDate(_ utcMicroseconds: Int64) -> Date? {
        guard utcMicroseconds > 0 else { return nil }
        let seconds = Double(utcMicroseconds) / 1_000_000.0 - 11_644_473_600.0
        guard seconds > 0, seconds < 4_102_444_800 else { return nil }
        return Date(timeIntervalSince1970: seconds)
    }

    // MARK: - Top-level Profile Detector

    static func detect(in profile: Profile, now: Date = Date()) -> DetectionResult {
        detect(userDirectory: profile.user, now: now)
    }

    static func detect(userDirectory: URL, now: Date = Date(), storage: ChromiumLevelDB.ReadResult? = nil) -> DetectionResult {
        let cookies = inspectCookies(in: userDirectory, now: now)
        let local = inspectLevelDBStorage(in: userDirectory.appendingPathComponent("Local Storage/leveldb"), requireDouyinOrigin: true, storage: storage)
        let session = inspectLevelDBStorage(in: userDirectory.appendingPathComponent("Session Storage"), requireDouyinOrigin: true)
        let idb = inspectIndexedDB(in: userDirectory)
        let blocked = cookies.blocked || local.blocked || idb.blocked
        let anyReadable = cookies.readable || local.readable || session.readable || idb.readable

        var best = ExtractedUser()
        var sources = [String]()
        if cookies.hasActiveSession { sources.append("Cookie") }

        let candidates: [(ExtractedUser, String)] = [
            (local.user, "Local Storage"),
            (session.user, "Session Storage"),
            (idb.user, "IndexedDB"),
        ].sorted { $0.0.score > $1.0.score }

        for (candidate, label) in candidates where candidate.hasIdentity {
            let before = best
            best.merge(candidate)
            if best != before { sources.append(label) }
        }
        let explicitLogin = local.explicitLogin ?? session.explicitLogin
        let cookieLoggedIn = cookies.hasActiveSession && explicitLogin != false
        let storageLoggedIn = explicitLogin == true && !cookies.hasExpiredOnly
        let isLoggedIn = cookieLoggedIn || storageLoggedIn

        let sourceLabel = sources.isEmpty
            ? "抖音本机检测"
            : "抖音本机检测 · " + sources.joined(separator: " + ")

        if isLoggedIn {
            let state: State = best.hasIdentity ? .active : .loggedInUnknown
            return DetectionResult(
                state: state,
                nickname: best.nickname,
                uniqueID: best.uniqueID,
                uid: best.uid,
                secUID: best.secUID,
                source: sourceLabel,
                lastActivity: cookies.lastActivity,
                checkedAt: now,
                blocked: blocked && !best.hasIdentity
            )
        }

        if cookies.hasExpiredOnly || explicitLogin == false {
            return DetectionResult(
                state: .signedOut,
                nickname: best.nickname,
                uniqueID: best.uniqueID,
                uid: best.uid,
                secUID: best.secUID,
                source: sourceLabel,
                lastActivity: cookies.lastActivity,
                checkedAt: now,
                blocked: false
            )
        }

        return DetectionResult(
            state: .missing,
            nickname: nil,
            uniqueID: nil,
            uid: nil,
            secUID: nil,
            source: "抖音本机检测",
            lastActivity: nil,
            checkedAt: now,
            blocked: blocked && !anyReadable
        )
    }

    // MARK: - Cookies SQLite Metadata Inspection

    private struct CookieScan {
        var hasActiveSession = false
        var hasExpiredOnly = false
        var lastActivity: Date?
        var readable = false
        var blocked = false
    }

    private static func isPermissionError(_ error: Error) -> Bool {
        let ns = error as NSError
        if ns.domain == NSCocoaErrorDomain && ns.code == NSFileReadNoPermissionError { return true }
        if ns.domain == NSPOSIXErrorDomain && (ns.code == Int(EPERM) || ns.code == Int(EACCES)) { return true }
        if let underlying = ns.userInfo[NSUnderlyingErrorKey] as? Error { return isPermissionError(underlying) }
        return false
    }

    private static func inspectCookies(in userDir: URL, now: Date) -> CookieScan {
        var result = CookieScan()
        guard let file = Website.database(in: userDir) else { return result }
        var handle: OpaquePointer?
        guard sqlite3_open_v2(file, &handle, SQLITE_OPEN_READONLY | SQLITE_OPEN_NOFOLLOW, nil) == SQLITE_OK,
            let db = handle else {
            if let handle { sqlite3_close(handle) }
            result.blocked = true
            return result
        }
        defer { sqlite3_close(db) }

        let sql = """
            SELECT host_key, name, expires_utc, has_expires, last_access_utc, creation_utc
            FROM cookies
            WHERE host_key LIKE '%douyin.com'
            """
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else { return result }
        defer { sqlite3_finalize(stmt) }
        result.readable = true

        var activeAuth = false
        var expiredAuth = false
        var latestActivity: Date?

        while sqlite3_step(stmt) == SQLITE_ROW {
            let host = sqlite3_column_text(stmt, 0).map { String(cString: $0) } ?? ""
            guard isDouyinHost(host) else { continue }
            let name = sqlite3_column_text(stmt, 1).map { String(cString: $0) } ?? ""
            let expiresUTC = sqlite3_column_int64(stmt, 2)
            let hasExpires = sqlite3_column_int64(stmt, 3) != 0
            let lastAccessUTC = sqlite3_column_int64(stmt, 4)
            let creationUTC = sqlite3_column_int64(stmt, 5)

            let isExpired: Bool
            if hasExpires && expiresUTC > 0, let expDate = chromiumDate(expiresUTC) {
                isExpired = expDate <= now
            } else {
                isExpired = false
            }

            if authCookieNames.contains(name.lowercased()) {
                if isExpired {
                    expiredAuth = true
                } else {
                    activeAuth = true
                    for ts in [lastAccessUTC, creationUTC] {
                        if let d = chromiumDate(ts), latestActivity == nil || d > latestActivity! {
                            latestActivity = d
                        }
                    }
                }
            }
        }

        result.hasActiveSession = activeAuth
        result.hasExpiredOnly = !activeAuth && expiredAuth
        result.lastActivity = latestActivity
        return result
    }

    // MARK: - Local Storage / Session Storage / IndexedDB Inspection

    private struct StorageScan {
        var user = ExtractedUser()
        var explicitLogin: Bool?
        var readable = false
        var blocked = false
    }

    private static func inspectLevelDBStorage(in dir: URL, requireDouyinOrigin: Bool, storage: ChromiumLevelDB.ReadResult? = nil) -> StorageScan {
        var result = StorageScan()
        let read = storage ?? ChromiumLevelDB.readAll(in: dir)
        result.blocked = read.blocked
        result.readable = read.readable
        guard !read.entries.isEmpty else { return result }

        for (rawKey, rawValue) in read.entries {
            if requireDouyinOrigin {
                guard let (origin, key) = decodeStorageKey(rawKey), isDouyinOrigin(origin) else { continue }
                let value = decodeChromiumString(rawValue)
                inspectKeyValue(key: key, value: value, into: &result)
            } else {
                for text in extractCandidateStrings(from: rawValue) {
                    inspectKeyValue(key: "indexeddb", value: text, into: &result)
                }
            }
        }
        return result
    }

    private static func inspectIndexedDB(in userDir: URL) -> StorageScan {
        var result = StorageScan()
        let base = userDir.appendingPathComponent("IndexedDB")
        let dirs: [URL]
        do {
            dirs = try fm.contentsOfDirectory(at: base, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)
        } catch {
            result.blocked = isPermissionError(error)
            return result
        }
        result.readable = true
        for dir in dirs where dir.lastPathComponent.hasSuffix(".indexeddb.leveldb") {
            let lower = dir.lastPathComponent.lowercased()
            // Chromium names IndexedDB folders like "https_www.douyin.com_0.indexeddb.leveldb"
            guard lower.contains("_douyin.com_") || lower.contains(".douyin.com_") else { continue }
            let sub = inspectLevelDBStorage(in: base.appendingPathComponent(dir.lastPathComponent), requireDouyinOrigin: false)
            if sub.blocked { result.blocked = true }
            if sub.user.score > result.user.score {
                var merged = sub.user
                merged.merge(result.user)
                result.user = merged
            } else {
                result.user.merge(sub.user)
            }
        }
        return result
    }

    static func decodeStorageKey(_ data: Data) -> (origin: String, key: String)? {
        guard data.first == 0x5f else { return nil }  // '_'
        guard let nul = data.dropFirst().firstIndex(of: 0x00) else { return nil }
        guard let origin = String(data: data[1..<nul], encoding: .utf8) else { return nil }
        let rest = data[(nul + 1)...]
        let key = decodeChromiumString(Data(rest))
        return (origin, key)
    }

    static func decodeChromiumString(_ data: Data) -> String {
        guard let prefix = data.first else { return "" }
        let body = data.dropFirst()
        if prefix == 0x01 {
            return String(data: body, encoding: .utf8) ?? String(data: body, encoding: .isoLatin1) ?? ""
        } else if prefix == 0x00 {
            return String(data: body, encoding: .utf16LittleEndian) ?? ""
        }
        return String(data: data, encoding: .utf8) ?? ""
    }

    private static func extractCandidateStrings(from data: Data) -> [String] {
        var out = [String]()
        if let utf8 = String(data: data, encoding: .utf8), utf8.contains("{") {
            out.append(utf8)
        }
        // Scan ASCII/UTF-8 JSON-like chunks inside V8 serialized IndexedDB blobs.
        let bytes = Array(data)
        var i = 0
        while i < bytes.count {
            if bytes[i] == 0x7b {  // '{'
                var depth = 0
                var inString = false
                var escaped = false
                var j = i
                let limit = min(bytes.count, i + 65536)
                while j < limit {
                    let b = bytes[j]
                    if inString {
                        if escaped { escaped = false }
                        else if b == 0x5c { escaped = true }
                        else if b == 0x22 { inString = false }
                    } else {
                        if b == 0x22 { inString = true }
                        else if b == 0x7b { depth += 1 }
                        else if b == 0x7d {
                            depth -= 1
                            if depth == 0 {
                                if let s = String(bytes: bytes[i...j], encoding: .utf8),
                                    s.contains("nickname") || s.contains("unique_id") || s.contains("short_id")
                                        || s.contains("sec_uid") || s.contains("nickName")
                                {
                                    out.append(s)
                                }
                                i = j
                                break
                            }
                        }
                    }
                    j += 1
                }
            }
            i += 1
        }
        return out
    }

    private static func inspectKeyValue(key: String, value: String, into result: inout StorageScan) {
        let lowerKey = key.trimmed.lowercased()
        let trimmedVal = value.trimmed
        guard !trimmedVal.isEmpty else { return }

        if ["login_status", "is_login", "islogin", "douyin_login_status"].contains(lowerKey) {
            let v = trimmedVal.trimmingCharacters(in: CharacterSet(charactersIn: "\"")).lowercased()
            if v == "1" || v == "true" { result.explicitLogin = true }
            else if v == "0" || v == "false" { result.explicitLogin = false }
            return
        }

        // Fast pre-filter before JSON parsing
        let hints = ["nickname", "nickName", "nick_name", "unique_id", "uniqueId", "short_id", "shortId", "sec_uid", "secUid", "sec_user_id", "secUserId", "is_login", "isLogin", "LOGIN_STATUS", "user_info", "userInfo"]
        guard hints.contains(where: { trimmedVal.contains($0) || key.contains($0) }) else { return }

        let keyBonus = ["user", "account", "passport", "profile", "creator", "login", "im_"]
            .contains { lowerKey.contains($0) } ? 20 : 0

        if let data = trimmedVal.data(using: .utf8),
            let obj = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed])
        {
            extractFromJSON(obj, keyBonus: keyBonus, depth: 0, into: &result)
        }
    }

    private static func cleanField(_ raw: Any?, maxLen: Int = 80) -> String? {
        let s: String
        if let str = raw as? String { s = str.trimmed }
        else if let num = raw as? NSNumber, CFGetTypeID(num) != CFBooleanGetTypeID() { s = num.stringValue }
        else { return nil }
        guard !s.isEmpty, s.count <= maxLen else { return nil }
        let lower = s.lowercased()
        guard !["null", "undefined", "none", "0", "-1", "false", "true", "guest", "anonymous"].contains(lower) else {
            return nil
        }
        return s
    }

    private static func validUID(_ raw: Any?) -> String? {
        guard let s = cleanField(raw, maxLen: 32) else { return nil }
        guard s.count >= 5, s.allSatisfy(\.isNumber) else { return nil }
        return s
    }

    private static func extractFromJSON(_ node: Any, keyBonus: Int, depth: Int, into result: inout StorageScan) {
        guard depth <= 5 else { return }
        if let str = node as? String {
            let t = str.trimmed
            if (t.hasPrefix("{") && t.hasSuffix("}")) || (t.hasPrefix("[") && t.hasSuffix("]")),
                let data = t.data(using: .utf8),
                let nested = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed])
            {
                extractFromJSON(nested, keyBonus: keyBonus, depth: depth + 1, into: &result)
            }
            return
        }
        if let arr = node as? [Any] {
            for item in arr.prefix(20) {
                extractFromJSON(item, keyBonus: keyBonus, depth: depth + 1, into: &result)
            }
            return
        }
        guard let dict = node as? [String: Any] else { return }

        if let loginFlag = dict["is_login"] ?? dict["isLogin"] ?? dict["LOGIN_STATUS"] ?? dict["login_status"] {
            if let b = loginFlag as? Bool {
                result.explicitLogin = b
            } else if let n = loginFlag as? NSNumber, CFGetTypeID(n) == CFBooleanGetTypeID() {
                result.explicitLogin = n.boolValue
            } else if let s = cleanField(loginFlag, maxLen: 10)?.lowercased() {
                if s == "1" || s == "true" { result.explicitLogin = true }
                else if s == "0" || s == "false" { result.explicitLogin = false }
            }
        }

        let nickname = cleanField(dict["nickname"] ?? dict["nickName"] ?? dict["nick_name"] ?? dict["screen_name"])
        let uniqueID = cleanField(dict["unique_id"] ?? dict["uniqueId"] ?? dict["douyin_id"] ?? dict["douyinId"])
            ?? cleanField(dict["short_id"] ?? dict["shortId"])
        let uid = validUID(dict["uid"] ?? dict["user_id"] ?? dict["userId"])
        let secRaw = cleanField(dict["sec_uid"] ?? dict["secUid"] ?? dict["sec_user_id"] ?? dict["secUserId"], maxLen: 128)
        let secUID = secRaw.flatMap { validSecUID($0) ? $0 : nil }

        if nickname != nil || uniqueID != nil || (uid != nil && (secUID != nil || keyBonus > 0)) {
            var score = keyBonus
            if nickname != nil { score += 50 }
            if uniqueID != nil { score += 30 }
            if uid != nil { score += 15 }
            if secUID != nil { score += 15 }
            let candidate = ExtractedUser(
                nickname: nickname, uniqueID: uniqueID, uid: uid, secUID: secUID, score: score)
            if candidate.score > result.user.score {
                var merged = candidate
                merged.merge(result.user)
                result.user = merged
            } else {
                result.user.merge(candidate)
            }
        }

        for (k, v) in dict {
            let childBonus = ["user", "info", "account", "profile", "passport", "self", "me", "creator"]
                .contains { k.lowercased().contains($0) } ? max(keyBonus, 15) : keyBonus
            extractFromJSON(v, keyBonus: childBonus, depth: depth + 1, into: &result)
        }
    }
}

// MARK: - Account & Profile Integration

extension Account {
    var isDouyin: Bool {
        let key = service.trimmed.lowercased()
        if ["douyin", "抖音", "抖音创作者中心"].contains(key) { return true }
        if let host = site?.host?.lowercased(), DouyinIdentity.isDouyinHost(host) { return true }
        return false
    }

    var douyinSummary: String? {
        guard isDouyin else { return nil }
        return douyinState?.rawValue
    }
}

extension Profile {
    @discardableResult
    mutating func applyDouyinDetection(_ result: DouyinIdentity.DetectionResult) -> Bool {
        douyinScanned = result.checkedAt
        if result.blocked && result.state == .missing { return false }

        let existingIndices = accounts.indices.filter { accounts[$0].isDouyin }

        switch result.state {
        case .active:
            let display = result.displayUser
            let matchedIndex = existingIndices.first { idx in
                let a = accounts[idx]
                if let uid = result.uid, let aUID = a.douyinUID, uid == aUID { return true }
                if let sec = result.secUID, let aSec = a.douyinSecUID, sec == aSec { return true }
                if let handle = result.uniqueID, let aHandle = a.douyinHandle,
                    handle.caseInsensitiveCompare(aHandle) == .orderedSame
                { return true }
                if a.user.trimmed.caseInsensitiveCompare(display) == .orderedSame { return true }
                if let nick = result.nickname, a.user.trimmed.caseInsensitiveCompare(nick) == .orderedSame { return true }
                return false
            } ?? existingIndices.first { idx in
                accounts[idx].douyinState == .loggedInUnknown || accounts[idx].user == DouyinIdentity.unknownPlaceholder
            }

            if let idx = matchedIndex {
                accounts[idx].service = "抖音"
                if accounts[idx].confirmed == nil {
                    accounts[idx].user = display
                    accounts[idx].source = result.source
                }
                if accounts[idx].address.trimmed.isEmpty { accounts[idx].address = "https://www.douyin.com/" }
                accounts[idx].observed = result.lastActivity ?? result.checkedAt
                accounts[idx].observation = .matched
                accounts[idx].douyinState = .active
                accounts[idx].douyinChecked = result.checkedAt
                if let h = result.uniqueID { accounts[idx].douyinHandle = h }
                if let u = result.uid { accounts[idx].douyinUID = u }
                if let s = result.secUID { accounts[idx].douyinSecUID = s }
            } else {
                accounts.append(Account(
                    service: "抖音",
                    user: display,
                    address: "https://www.douyin.com/",
                    source: result.source,
                    observed: result.lastActivity ?? result.checkedAt,
                    observation: .matched,
                    douyinState: .active,
                    douyinChecked: result.checkedAt,
                    douyinHandle: result.uniqueID,
                    douyinUID: result.uid,
                    douyinSecUID: result.secUID
                ))
            }
            for idx in existingIndices where idx != matchedIndex {
                accounts[idx].douyinState = .signedOut
                accounts[idx].douyinChecked = result.checkedAt
                accounts[idx].observation = .previous
            }
            return true

        case .loggedInUnknown:
            for idx in existingIndices where accounts[idx].douyinState == .active {
                accounts[idx].douyinState = .missing
                accounts[idx].observation = .previous
            }
            if let idx = existingIndices.first(where: { accounts[$0].user == DouyinIdentity.unknownPlaceholder }) {
                accounts[idx].douyinState = .loggedInUnknown
                accounts[idx].douyinChecked = result.checkedAt
                accounts[idx].observed = result.lastActivity ?? result.checkedAt
                accounts[idx].observation = .matched
            } else {
                accounts.append(Account(
                    service: "抖音",
                    user: DouyinIdentity.unknownPlaceholder,
                    address: "https://www.douyin.com/",
                    source: result.source,
                    observed: result.lastActivity ?? result.checkedAt,
                    observation: .matched,
                    douyinState: .loggedInUnknown,
                    douyinChecked: result.checkedAt
                ))
            }
            return true

        case .signedOut, .missing:
            guard !existingIndices.isEmpty else { return false }
            for idx in existingIndices {
                accounts[idx].douyinState = result.state
                accounts[idx].douyinChecked = result.checkedAt
                accounts[idx].observation = result.state == .signedOut ? .loginPage : .previous
            }
            return true
        }
    }
}

// MARK: - Pure-Swift Snappy & LevelDB Reader

enum Snappy {
    static let maxUncompressedBytes = 16 * 1024 * 1024

    static func decompress(_ input: Data) -> Data? {
        let bytes = Array(input)
        var pos = 0
        guard let expected = readVarint(bytes, &pos), expected <= maxUncompressedBytes else { return nil }
        var out = [UInt8]()
        out.reserveCapacity(Int(expected))

        while pos < bytes.count {
            let tag = bytes[pos]
            pos += 1
            switch tag & 0x03 {
            case 0:
                var len = Int(tag >> 2)
                if len < 60 {
                    len += 1
                } else {
                    let extra = len - 59
                    guard pos + extra <= bytes.count else { return nil }
                    var v = 0
                    for i in 0..<extra { v |= Int(bytes[pos + i]) << (8 * i) }
                    pos += extra
                    len = v + 1
                }
                guard pos + len <= bytes.count, out.count + len <= expected else { return nil }
                out.append(contentsOf: bytes[pos..<(pos + len)])
                pos += len

            case 1:
                guard pos < bytes.count else { return nil }
                let len = Int((tag >> 2) & 0x07) + 4
                let offset = (Int(tag & 0xe0) << 3) | Int(bytes[pos])
                pos += 1
                guard appendCopy(into: &out, offset: offset, length: len, max: Int(expected)) else { return nil }

            case 2:
                guard pos + 2 <= bytes.count else { return nil }
                let len = Int(tag >> 2) + 1
                let offset = Int(bytes[pos]) | (Int(bytes[pos + 1]) << 8)
                pos += 2
                guard appendCopy(into: &out, offset: offset, length: len, max: Int(expected)) else { return nil }

            case 3:
                guard pos + 4 <= bytes.count else { return nil }
                let len = Int(tag >> 2) + 1
                let offset = Int(bytes[pos]) | (Int(bytes[pos + 1]) << 8)
                    | (Int(bytes[pos + 2]) << 16) | (Int(bytes[pos + 3]) << 24)
                pos += 4
                guard appendCopy(into: &out, offset: offset, length: len, max: Int(expected)) else { return nil }

            default:
                return nil
            }
        }
        return out.count == Int(expected) ? Data(out) : nil
    }

    private static func appendCopy(into out: inout [UInt8], offset: Int, length: Int, max: Int) -> Bool {
        guard offset > 0, offset <= out.count, out.count + length <= max else { return false }
        for _ in 0..<length {
            out.append(out[out.count - offset])
        }
        return true
    }

    static func readVarint(_ bytes: [UInt8], _ pos: inout Int) -> UInt64? {
        var result: UInt64 = 0
        var shift: UInt64 = 0
        while pos < bytes.count && shift < 64 {
            let b = bytes[pos]
            pos += 1
            result |= UInt64(b & 0x7f) << shift
            if b & 0x80 == 0 { return result }
            shift += 7
        }
        return nil
    }
}

enum ChromiumLevelDB {
    private static let tableMagic: UInt64 = 0xdb47_7524_8b80_fb57
    private static let maxFileSize = 64 * 1024 * 1024

    struct ReadResult {
        var entries: [Data: Data] = [:]
        var readable = false
        var blocked = false
    }

    private struct Record {
        let sequence: UInt64
        let value: Data?  // nil = deletion tombstone
    }

    static func readAll(in directory: URL) -> ReadResult {
        var result = ReadResult()
        guard directory.canonical.path == directory.path else { return result }
        let files: [URL]
        do {
            files = try fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.fileSizeKey], options: .skipsHiddenFiles)
        } catch {
            let ns = error as NSError
            let perm = (ns.domain == NSCocoaErrorDomain && ns.code == NSFileReadNoPermissionError)
                || (ns.domain == NSPOSIXErrorDomain && (ns.code == Int(EPERM) || ns.code == Int(EACCES)))
            result.blocked = perm
            return result
        }
        result.readable = true

        var latest = [Data: Record]()
        let sorted = files.sorted { $0.lastPathComponent < $1.lastPathComponent }
        for entry in sorted {
            let file = directory.appendingPathComponent(entry.lastPathComponent)
            let ext = file.pathExtension.lowercased()
            guard ext == "ldb" || ext == "sst" || ext == "log" else { continue }
            if let size = try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize, size > maxFileSize {
                continue
            }
            guard file.canonical.path == file.path, let data = try? Data(contentsOf: file) else { continue }
            if ext == "log" {
                parseLog(data, into: &latest)
            } else {
                parseSSTable(data, into: &latest)
            }
        }

        for (key, rec) in latest {
            if let value = rec.value { result.entries[key] = value }
        }
        return result
    }

    private static func record(_ key: Data, sequence: UInt64, value: Data?, into map: inout [Data: Record]) {
        if let existing = map[key], existing.sequence > sequence { return }
        map[key] = Record(sequence: sequence, value: value)
    }

    private static func readUInt64LE(_ bytes: [UInt8], at offset: Int) -> UInt64 {
        var v: UInt64 = 0
        for i in 0..<8 { v |= UInt64(bytes[offset + i]) << (8 * i) }
        return v
    }

    private static func readUInt32LE(_ bytes: [UInt8], at offset: Int) -> UInt32 {
        var v: UInt32 = 0
        for i in 0..<4 { v |= UInt32(bytes[offset + i]) << (8 * i) }
        return v
    }

    private static func parseSSTable(_ data: Data, into map: inout [Data: Record]) {
        guard data.count >= 48 else { return }
        let bytes = Array(data)
        let footerStart = bytes.count - 48
        guard readUInt64LE(bytes, at: bytes.count - 8) == tableMagic else { return }

        var pos = footerStart
        // Skip metaindex handle
        guard Snappy.readVarint(bytes, &pos) != nil, Snappy.readVarint(bytes, &pos) != nil else { return }
        // Read index handle
        guard let indexOff = Snappy.readVarint(bytes, &pos),
            let indexSize = Snappy.readVarint(bytes, &pos),
            indexOff <= bytes.count, indexSize <= bytes.count,
            let indexBlock = readBlock(bytes, offset: Int(indexOff), size: Int(indexSize))
        else { return }

        for (_, handleData) in parseBlockEntries(indexBlock) {
            let hBytes = Array(handleData)
            var hPos = 0
            guard let off = Snappy.readVarint(hBytes, &hPos),
                let sz = Snappy.readVarint(hBytes, &hPos),
                off <= bytes.count, sz <= bytes.count,
                let block = readBlock(bytes, offset: Int(off), size: Int(sz))
            else { continue }

            for (internalKey, value) in parseBlockEntries(block) {
                guard internalKey.count >= 8 else { continue }
                let userKey = internalKey.prefix(internalKey.count - 8)
                let trailerBytes = Array(internalKey.suffix(8))
                let trailer = readUInt64LE(trailerBytes, at: 0)
                let kind = trailer & 0xff
                let seq = trailer >> 8
                if kind == 1 {
                    record(Data(userKey), sequence: seq, value: value, into: &map)
                } else if kind == 0 {
                    record(Data(userKey), sequence: seq, value: nil, into: &map)
                }
            }
        }
    }

    private static func readBlock(_ bytes: [UInt8], offset: Int, size: Int) -> [UInt8]? {
        guard offset >= 0, size >= 0, offset + size + 5 <= bytes.count else { return nil }
        let compression = bytes[offset + size]
        let slice = Data(bytes[offset..<(offset + size)])
        switch compression {
        case 0: return Array(slice)
        case 1: return Snappy.decompress(slice).map(Array.init)
        default: return nil
        }
    }

    private static func parseBlockEntries(_ block: [UInt8]) -> [(Data, Data)] {
        guard block.count >= 4 else { return [] }
        let restarts = Int(readUInt32LE(block, at: block.count - 4))
        let limit = block.count - 4 - restarts * 4
        guard limit >= 0 else { return [] }

        var entries = [(Data, Data)]()
        var pos = 0
        var prevKey = [UInt8]()
        while pos < limit {
            guard let shared = Snappy.readVarint(block, &pos),
                let nonShared = Snappy.readVarint(block, &pos),
                let valueLen = Snappy.readVarint(block, &pos)
            else { break }
            guard shared <= prevKey.count, nonShared <= limit, valueLen <= limit else { break }
            let s = Int(shared), ns = Int(nonShared), vl = Int(valueLen)
            guard s <= prevKey.count, pos + ns + vl <= limit else { break }
            var key = Array(prevKey.prefix(s))
            key.append(contentsOf: block[pos..<(pos + ns)])
            pos += ns
            let val = Data(block[pos..<(pos + vl)])
            pos += vl
            prevKey = key
            entries.append((Data(key), val))
        }
        return entries
    }

    private static func parseLog(_ data: Data, into map: inout [Data: Record]) {
        let bytes = Array(data)
        let blockSize = 32768
        var offset = 0
        var fragment = [UInt8]()
        var inFragment = false

        while offset + 7 <= bytes.count {
            let blockRem = blockSize - (offset % blockSize)
            if blockRem < 7 {
                offset += blockRem
                continue
            }
            let length = Int(bytes[offset + 4]) | (Int(bytes[offset + 5]) << 8)
            let type = bytes[offset + 6]
            offset += 7
            guard offset + length <= bytes.count else { break }
            let payload = bytes[offset..<(offset + length)]
            offset += length

            switch type {
            case 1:  // Full
                inFragment = false
                fragment.removeAll(keepingCapacity: true)
                parseWriteBatch(Array(payload), into: &map)
            case 2:  // First
                inFragment = true
                fragment = Array(payload)
            case 3:  // Middle
                if inFragment { fragment.append(contentsOf: payload) }
            case 4:  // Last
                if inFragment {
                    fragment.append(contentsOf: payload)
                    parseWriteBatch(fragment, into: &map)
                    fragment.removeAll(keepingCapacity: true)
                    inFragment = false
                }
            default:
                // Zero padding or unknown; skip to next 32KB block
                let rem = blockSize - (offset % blockSize)
                if rem < blockSize { offset += rem }
            }
        }
    }

    private static func parseWriteBatch(_ batch: [UInt8], into map: inout [Data: Record]) {
        guard batch.count >= 12 else { return }
        var seq = readUInt64LE(batch, at: 0)
        let count = readUInt32LE(batch, at: 8)
        var pos = 12
        for _ in 0..<count {
            guard pos < batch.count else { break }
            let kind = batch[pos]
            pos += 1
            guard let kLen = Snappy.readVarint(batch, &pos), kLen <= batch.count else { break }
            let kl = Int(kLen)
            guard pos + kl <= batch.count else { break }
            let key = Data(batch[pos..<(pos + kl)])
            pos += kl
            if kind == 1 {
                guard let vLen = Snappy.readVarint(batch, &pos), vLen <= batch.count else { break }
                let vl = Int(vLen)
                guard pos + vl <= batch.count else { break }
                let val = Data(batch[pos..<(pos + vl)])
                pos += vl
                record(key, sequence: seq, value: val, into: &map)
            } else if kind == 0 {
                record(key, sequence: seq, value: nil, into: &map)
            } else {
                break
            }
            guard seq < UInt64.max else { break }
            seq += 1
        }
    }
}
