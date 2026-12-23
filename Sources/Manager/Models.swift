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
            throw Problem(L("error.folder") + "\n" + path)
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
        case .chrome: return L("extensions.chrome")
        case .edge: return L("extensions.edge")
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
        Layout(home: fm.homeDirectoryForCurrentUser, manager: Bundle.main.bundleURL)
    }
}

struct Account: Identifiable, Equatable {
    var id = UUID().uuidString
    var service = ""
    var user = ""
    var address = ""
    var source = ""
    var observed: Date?
    var douyinState: DouyinIdentity.State?
    var douyinChecked: Date?
    var douyinHandle: String?
    var douyinUID: String?
    var douyinSecUID: String?
    var sessionHint: Bool?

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
    var unknownIdentity: Bool { (sessionHint == true && user.isEmpty) || douyinState == .loggedInUnknown }
    var displayService: String {
        switch service {
        case "抖音": return L("service.douyin")
        case "哔哩哔哩": return L("service.bilibili")
        case "知乎": return L("service.zhihu")
        case "小红书": return L("service.rednote")
        default: return service
        }
    }
    var displayUser: String {
        if douyinState != nil {
            return DouyinIdentity.displayUser(nickname: user, uniqueID: douyinHandle, uid: douyinUID)
        }
        return unknownIdentity ? L("account.unknown") : user
    }
    var searchable: String {
        [
            service, displayService, displayUser, site?.host ?? "", douyinSummary ?? "",
            isGoogle ? "Google Gmail Gemini 谷歌" : "",
            isDouyin ? "抖音 Douyin \(douyinHandle ?? "") \(douyinUID ?? "")" : "",
        ].joined(separator: " ")
    }
}
struct Addon: Identifiable, Equatable {
    let id: String
    let name: String
    enum Status: String {
        case pending = "extensions.pending", installed = "extensions.installed"
        case failed = "extensions.failed", found = "extensions.found"
    }
    var localizedNames = [AppLanguage: String]()
    var displayName: String { localizedNames[AppLanguage.current.resolved] ?? name }
    var status: Status = .pending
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
    var checkedAt: Date?
    var root: URL { URL(fileURLWithPath: path, isDirectory: true) }
    var user: URL { root.appendingPathComponent("Default") }
    var appearance: String { "\(browser.logoPrefix)-corner-v2-\(color)-\(badge)" }

    // Only launcher configuration belongs in SQLite. Browser contents are transient.
    enum CodingKeys: String, CodingKey {
        case id, name, browser, color, badge, path, identity, primary
    }

    init(
        id: String = UUID().uuidString, name: String, browser: BrowserKind = .chrome, color: Int, badge: String,
        path: String, identity: String, primary: Bool
    ) {
        self.id = id
        self.name = name
        self.browser = browser
        self.color = color
        self.badge = badge
        self.path = path
        self.identity = identity
        self.primary = primary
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
    }

    func validate() throws {
        guard UUID(uuidString: id) != nil, (0..<7).contains(color), !name.trimmed.isEmpty, name.count <= 40,
            name.rangeOfCharacter(from: CharacterSet(charactersIn: "/:").union(.controlCharacters)) == nil,
            badge.count <= 2, badge.rangeOfCharacter(from: .controlCharacters) == nil
        else {
            throw Problem(L("error.name"))
        }
    }
    func checkDirectory() throws {
        guard root.canonical.path == path, try root.matchesIdentity(identity) else {
            throw Problem(L("error.profileFolder", name) + "\n" + path)
        }
        var info = stat()
        if lstat(user.path, &info) == 0 {
            guard info.st_mode & S_IFMT == S_IFDIR, user.canonical.path == user.path else {
                throw Problem(L("error.profileFolder", name) + "\n" + path)
            }
        } else if primary && (errno == EPERM || errno == EACCES) {
            // macOS AppProtection may restrict inspecting inside the browser's primary data folder.
        } else {
            throw Problem(L("error.profileFolder", name) + "\n" + path)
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
    private var error: Problem { Problem(L("error.storage") + "\n" + String(cString: sqlite3_errmsg(db))) }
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
        guard sqlite3_changes(db) == 1 else { throw Problem(L("error.changed")) }
    }
    func remove(_ p: Profile) throws {
        guard !p.primary else { throw Problem(L("error.protected")) }
        try execute("DELETE FROM profiles WHERE id=? AND identity=?", [p.id, p.identity])
    }
}

struct Discovery {
    let layout: Layout
    func scan(excluding profiles: [Profile]) -> [Profile] {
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
                guard primary || path.appendingPathComponent("Local State").exists
                    || UUID(uuidString: original) != nil else { continue }
                let suggested: String
                if primary {
                    suggested = kind.primarySuggestedName
                } else if UUID(uuidString: original) != nil {
                    suggested = (kind == .edge ? L("profile.recoveredEdge") : L("profile.recovered")) + original.prefix(6)
                } else {
                    suggested = original
                }
                var name = String(suggested.prefix(34))
                var n = 1
                while !names.insert(name.lowercased()).inserted {
                    n += 1
                    name = String(suggested.prefix(34)) + " \(n)"
                }
                let badge = primary ? kind.primaryDefaultBadge : String(name.prefix(1)).uppercased()
                let p = Profile(
                    name: name, browser: kind, color: primary ? 0 : 4, badge: badge,
                    path: path.path, identity: identity, primary: primary)
                if (try? p.checkDirectory()) != nil { result.append(p) }
            }
        }
        return result
    }
}
