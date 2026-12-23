import Foundation
import SQLite3

/// Local hints, never a server-side verification. Only ask SQLite for a boolean per service.
struct Website {
    let name: String
    let domain: String
    let markers: [String]
    var url: String { "https://" + domain + "/" }

    static let supported: [Website] = [
        Website(name: "Google", domain: "google.com", markers: ["SID", "__Secure-1PSID"]),
        Website(name: "ChatGPT", domain: "chatgpt.com", markers: ["__Secure-next-auth.session-token", "__Secure-next-auth.session-token.0"]),
        Website(name: "Claude", domain: "claude.ai", markers: ["sessionKey"]),
        Website(name: "Perplexity", domain: "perplexity.ai", markers: ["__Secure-next-auth.session-token", "__Secure-next-auth.session-token.0"]),
        Website(name: "GitHub", domain: "github.com", markers: ["user_session"]),
        Website(name: "Notion", domain: "notion.so", markers: ["token_v2"]),
        Website(name: "Figma", domain: "figma.com", markers: ["__Host-figma.authn", "figma.authn"]),
        Website(name: "Slack", domain: "slack.com", markers: ["d"]),
        Website(name: "X", domain: "x.com", markers: ["auth_token"]),
        Website(name: "哔哩哔哩", domain: "bilibili.com", markers: ["SESSDATA"]),
        Website(name: "知乎", domain: "zhihu.com", markers: ["z_c0"]),
        Website(name: "小红书", domain: "xiaohongshu.com", markers: ["web_session"]),
    ]

    static func database(in directory: URL) -> String? {
        for path in ["Network/Cookies", "Cookies"] {
            let file = directory.appendingPathComponent(path)
            guard file.canonical.path == file.path, file.exists else { continue }
            // Foundation normalizes /private/var to /var, a symlink SQLite NOFOLLOW rejects.
            return file.path.hasPrefix("/var/") ? "/private" + file.path : file.path
        }
        return nil
    }

    static func sessions(in directory: URL, now: Date) -> [Website]? {
        guard let file = database(in: directory) else { return nil }
        var handle: OpaquePointer?
        guard sqlite3_open_v2(file, &handle, SQLITE_OPEN_READONLY | SQLITE_OPEN_NOFOLLOW, nil) == SQLITE_OK,
            let db = handle else {
            if let handle { sqlite3_close(handle) }
            return nil
        }
        defer { sqlite3_close(db) }
        let time = Int64((now.timeIntervalSince1970 + 11_644_473_600) * 1_000_000)
        let sql = """
            SELECT EXISTS(SELECT 1 FROM cookies
              WHERE host_key IN (?1, '.' || ?1, 'www.' || ?1, 'app.' || ?1)
              AND name = ?2 AND (has_expires = 0 OR expires_utc > ?3))
            """
        var query: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &query, nil) == SQLITE_OK, let query else { return nil }
        defer { sqlite3_finalize(query) }
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        var sites = [Website]()
        for site in supported {
            for marker in site.markers {
                sqlite3_reset(query)
                sqlite3_bind_text(query, 1, site.domain, -1, transient)
                sqlite3_bind_text(query, 2, marker, -1, transient)
                sqlite3_bind_int64(query, 3, time)
                guard sqlite3_step(query) == SQLITE_ROW else { return nil }
                if sqlite3_column_int(query, 0) == 1 {
                    sites.append(site)
                    break
                }
            }
        }
        return sites
    }
}

struct WebsiteAccounts {
    let date: Date
    let sessions: [Website]?
    let google: [String]
    let identities: [String: String]
    let douyin: DouyinIdentity.DetectionResult

    // Only explicitly named, first-party profile objects. Ignore nested content, arbitrary text,
    // conflicting identities and other origins. Cached display data can outlive a session.
    static func cachedUsers(_ storage: ChromiumLevelDB.ReadResult, for sites: [Website]) -> [String: String] {
        let keys: Set<String> = ["currentuser", "current_user", "userinfo", "user_info", "current-user", "myprofile"]
        var users = [String: Set<String>]()
        for (rawKey, data) in storage.entries {
            guard data.count < 65536, let (origin, key) = DouyinIdentity.decodeStorageKey(rawKey),
                keys.contains(key.lowercased()), let site = sites.first(where: {
                    ["https://" + $0.domain, "https://www." + $0.domain, "https://app." + $0.domain].contains(origin)
                }) else { continue }
            let json = Data(DouyinIdentity.decodeChromiumString(data).utf8)
            guard let info = try? JSONSerialization.jsonObject(with: json) as? [String: Any] else { continue }
            if let email = info["email"] as? String, GoogleIdentity.valid(email) {
                users[site.name, default: []].insert(email.lowercased())
            } else if let name = (info["username"] ?? info["nickname"] ?? info["login"]) as? String,
                (1...40).contains(name.count), name.rangeOfCharacter(from: .controlCharacters) == nil,
                !name.trimmed.isEmpty {
                users[site.name, default: []].insert(name.trimmed)
            }
        }
        return users.compactMapValues { $0.count == 1 ? $0.first : nil }
    }

    static func read(_ p: Profile, now: Date = Date()) -> WebsiteAccounts? {
        guard (try? p.checkDirectory()) != nil, p.user.directory else { return nil }
        var emails = [String]()
        let prefs = p.user.appendingPathComponent("Preferences")
        if p.browser == .chrome, prefs.canonical.path == prefs.path,
            let data = try? Data(contentsOf: prefs),
            let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let info = json["account_info"] as? [[String: Any]] {
            for entry in info {
                if let mail = entry["email"] as? String, GoogleIdentity.valid(mail) { emails.append(mail) }
            }
        }
        let sessions = Website.sessions(in: p.user, now: now)
        let storage = ChromiumLevelDB.readAll(in: p.user.appendingPathComponent("Local Storage/leveldb"))
        return WebsiteAccounts(date: now, sessions: sessions, google: emails,
            identities: cachedUsers(storage, for: sessions ?? []),
            douyin: DouyinIdentity.detect(userDirectory: p.user, now: now, storage: storage))
    }

    func apply(to p: inout Profile) {
        // Only a browser profile identity is known here. Never assign a website session to an old email.
        for mail in google where !p.accounts.contains(where: { $0.isGoogle && $0.lookupKey == mail.lowercased() }) {
            p.accounts.append(Account(service: "Google", user: mail, source: "Chrome 账户列表", observed: date))
        }
        if let sessions {
            let active = Set(sessions.map(\.name))
            p.accounts.removeAll { $0.sessionHint == true && !active.contains($0.service) }
            for site in sessions {
                let user = identities[site.name] ?? "身份待确认"
                let hint = p.accounts.firstIndex { $0.sessionHint == true && $0.service == site.name }
                if identities[site.name] != nil && p.accounts.contains(where: {
                    $0.sessionHint != true && $0.service == site.name && $0.lookupKey == user.lowercased()
                }) {
                    if let hint { p.accounts.remove(at: hint) }
                    continue
                }
                if let index = hint {
                    p.accounts[index].user = user
                    p.accounts[index].observed = date
                } else {
                    p.accounts.append(Account(service: site.name, user: user, address: site.url,
                        source: "本机会话", observed: date, sessionHint: true))
                }
            }
            p.checkedAt = date
        }
        if douyin.state != .missing || (sessions != nil && !douyin.blocked && p.accounts.contains(where: \.isDouyin)) {
            p.applyDouyinDetection(douyin)
        }
    }
}
