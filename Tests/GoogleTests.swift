import Foundation

extension Smoke {
    static func testGoogle(_ originals: [Profile]) throws {
        var p = originals[0]
        var other = originals[1]
        p.accounts = [
            Account(service: "Google", user: "ONE@example.org", chromePrimary: true, googleState: .active),
            Account(service: "Google", user: "second+alias@example.org", googleState: .missing),
            Account(service: "Google", user: "last@example.com", googleState: .verification),
        ]
        let saved = try JSONEncoder().encode(p)
        try expect(try JSONDecoder().decode(Profile.self, from: saved) == p, "preserve account history")
        var card = p
        let chat = Account(service: "ChatGPT", user: "one@example.org")
        let legacy = Account(service: "Claude", user: "old@example.org", observation: .previous)
        card.accounts = [chat, p.accounts[1], legacy, p.accounts[0], p.accounts[2]]
        let originalOrder = card.accounts
        try expect(
            card.homeAccounts == [p.accounts[0], p.accounts[2], chat]
                && card.history == [p.accounts[1], legacy]
                && card.accounts == originalOrder,
            "separate history while preserving order and primary account")
        other.accounts.append(Account(service: "Google", user: "One@example.org"))
        other.accounts.append(Account(service: "Claude", user: "one@example.org"))
        let groups = AccountGroup.find(in: [p, other], query: " One@EXAMPLE.org ")
        try expect(
            groups.count == 1 && groups.first?.owners == 2 && groups.first?.entries.count == 3,
            "reverse lookup across profiles")
        for dest in GoogleDestination.allCases {
            guard let url = dest.url(for: p.accounts[1].user),
                let c = URLComponents(url: url, resolvingAgainstBaseURL: false)
            else { throw Problem("bad URL") }
            try expect(
                url.absoluteString.contains("%2B")
                    && c.queryItems == [URLQueryItem(name: "authuser", value: p.accounts[1].user)] && c.scheme == "https",
                "no index or unescaped plus")
            try expect(dest.url(for: "foo@example.org&authuser=1") == nil, "reject query injection")
        }
        print("Account history, reverse lookup and account URLs OK")
    }
}
