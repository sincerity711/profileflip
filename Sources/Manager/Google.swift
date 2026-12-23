import Foundation

enum GoogleDestination: String, CaseIterable {
    case gmail = "Gmail"
    case gemini = "Gemini"
    case account = "Google 账户"
    case drive = "Google 云端硬盘"
    var base: String {
        switch self {
        case .gmail: return "https://mail.google.com/mail/"
        case .gemini: return "https://gemini.google.com/app"
        case .account: return "https://myaccount.google.com/"
        case .drive: return "https://drive.google.com/drive/"
        }
    }
    func url(for email: String) -> URL? {
        guard GoogleIdentity.valid(email), var parts = URLComponents(string: base) else { return nil }
        parts.queryItems = [URLQueryItem(name: "authuser", value: email.trimmed)]
        // A literal '+' in a query parameter can otherwise be interpreted as a space.
        parts.percentEncodedQuery = parts.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        return parts.url
    }
}

enum GoogleIdentity {
    enum State: String, Codable {
        case listed = "列表可见"
        case active = "已核对可用"
        case verification = "需验证"
        case signedOut = "已退出"
        case missing = "本次未见"
    }
    static let chooser = URL(
        string: "https://accounts.google.com/AccountChooser?hl=en&continue=https%3A%2F%2Fmyaccount.google.com%2F")!
    static let expression = try! NSRegularExpression(
        pattern: #"(?i)(?<![a-z0-9._%+\-])[a-z0-9._%+\-]+@[a-z0-9\-]+(?:\.[a-z0-9\-]+)*\.[a-z]{2,63}(?![a-z0-9_\-])"#)
    static func valid(_ text: String) -> Bool {
        let range = NSRange(text.startIndex..., in: text)
        return text.utf8.count <= 254 && expression.firstMatch(in: text, range: range)?.range == range
    }
}

extension Account {
    var isGoogle: Bool {
        ["google", "google chrome", "gmail", "google mail"].contains(service.trimmed.lowercased())
            && GoogleIdentity.valid(user.trimmed)
    }
    var lookupKey: String {
        if (sessionHint == true && user == "身份待确认") || douyinState == .loggedInUnknown { return "session:" + service.lowercased() }
        return user.trimmed.lowercased()
    }
    var googleSummary: String? {
        guard isGoogle else { return nil }
        let parts = [chromePrimary == true ? "Chrome 主账户" : nil, googleState.map { "网页 · " + $0.rawValue }]
        let label = parts.compactMap { $0 }.joined(separator: "  ·  ")
        return label.isEmpty ? nil : label
    }
}

struct AccountGroup: Identifiable {
    struct Entry: Identifiable {
        let profile: Profile
        let account: Account
        var id: String { profile.id + "/" + account.id }
    }
    let id: String
    let entries: [Entry]
    var owners: Int { Set(entries.map(\.profile.id)).count }
    static func find(in profiles: [Profile], query: String) -> [AccountGroup] {
        let q = query.trimmed
        let entries = profiles.flatMap { p in
            p.accounts.compactMap { a -> Entry? in
                guard
                    q.isEmpty || p.name.localizedCaseInsensitiveContains(q)
                        || a.searchable.localizedCaseInsensitiveContains(q)
                else { return nil }
                return Entry(profile: p, account: a)
            }
        }
        return Dictionary(grouping: entries, by: { $0.account.lookupKey }).map {
            AccountGroup(id: $0.key, entries: $0.value)
        }
        .sorted { a, b in
            if (a.id == q.lowercased()) != (b.id == q.lowercased()) { return a.id == q.lowercased() }
            if a.owners != b.owners { return a.owners > b.owners }
            return a.id < b.id
        }
    }
}
