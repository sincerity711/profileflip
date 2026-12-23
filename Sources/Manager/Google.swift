import Foundation

enum GoogleDestination: String, CaseIterable {
    case gmail = "Gmail"
    case gemini = "Gemini"
    case account = "google.account"
    case drive = "google.drive"
    var title: String {
        switch self {
        case .gmail, .gemini: return rawValue
        case .account, .drive: return L(rawValue)
        }
    }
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
    static let chooser = URL(
        string: "https://accounts.google.com/AccountChooser?continue=https%3A%2F%2Fmyaccount.google.com%2F")!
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
        if unknownIdentity { return "session:" + service.lowercased() }
        if isDouyin { return "douyin:" + (douyinUID ?? douyinHandle ?? user).lowercased() }
        return user.trimmed.lowercased()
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
