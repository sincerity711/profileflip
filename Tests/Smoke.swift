import AppKit

@main
struct Smoke {
    static func expect(_ flag: Bool, _ message: String) throws {
        if !flag { throw Problem("FAIL: " + message) }
    }
    static func checkTranslations() throws {
        func catalog(_ language: AppLanguage) throws -> [String: String] {
            let url = URL(fileURLWithPath: "Resources/\(language.rawValue).lproj/Localizable.strings")
            let contents = try PropertyListSerialization.propertyList(from: Data(contentsOf: url), format: nil)
            guard let labels = contents as? [String: String], !labels.isEmpty else { throw Problem("Empty catalog") }
            return labels
        }
        let en = try catalog(.english), zh = try catalog(.chinese)
        try expect(en.keys == zh.keys, "Translation keys differ")
        for (key, value) in en {
            let chinese = zh[key]!
            try expect(!value.isEmpty && !chinese.isEmpty &&
                value.components(separatedBy: "%@").count == chinese.components(separatedBy: "%@").count,
                "Missing text or mismatched placeholders for " + key)
        }
        let english = AppLanguage.current == .english
        try expect(L("menu.file") == (english ? "File" : "文件"), "Menu language")
        try expect(localizedCount("count.profiles", 1) == (english ? "1 profile" : "1 个浏览器"), "Singular")
        try expect(localizedCount("count.profiles", 2) == (english ? "2 profiles" : "2 个浏览器"), "Plural")
        let account = Account(service: "知乎", sessionHint: true)
        try expect(account.displayService == (english ? "Zhihu" : "知乎") &&
            account.displayUser == (english ? "Identity unknown" : "身份待确认"), "Session label")
        print("Verified \(en.count) translation pairs and \(AppLanguage.current.rawValue) labels")
    }
    @MainActor static func main() async throws {
        _ = NSApplication.shared
        try checkTranslations()
        let root = fm.temporaryDirectory.appendingPathComponent("MP Tests " + UUID().uuidString).canonical
        let fake = root.appendingPathComponent("Test Manager.app")
        try fake.appendingPathComponent("Contents").makeDirectory()
        try fm.copyItem(
            at: URL(fileURLWithPath: fm.currentDirectoryPath).appendingPathComponent(".build/Helpers"),
            to: fake.appendingPathComponent("Contents/Helpers"))
        let layout = Layout(home: root, manager: fake)
        let browser = Browser(layout: layout)
        let shortcuts = Shortcuts(layout: layout)
        let db = try Database(layout)
        var all = [Profile]()
        let discovery = Discovery(layout: layout)
        do {
            for i in 1...3 {
                try Inheritance().create(layout: layout, name: "Isolated \(i)", color: i, badge: "\(i)", source: nil)
                { p in
                    try shortcuts.install(p, replacing: nil) { try db.save(p) }
                    try expect(shortcuts.owns(layout.shortcut(p), p), "shortcut")
                    all.append(p)
                }
            }
            try testGoogle(all)
            // A fresh manager should pick up managed accounts without user interaction.
            let preferences = all[1].user.appendingPathComponent("Preferences")
            try Data(#"{"account_info":[{"email":"auto@example.org"},{"email":"AUTO@example.org"}]}"#.utf8)
                .write(to: preferences)
            let manager = Manager(layout: layout)
            for _ in 0..<100 {
                if manager.profile(all[1].id)?.accounts.count == 1 { break }
                try await Task.sleep(nanoseconds: 50_000_000)
            }
            try expect(manager.profile(all[1].id)?.accounts.map(\.user) == ["auto@example.org"], "startup account refresh")
            try expect(try Database(layout).all() == all, "automatic reads must not write accounts")
            try fm.removeItem(at: preferences)
            try manager.reload()
            try expect(manager.profile(all[1].id)?.accounts.isEmpty == true, "no cached accounts after reload")
            print("Read-only automatic account refresh OK")
            let edgeRoot = root.appendingPathComponent("edge-douyin-suite")
            try edgeRoot.makeDirectory()
            let edgeLayout = Layout(home: edgeRoot, manager: fake)
            try testEdgeAndDouyin(layout: edgeLayout, db: try Database(edgeLayout), shortcuts: Shortcuts(layout: edgeLayout))
            var edited = all[0]
            edited.name = "Research"
            edited.badge = "R"
            edited.accounts = [Account(service: "Claude", user: "test@invalid.example")]
            try shortcuts.install(edited, replacing: all[0]) { try db.save(edited) }
            all[0] = edited
            all[0].accounts = []
            try expect(try Database(layout).all() == all, "only launcher configuration persists")
            try expect(edited.matches("test@") && edited.matches("clAuDe"), "search")
            try expect(Account(address: "javascript:alert(1)").site == nil, "url")
            let file = edited.root.appendingPathComponent("SingletonLock")
            try fm.createSymbolicLink(atPath: file.path, withDestinationPath: "invalid-9999999")
            try expect(browser.state(edited).message != nil, "unknown lock")
            try fm.removeItem(at: file)
            let last = edited.root.appendingPathComponent("Last Version")
            try Data("9999.0.0.0".utf8).write(to: last)
            do {
                _ = try browser.prepare(edited, custom: false)
                throw Problem("FAIL: downgrade allowed")
            } catch { try expect(error.localizedDescription == L("error.downgrade", "Chrome", "Chrome"), "downgrade") }
            try fm.removeItem(at: last)
            let prefs = try Inheritance.cleanPreferences(
                Data(#"{"browser":{"show_home_button":true,"other":"secret"},"accounts":["secret"]}"#.utf8))
            try expect(!String(decoding: prefs, as: UTF8.self).contains("secret"), "preferences")
            let folder: [String: Any] = [
                "type": "folder", "name": "Foo",
                "children": [
                    ["type": "url", "name": "A", "url": "https://example.org/", "meta_info": "secret"],
                    ["type": "url", "name": "B", "url": "javascript:secret"],
                ],
            ]
            let marks = try Inheritance.cleanBookmarks(
                JSONSerialization.data(withJSONObject: [
                    "roots": ["bookmark_bar": folder, "other": folder, "synced": folder]
                ]))
            try expect(!String(decoding: marks, as: UTF8.self).contains("secret"), "bookmarks")
            try prefs.write(to: edited.user.appendingPathComponent("Preferences"))
            try marks.write(to: edited.user.appendingPathComponent("Bookmarks"))
            try layout.primary.appendingPathComponent("Default").makeDirectory()
            let source = Profile(
                name: "Default", color: 0, badge: "", path: layout.primary.path,
                identity: try layout.primary.identity(), primary: true)
            try prefs.write(to: source.user.appendingPathComponent("Preferences"))
            try marks.write(to: source.user.appendingPathComponent("Bookmarks"))
            try Data("not inherited".utf8).write(to: source.user.appendingPathComponent("History"))
            try db.save(source)
            try expect(
                Account(service: "GPT").symbol == "chatgpt"
                    && Account(service: "Mail", address: "https://mail.google.com/").symbol == "gmail", "service logo"
            )
            try expect(Account(service: "test", address: "https://notgoogle.com/").symbol == nil, "domain boundary")
            try expect(Artwork.logo("chrome-1") != nil && Artwork.logo("claude") != nil, "logo assets")
            do {
                try db.remove(source)
                throw Problem("FAIL: removed primary")
            } catch { try expect(error.localizedDescription == L("error.protected"), "protect primary") }
            let extensionDir = source.user.appendingPathComponent("Extensions/" + String(repeating: "d", count: 32) + "/1.0")
            for (locale, label) in [("en", "Notes"), ("zh_CN", "笔记")] {
                let directory = extensionDir.appendingPathComponent("_locales/" + locale)
                try directory.makeDirectory()
                try JSONSerialization.data(withJSONObject: ["title": ["message": label]])
                    .write(to: directory.appendingPathComponent("messages.json"))
            }
            try Data(#"{"name":"__MSG_title__","default_locale":"zh_CN"}"#.utf8)
                .write(to: extensionDir.appendingPathComponent("manifest.json"))
            let installed = Inheritance.inspectExtensions(source).list
            try expect(installed.first?.displayName == (AppLanguage.current == .english ? "Notes" : "笔记"), "Extension language")
            let a = Addon(id: String(repeating: "a", count: 32), name: "A", status: .installed)
            let b = Addon(id: String(repeating: "b", count: 32), name: "B", status: .installed)
            let candidates = Addon.available(from: [a, b, b, Addon(id: "../bad", name: "X")], excluding: [a])
            try expect(candidates == [b], "skip installed, duplicate and invalid extensions")
            var target = edited
            target.queueExtensions(candidates)
            target.queueExtensions(candidates)
            try expect(target.accounts == edited.accounts && target.addons.count == 1 &&
                target.addons[0].status == .pending && target.addons[0].storeURL?.absoluteString ==
                "https://chromewebstore.google.com/detail/" + b.id, "queue safely in existing profile")
            try db.save(target)
            try expect(try Database(layout).all().first { $0.id == target.id } == all[0], "no persisted extension list or account data")
            try expect(target.displayedExtensions([a, b]) == [a, b], "installed replaces pending")
            let plan = Inheritance(
                bookmarks: true, preferences: false, addons: [Addon(id: String(repeating: "a", count: 32), name: "A")]
            )
            try plan.create(layout: layout, name: "Clean", color: 2, badge: "C", source: source) { new in
                try expect(try fm.contentsOfDirectory(atPath: new.user.path) == ["Bookmarks"], "selected items only")
                try expect(
                    new.accounts.isEmpty && new.addons.first?.status == .pending,
                    "no sessions or silent extension installs")
                try db.save(new)
                let moved = layout.data.appendingPathComponent("moved-out")
                try fm.moveItem(at: new.root, to: moved)
                try expect(browser.state(new).message != nil, "missing directory")
                try new.user.makeDirectory()
                try expect(browser.state(new).message != nil, "different directory at same path")
                try fm.removeItem(at: new.root)
                try fm.moveItem(at: moved, to: new.root)
            }
            let found = discovery.scan(excluding: [])
            try expect(!found.isEmpty && discovery.scan(excluding: found).isEmpty, "scan must deduplicate")
            try expect(discovery.scan(excluding: try db.all()).isEmpty, "known paths")
            print("Storage, shortcuts, search, preflight, sanitized imports OK")
            if CommandLine.arguments.contains("--browser") {
                for p in all {
                    print("Starting", p.name)
                    try await browser.open(p, custom: true)
                    guard case .running(let app) = browser.state(p) else { throw Problem("missing process") }
                    print("Verified", app.processIdentifier)
                }
                var icons = Set<Data>()
                for p in all {
                    try await browser.open(p, custom: true)
                    try await Task.sleep(nanoseconds: 400_000_000)
                    guard case .running(let app) = browser.state(p), let data = app.icon?.tiffRepresentation else {
                        throw Problem("missing icon")
                    }
                    icons.insert(data)
                    if NSWorkspace.shared.frontmostApplication?.bundleIdentifier != "com.apple.loginwindow" {
                        try expect(app.isActive, "activation")
                        print("Activated", p.name, app.isActive)
                    }
                }
                try expect(icons.count == 3, "three distinct AppKit icons")
                try await browser.open(all[0], sites: [URL(string: "http://127.0.0.1:1/")!, URL(string: "http://127.0.0.1:2/")!], custom: true)
                try browser.quit(all[1])
                for _ in 0..<100 where browser.state(all[1]).running || browser.cloneInUse(all[1]) {
                    try await Task.sleep(nanoseconds: 100_000_000)
                }
                try expect(all.map { browser.state($0).running } == [true, false, true], "selective termination")
                try await browser.open(all[1], custom: true)
                print("Three independent processes, URL dispatch, quit and restart OK")
            }
            try await Task.sleep(nanoseconds: 1_500_000_000)
            for p in all where browser.state(p).running { try browser.quit(p) }
            for _ in 0..<100 where all.contains(where: { browser.state($0).running || browser.cloneInUse($0) }) {
                try await Task.sleep(nanoseconds: 100_000_000)
            }
            try expect(all.allSatisfy { !browser.state($0).running && !browser.cloneInUse($0) }, "cleanup")
            try db.remove(edited)
            try expect(
                edited.user.directory && Discovery(layout: layout).scan(excluding: try db.all()).count == 1,
                "data retained, can reimport")
            try fm.removeItem(at: root)
            print("PASS")
        } catch {
            for p in all where browser.state(p).running { try? browser.quit(p) }
            print("ERROR", error.localizedDescription, "isolated root", root.path)
            exit(1)
        }
    }
}
