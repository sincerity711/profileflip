import Foundation

extension Smoke {
    static func testGoogle(_ originals: [Profile]) throws {
        var p = originals[0]
        var other = originals[1]
        p.accounts = [
            Account(service: "Google", user: "ONE@example.org"),
            Account(service: "Google", user: "second+alias@example.org"),
        ]
        p.checkedAt = Date()
        p.addons = [Addon(id: "temporary", name: "Local extension")]
        p.inherited = ["Bookmarks"]
        let saved = try JSONEncoder().encode(p)
        var json = try JSONSerialization.jsonObject(with: saved) as! [String: Any]
        try expect(Set(json.keys) == ["id", "name", "browser", "color", "badge", "path", "identity", "primary"],
            "only launcher configuration is serializable")
        json["accounts"] = [["user": "obsolete@example.org", "service": "Google"]]
        json["addons"] = [["id": "old", "name": "Private"]]
        json["checkedAt"] = 0
        let oldData = try JSONSerialization.data(withJSONObject: json)
        let decoded = try JSONDecoder().decode(Profile.self, from: oldData)
        try expect(decoded == originals[0], "ignore legacy accounts and inventory even when present")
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
        print("Configuration privacy, reverse lookup and account URLs OK")
    }
}
