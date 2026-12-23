import Foundation
import SQLite3

let fm = FileManager.default
struct Problem: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
}
func isPermissionDenied(_ error: Error) -> Bool {
    let ns = error as NSError
    if ns.domain == NSCocoaErrorDomain && ns.code == NSFileReadNoPermissionError { return true }
    if ns.domain == NSPOSIXErrorDomain && (ns.code == Int(EPERM) || ns.code == Int(EACCES)) { return true }
    if let underlying = ns.userInfo[NSUnderlyingErrorKey] as? Error { return isPermissionDenied(underlying) }
    return false
}
extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
    var validExtensionID: Bool { count == 32 && utf8.allSatisfy { (97...112).contains($0) } }
}
extension URL {
    var canonical: URL { standardizedFileURL.resolvingSymlinksInPath() }
    var exists: Bool { fm.fileExists(atPath: path) }
    var directory: Bool { (try? resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true }
    func makeDirectory() throws {
        try fm.createDirectory(at: self, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    }
    func identity() throws -> String {
        var info = stat()
        guard lstat(path, &info) == 0, info.st_mode & S_IFMT == S_IFDIR else {
            throw Problem("目录不存在或已被替换。请恢复原目录后重试。\n" + path)
        }
        // st_dev on macOS APFS is assigned per boot; prefer the persistent volume UUID.
        if let uuid = try? resourceValues(forKeys: [.volumeUUIDStringKey]).volumeUUIDString, !uuid.isEmpty {
            return "\(uuid):\(info.st_ino)"
        }
        return "\(info.st_dev):\(info.st_ino)"
    }
    func matchesIdentity(_ stored: String) throws -> Bool {
        let current = try identity()
        if current == stored { return true }
        // Accept legacy numeric st_dev:st_ino identities when the inode is unchanged across reboots.
        let storedParts = stored.split(separator: ":", maxSplits: 1)
        let currentParts = current.split(separator: ":", maxSplits: 1)
        guard storedParts.count == 2, currentParts.count == 2,
            !storedParts[0].isEmpty, storedParts[0].allSatisfy(\.isNumber),
            storedParts[1] == currentParts[1]
        else { return false }
        return true
    }
}

enum BrowserKind: String, Codable, CaseIterable, Equatable {
    case chrome
    case edge

    var displayName: String {
        switch self {
        case .chrome: return "Google Chrome"
        case .edge: return "Microsoft Edge"
        }
    }
    var shortName: String {
        switch self {
        case .chrome: return "Chrome"
        case .edge: return "Edge"
        }
    }
    var bundleName: String {
        switch self {
        case .chrome: return "Google Chrome.app"
        case .edge: return "Microsoft Edge.app"
        }
    }
    var bundleIdentifier: String {
        switch self {
        case .chrome: return "com.google.Chrome"
        case .edge: return "com.microsoft.edgemac"
        }
    }
    var executableName: String {
        switch self {
        case .chrome: return "Google Chrome"
        case .edge: return "Microsoft Edge"
        }
    }
    var teamID: String {
        switch self {
        case .chrome: return "EQHXZ8M8AV"
        case .edge: return "UBF8T346G9"
        }
    }
    var signerName: String {
        switch self {
        case .chrome: return "Google"
        case .edge: return "Microsoft"
        }
    }
    var primarySubpath: String {
        switch self {
        case .chrome: return "Google/Chrome"
        case .edge: return "Microsoft Edge"
        }
    }
    var profilesSubpath: String {
        switch self {
        case .chrome: return "Chrome Profiles"
        case .edge: return "Edge Profiles"
        }
    }
    var logoPrefix: String {
        switch self {
        case .chrome: return "chrome"
        case .edge: return "edge"
        }
    }
    var storeName: String {
        switch self {
        case .chrome: return "Chrome 商店"
        case .edge: return "Edge / Chrome 扩展商店"
        }
    }
    var primarySuggestedName: String {
        switch self {
        case .chrome: return "Default"
        case .edge: return "Edge Default"
        }
    }
    var primaryDefaultBadge: String {
        switch self {
        case .chrome: return "D"
        case .edge: return "E"
        }
    }
}

struct Layout {
    let home: URL
    let manager: URL
    let readme: URL?
    var support: URL { home.appendingPathComponent("Library/Application Support") }
    var base: URL { support.appendingPathComponent("My Profiles") }
    var data: URL { data(for: .chrome) }
    var primary: URL { primary(for: .chrome) }
    var applications: URL { home.appendingPathComponent("Applications") }
    func data(for kind: BrowserKind) -> URL { support.appendingPathComponent(kind.profilesSubpath) }
    func primary(for kind: BrowserKind) -> URL { support.appendingPathComponent(kind.primarySubpath) }
    func app(for kind: BrowserKind) -> URL? {
        [
            fm.homeDirectoryForCurrentUser.appendingPathComponent("Applications"),
            URL(fileURLWithPath: "/Applications"),
        ]
        .map { $0.appendingPathComponent(kind.bundleName) }.first { $0.directory }
    }
    var chrome: URL? { app(for: .chrome) }
    var edge: URL? { app(for: .edge) }
    var installedBrowsers: [BrowserKind] { BrowserKind.allCases.filter { app(for: $0) != nil } }
    func shortcut(_ p: Profile) -> URL { applications.appendingPathComponent("MP · \(p.name).app") }
    func cloneRoot(_ p: Profile) -> URL { base.appendingPathComponent("Browsers.noindex/\(p.id)") }
    func clone(_ p: Profile) -> URL { cloneRoot(p).appendingPathComponent("Browser.app") }
    static var current: Layout {
        let repo = Bundle.main.object(forInfoDictionaryKey: "ProjectDirectory") as? String
        return Layout(
            home: fm.homeDirectoryForCurrentUser, manager: Bundle.main.bundleURL,
            readme: repo.map { URL(fileURLWithPath: $0).appendingPathComponent("profiles/legacy.md") })
    }
}

struct Account: Codable, Identifiable, Equatable {
    var id = UUID().uuidString
    var service = ""
    var user = ""
    var address = ""
    var source = "手动标注"
    var confirmed: Date?
    var observed: Date?
    enum Evidence: String, Codable {
        case matched, previous, loginPage, verification
        var description: String {
            switch self {
            case .matched: return "核对时显示此账户"
            case .previous: return "保留的旧标注，核对时显示其他账户"
            case .loginPage: return "核对时显示登录页"
            case .verification: return "浏览器显示未登录，需重新验证"
            }
        }
    }
    var observation: Evidence?
    var chromePrimary: Bool?
    var googleState: GoogleIdentity.State?
    var googleChecked: Date?
    var douyinState: DouyinIdentity.State?
    var douyinChecked: Date?
    var douyinHandle: String?
    var douyinUID: String?
    var douyinSecUID: String?
    var sessionHint: Bool?

    var isHistory: Bool {
        guard sessionHint != true, chromePrimary != true else { return false }
        if let state = googleState { return state == .signedOut || state == .missing }
        if let state = douyinState { return state == .signedOut || state == .missing }
        return observation == .previous || observation == .loginPage
    }
    var historyReason: String {
        if let state = googleState { return state.rawValue }
        if let state = douyinState { return state.rawValue }
        return observation == .loginPage ? "上次打开时显示登录页" : "上次核对时显示了其他账户"
    }

    var symbol: String? {
        let aliases = [
            "openai": "chatgpt", "gpt": "chatgpt", "anthropic": "claude", "google chrome": "google",
            "google mail": "gmail", "outlook": "microsoft", "office": "microsoft",
            "抖音": "douyin", "抖音创作者中心": "douyin", "tiktok": "douyin",
        ]
        let key = service.trimmed.lowercased()
        let known = [
            "google", "chatgpt", "claude", "github", "gmail", "apple", "microsoft", "slack", "figma", "discord",
            "notion", "youtube", "linkedin", "facebook", "douyin", "perplexity", "x",
        ]
        if let alias = aliases[key] { return alias }
        if known.contains(key) { return key }
        let host = site?.host?.lowercased() ?? key
        let domains = [
            "google.com": "google", "mail.google.com": "gmail", "chatgpt.com": "chatgpt", "openai.com": "chatgpt",
            "claude.ai": "claude", "anthropic.com": "claude", "github.com": "github", "gmail.com": "gmail",
            "apple.com": "apple", "microsoft.com": "microsoft", "slack.com": "slack", "figma.com": "figma",
            "discord.com": "discord", "notion.so": "notion", "youtube.com": "youtube", "linkedin.com": "linkedin",
            "facebook.com": "facebook", "douyin.com": "douyin",
        ]
        return domains[host] ?? domains.first(where: { host.hasSuffix("." + $0.key) })?.value
    }
    static let sites = [
        "google": "https://myaccount.google.com/", "chatgpt": "https://chatgpt.com/",
        "claude": "https://claude.ai/", "douyin": "https://www.douyin.com/", "抖音": "https://www.douyin.com/",
    ]
    var site: URL? {
        let s = address.trimmed.isEmpty ? Self.sites[service.trimmed.lowercased()] ?? "" : address.trimmed
        guard let url = URL(string: s, encodingInvalidCharacters: false),
            ["http", "https"].contains(url.scheme?.lowercased()), url.host?.isEmpty == false,
            url.user == nil, url.password == nil
        else { return nil }
        return url
    }
    var searchable: String {
        [
            service, user, site?.host ?? "", googleSummary ?? "", douyinSummary ?? "",
            isGoogle ? "Google Gmail Gemini 谷歌" : "",
            isDouyin ? "抖音 Douyin \(douyinHandle ?? "") \(douyinUID ?? "")" : "",
        ].joined(separator: " ")
    }
}
struct Addon: Codable, Identifiable, Equatable {
    let id: String
    let name: String
    var status = "待确认"
    var store: String? = nil
    var storeURL: URL? {
        guard id.validExtensionID else { return nil }
        if store == "edge" {
            return URL(string: "https://microsoftedge.microsoft.com/addons/detail/" + id)
        }
        return URL(string: "https://chromewebstore.google.com/detail/" + id)
    }
}
struct Profile: Identifiable, Codable, Equatable {
    var id = UUID().uuidString
    var name: String
    var browser: BrowserKind = .chrome
    var color: Int
    var badge: String
    let path: String
    var identity: String
    let primary: Bool
    var accounts: [Account] = []
    var addons: [Addon] = []
    var inherited: [String] = []
    var inventory: [Addon]?
    var scanned: Date?
    var loginPages: [String]?
    var checkedAt: Date?
    var googleScanned: Date?
    var douyinScanned: Date?
    var root: URL { URL(fileURLWithPath: path, isDirectory: true) }
    var user: URL { root.appendingPathComponent("Default") }
    var appearance: String { "\(browser.logoPrefix)-corner-v2-\(color)-\(badge)" }

    enum CodingKeys: String, CodingKey {
        case id, name, browser, color, badge, path, identity, primary, accounts, addons, inherited, inventory, scanned,
            loginPages, checkedAt, googleScanned, douyinScanned
    }

    init(
        id: String = UUID().uuidString, name: String, browser: BrowserKind = .chrome, color: Int, badge: String,
        path: String, identity: String, primary: Bool, accounts: [Account] = [], addons: [Addon] = [],
        inherited: [String] = [], inventory: [Addon]? = nil, scanned: Date? = nil, loginPages: [String]? = nil,
        checkedAt: Date? = nil, googleScanned: Date? = nil, douyinScanned: Date? = nil
    ) {
        self.id = id
        self.name = name
        self.browser = browser
        self.color = color
        self.badge = badge
        self.path = path
        self.identity = identity
        self.primary = primary
        self.accounts = accounts
        self.addons = addons
        self.inherited = inherited
        self.inventory = inventory
        self.scanned = scanned
        self.loginPages = loginPages
        self.checkedAt = checkedAt
        self.googleScanned = googleScanned
        self.douyinScanned = douyinScanned
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? UUID().uuidString
        name = try c.decode(String.self, forKey: .name)
        browser = try c.decodeIfPresent(BrowserKind.self, forKey: .browser) ?? .chrome
        color = try c.decode(Int.self, forKey: .color)
        badge = try c.decode(String.self, forKey: .badge)
        path = try c.decode(String.self, forKey: .path)
        identity = try c.decode(String.self, forKey: .identity)
        primary = try c.decode(Bool.self, forKey: .primary)
        accounts = try c.decodeIfPresent([Account].self, forKey: .accounts) ?? []
        addons = try c.decodeIfPresent([Addon].self, forKey: .addons) ?? []
        inherited = try c.decodeIfPresent([String].self, forKey: .inherited) ?? []
        inventory = try c.decodeIfPresent([Addon].self, forKey: .inventory)
        scanned = try c.decodeIfPresent(Date.self, forKey: .scanned)
        loginPages = try c.decodeIfPresent([String].self, forKey: .loginPages)
        checkedAt = try c.decodeIfPresent(Date.self, forKey: .checkedAt)
        googleScanned = try c.decodeIfPresent(Date.self, forKey: .googleScanned)
        douyinScanned = try c.decodeIfPresent(Date.self, forKey: .douyinScanned)
    }

    var history: [Account] { accounts.filter(\.isHistory) }

    // Keep the stored annotation order intact. Swift's stable sort preserves order within each group.
    var homeAccounts: [Account] {
        func rank(_ account: Account) -> Int {
            if account.sessionHint == true { return 3 }
            guard account.isGoogle else { return 2 }
            return account.chromePrimary == true ? 0 : 1
        }
        return accounts.filter { !$0.isHistory }.sorted { rank($0) < rank($1) }
    }

    func validate() throws {
        guard UUID(uuidString: id) != nil, (0..<7).contains(color), !name.trimmed.isEmpty, name.count <= 40,
            name.rangeOfCharacter(from: CharacterSet(charactersIn: "/:").union(.controlCharacters)) == nil,
            badge.count <= 2, badge.rangeOfCharacter(from: .controlCharacters) == nil
        else {
            throw Problem("请使用 1–40 个字符的名称，不能包含 / 或 :。图标最多两个字符。")
        }
    }
    func checkDirectory() throws {
        guard root.canonical.path == path, try root.matchesIdentity(identity) else {
            throw Problem("无法核实「\(name)」的数据目录。请恢复原目录，或检查 Default 子目录。\n" + path)
        }
        var info = stat()
        if lstat(user.path, &info) == 0 {
            guard info.st_mode & S_IFMT == S_IFDIR, user.canonical.path == user.path else {
                throw Problem("无法核实「\(name)」的数据目录。请恢复原目录，或检查 Default 子目录。\n" + path)
            }
        } else if primary && (errno == EPERM || errno == EACCES) {
            // macOS AppProtection may restrict inspecting inside the browser's primary data folder.
        } else {
            throw Problem("无法核实「\(name)」的数据目录。请恢复原目录，或检查 Default 子目录。\n" + path)
        }
    }
    func matches(_ query: String) -> Bool {
        query.isEmpty || name.localizedCaseInsensitiveContains(query)
            || browser.shortName.localizedCaseInsensitiveContains(query)
            || browser.displayName.localizedCaseInsensitiveContains(query)
            || accounts.contains { $0.searchable.localizedCaseInsensitiveContains(query) }
    }
}

final class Database {
    private var db: OpaquePointer?
    private var error: Problem { Problem("无法保存或读取本机资料。\n" + String(cString: sqlite3_errmsg(db))) }
    init(_ layout: Layout) throws {
        try layout.base.makeDirectory()
        let file = layout.base.appendingPathComponent("profiles.sqlite")
        guard
            sqlite3_open_v2(file.path, &db, SQLITE_OPEN_CREATE | SQLITE_OPEN_READWRITE | SQLITE_OPEN_FULLMUTEX, nil)
                == SQLITE_OK
        else { throw error }
        sqlite3_busy_timeout(db, 3000)
        try execute(
            "CREATE TABLE IF NOT EXISTS profiles (id TEXT PRIMARY KEY, path TEXT UNIQUE NOT NULL, identity TEXT UNIQUE NOT NULL, name TEXT UNIQUE COLLATE NOCASE, payload TEXT NOT NULL)"
        )
    }
    deinit { sqlite3_close(db) }
    private func execute(_ sql: String, _ args: [String] = [], row: ((String) throws -> Void)? = nil) throws {
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { throw error }
        defer { sqlite3_finalize(stmt) }
        for (i, arg) in args.enumerated() {
            guard
                sqlite3_bind_text(stmt, Int32(i + 1), arg, -1, unsafeBitCast(-1, to: sqlite3_destructor_type.self))
                    == SQLITE_OK
            else { throw error }
        }
        while true {
            switch sqlite3_step(stmt) {
            case SQLITE_ROW:
                if let s = sqlite3_column_text(stmt, 0) { try row?(String(cString: s)) }
            case SQLITE_DONE: return
            default: throw error
            }
        }
    }
    func all() throws -> [Profile] {
        var list = [Profile]()
        try execute("SELECT payload FROM profiles ORDER BY rowid") {
            let p = try JSONDecoder().decode(Profile.self, from: Data($0.utf8))
            try p.validate()
            list.append(p)
        }
        // Upgrade legacy st_dev:st_ino records to persistent volumeUUID:st_ino after reboot.
        for i in list.indices {
            let p = list[i]
            guard p.root.canonical.path == p.path,
                let current = try? p.root.identity(), current != p.identity,
                (try? p.root.matchesIdentity(p.identity)) == true
            else { continue }
            var upgraded = p
            upgraded.identity = current
            let payload = String(decoding: try JSONEncoder().encode(upgraded), as: UTF8.self)
            try execute(
                "UPDATE profiles SET identity=?, payload=? WHERE id=? AND path=? AND identity=?",
                [current, payload, p.id, p.path, p.identity])
            if sqlite3_changes(db) == 1 { list[i] = upgraded }
        }
        return list
    }
    func save(_ p: Profile) throws {
        try p.validate()
        let payload = String(decoding: try JSONEncoder().encode(p), as: UTF8.self)
        try execute(
            """
            INSERT INTO profiles VALUES(?,?,?,?,?) ON CONFLICT(id) DO UPDATE SET name=excluded.name,payload=excluded.payload
            WHERE path=excluded.path AND identity=excluded.identity
            """, [p.id, p.path, p.identity, p.name, payload])
        guard sqlite3_changes(db) == 1 else { throw Problem("目录归属发生变化，未保存。") }
    }
    func remove(_ p: Profile) throws {
        guard !p.primary else { throw Problem("主浏览器受保护。") }
        try execute("DELETE FROM profiles WHERE id=? AND identity=?", [p.id, p.identity])
    }
}

struct Discovery {
    let layout: Layout
    func labels() -> [String: [Account]] {
        guard let file = layout.readme, let text = try? String(contentsOf: file, encoding: .utf8) else { return [:] }
        var rows = [String: [Account]]()
        for line in text.split(separator: "\n") where line.first == "|" {
            let cols = line.dropFirst().split(separator: "|", omittingEmptySubsequences: false).map {
                String($0).trimmed
            }
            guard cols.count >= 5, ["Default", "profile1", "profile2", "profile3"].contains(cols[0]) else { continue }
            if cols[1].contains("@") { rows[cols[0], default: []].append(Account(service: "Google", user: cols[1])) }
            for field in cols[2].split(separator: ";") {
                let values = field.split(separator: ":", maxSplits: 1).map { String($0).trimmed }
                if values.count == 2 && values[1].contains("@") {
                    rows[cols[0], default: []].append(
                        Account(service: values[0] == "GPT" ? "ChatGPT" : values[0], user: values[1]))
                }
            }
        }
        return rows
    }
    func scan(excluding profiles: [Profile]) -> [Profile] {
        let map = labels()
        var seen = Set(profiles.map(\.identity))
        var names = Set(profiles.map { $0.name.lowercased() })
        var result = [Profile]()
        for kind in BrowserKind.allCases {
            let primaryURL = layout.primary(for: kind)
            let dataDir = layout.data(for: kind)
            let entries =
                (try? fm.contentsOfDirectory(at: dataDir, includingPropertiesForKeys: nil, options: .skipsHiddenFiles))
                ?? []
            for entry in [primaryURL] + entries.sorted(by: { $0.path < $1.path }) {
                let url =
                    entry.path == primaryURL.path
                    ? entry : dataDir.appendingPathComponent(entry.lastPathComponent)
                let path = url.canonical
                let primary = url.path == primaryURL.path
                guard path.path == url.path, let identity = try? path.identity(),
                    !profiles.contains(where: { $0.path == path.path }), seen.insert(identity).inserted
                else { continue }
                let original = primary ? "Default" : path.lastPathComponent
                let legacy = kind == .chrome ? ["Default", "profile1", "profile2", "profile3"].firstIndex(of: original) : nil
                guard
                    legacy != nil || path.appendingPathComponent("Local State").exists
                        || UUID(uuidString: original) != nil
                else { continue }
                let suggested: String
                if primary {
                    suggested = kind.primarySuggestedName
                } else if UUID(uuidString: original) != nil {
                    suggested = (kind == .edge ? "Edge 恢复 " : "恢复 ") + original.prefix(6)
                } else {
                    suggested = original
                }
                var name = String(suggested.prefix(34))
                var n = 1
                while !names.insert(name.lowercased()).inserted {
                    n += 1
                    name = String(suggested.prefix(34)) + " \(n)"
                }
                let color = legacy ?? (primary ? 0 : 4)
                let badge = primary ? kind.primaryDefaultBadge : (legacy.map(String.init) ?? String(name.prefix(1)).uppercased())
                var p = Profile(
                    name: name, browser: kind, color: color, badge: badge,
                    path: path.path, identity: identity, primary: primary)
                if kind == .chrome {
                    let launcher = layout.applications.appendingPathComponent("\(original).app/Contents/MacOS/Launch")
                    if let script = try? String(contentsOf: launcher, encoding: .utf8),
                        script.contains("--user-data-dir=\"\(path.path)\""),
                        script.contains("--profile-directory=Default")
                    {
                        p.accounts = map[original] ?? []
                    }
                }
                if (try? p.checkDirectory()) != nil { result.append(p) }
            }
        }
        return result
    }
}
