import AppKit
import Foundation
import SQLite3

extension Smoke {
    static func testEdgeAndDouyin(layout: Layout, db: Database, shortcuts: Shortcuts) throws {
        // 1. Backward-compatible decoding of legacy Chrome Profile JSON (no "browser" key)
        let legacyJSON = """
            {"id":"\(UUID().uuidString)","name":"Legacy","color":1,"badge":"L","path":"/tmp/legacy","identity":"1:2","primary":false}
            """
        let decodedLegacy = try JSONDecoder().decode(Profile.self, from: Data(legacyJSON.utf8))
        try expect(decodedLegacy.browser == .chrome && decodedLegacy.appearance == "chrome-corner-v2-1-L", "legacy chrome decode")

        // 1b. Persistent volumeUUID:inode identity + legacy st_dev:inode migration across macOS reboots
        let rebootDir = layout.data(for: .chrome).appendingPathComponent("reboot-test")
        try rebootDir.appendingPathComponent("Default").makeDirectory()
        var st = stat()
        try expect(lstat(rebootDir.path, &st) == 0, "lstat reboot test dir")
        let stableIdentity = try rebootDir.identity()
        try expect(stableIdentity.contains("-") && stableIdentity.hasSuffix(":\(st.st_ino)"), "volumeUUID identity")
        let staleDevIdentity = "16777232:\(st.st_ino)"
        let wrongInoIdentity = "16777232:\(st.st_ino + 1)"
        try expect(try rebootDir.matchesIdentity(staleDevIdentity), "accept legacy st_dev change with same inode")
        try expect(!(try rebootDir.matchesIdentity(wrongInoIdentity)), "reject changed inode")
        let legacyProfile = Profile(
            name: "Reboot Test", browser: .chrome, color: 0, badge: "R", path: rebootDir.path,
            identity: staleDevIdentity, primary: false)
        try legacyProfile.checkDirectory()
        try db.save(legacyProfile)
        let migrated = try db.all().first { $0.id == legacyProfile.id }
        try expect(migrated?.identity == stableIdentity, "auto-migrate legacy st_dev identity to volumeUUID")
        try db.remove(migrated!)
        try fm.removeItem(at: rebootDir)

        // 1c. Unreadable Last Version (e.g. macOS AppProtection EPERM) must not block prepare()
        let protectedDir = layout.data(for: .chrome).appendingPathComponent("protected-last-version")
        try protectedDir.appendingPathComponent("Default").makeDirectory()
        let lastFile = protectedDir.appendingPathComponent("Last Version")
        try Data("1.0.0.0".utf8).write(to: lastFile)
        try fm.setAttributes([.posixPermissions: 0o000], ofItemAtPath: lastFile.path)
        defer {
            try? fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: lastFile.path)
            try? fm.removeItem(at: protectedDir)
        }
        let protectedProfile = Profile(
            name: "Protected", browser: .chrome, color: 0, badge: "P", path: protectedDir.path,
            identity: try protectedDir.identity(), primary: true)
        if layout.app(for: .chrome) != nil {
            _ = try Browser(layout: layout).prepare(protectedProfile, custom: false)
        }

        // 2. Edge icons & assets
        try expect(Artwork.logo("edge") != nil && Artwork.logo("edge-2") != nil && Artwork.logo("douyin") != nil, "edge and douyin logo assets")
        let chromeImg = Artwork.image(2, "E", kind: .chrome).tiffRepresentation
        let edgeImg = Artwork.image(2, "E", kind: .edge).tiffRepresentation
        try expect(chromeImg != nil && edgeImg != nil && chromeImg != edgeImg, "edge artwork distinct from chrome")

        // 3. Edge Discovery & Primary + Isolated profile creation
        let edgePrimaryRoot = layout.primary(for: .edge)
        try edgePrimaryRoot.appendingPathComponent("Default").makeDirectory()
        try Data("{}".utf8).write(to: edgePrimaryRoot.appendingPathComponent("Local State"))
        // Add an Edge Add-ons extension and a Chrome Web Store extension in Edge Default
        let edgeExtID = String(repeating: "e", count: 32)
        let chromeExtID = String(repeating: "c", count: 32)
        let edgeExtDir = edgePrimaryRoot.appendingPathComponent("Default/Extensions/\(edgeExtID)/1.0")
        let chromeExtDir = edgePrimaryRoot.appendingPathComponent("Default/Extensions/\(chromeExtID)/1.0")
        try edgeExtDir.makeDirectory()
        try chromeExtDir.makeDirectory()
        try JSONSerialization.data(withJSONObject: [
            "name": "Edge Native Addon",
            "update_url": "https://edge.microsoft.com/extensionwebstorebase/v1/crx",
        ]).write(to: edgeExtDir.appendingPathComponent("manifest.json"))
        try JSONSerialization.data(withJSONObject: [
            "name": "Chrome Store Addon",
            "update_url": "https://clients2.google.com/service/update2/crx",
        ]).write(to: chromeExtDir.appendingPathComponent("manifest.json"))

        let discovered = Discovery(layout: layout).scan(excluding: try db.all())
        guard let edgePrimary = discovered.first(where: { $0.browser == .edge && $0.primary }) else {
            throw Problem("FAIL: Edge Default not discovered")
        }
        try expect(edgePrimary.name == "Edge Default" && edgePrimary.badge == "E", "edge default naming")
        try db.save(edgePrimary)
        try expect(
            Discovery(layout: layout).scan(excluding: try db.all()).allSatisfy { $0.identity != edgePrimary.identity },
            "edge discovery dedupe")

        let inspected = Inheritance.inspectExtensions(edgePrimary)
        try expect(!inspected.blocked && inspected.list.count == 2, "edge extension scan")
        let edgeAddon = inspected.list.first { $0.id == edgeExtID }
        let chromeAddon = inspected.list.first { $0.id == chromeExtID }
        try expect(
            edgeAddon?.storeURL?.absoluteString == "https://microsoftedge.microsoft.com/addons/detail/" + edgeExtID,
            "edge addon store URL")
        try expect(
            chromeAddon?.storeURL?.absoluteString == "https://chromewebstore.google.com/detail/" + chromeExtID,
            "chrome addon store URL")

        var createdEdge: Profile?
        try Inheritance().create(
            layout: layout, name: "Edge Work", browser: .edge, color: 5, badge: "EW", source: nil
        ) { p in
            try expect(p.browser == .edge && p.path.contains("/Edge Profiles/"), "edge profile dir")
            try expect(p.appearance == "edge-corner-v2-5-EW", "edge appearance key")
            try expect(p.matches("edge") && p.matches("Microsoft Edge") && !p.matches("Chrome"), "edge search match")
            try shortcuts.install(p, replacing: nil) { try db.save(p) }
            try expect(shortcuts.owns(layout.shortcut(p), p), "edge shortcut")
            createdEdge = p
        }
        guard var edgeProfile = createdEdge else { throw Problem("FAIL: edge profile missing") }

        // Cross-browser inheritance guard: inheriting into Edge from Chrome primary must fail
        let chromePrimaryRoot = layout.primary(for: .chrome)
        try chromePrimaryRoot.appendingPathComponent("Default").makeDirectory()
        let chromePrimary = Profile(
            name: "Default", browser: .chrome, color: 0, badge: "D", path: chromePrimaryRoot.path,
            identity: try chromePrimaryRoot.identity(), primary: true)
        try db.save(chromePrimary)
        do {
            let badPlan = Inheritance(bookmarks: true)
            try badPlan.create(
                layout: layout, name: "Bad Cross", browser: .edge, color: 1, badge: "X", source: chromePrimary
            ) { _ in }
            throw Problem("FAIL: cross-browser inheritance allowed")
        } catch {
            try expect(error.localizedDescription.contains("Edge Default"), "reject cross-browser inherit")
        }

        // 4. Snappy decompression test (literal + back-reference copy)
        // Uncompressed: "hello hello!" (12 bytes)
        // Snappy: varint(12)=0x0c, literal 6 bytes "hello " (tag=(5<<2)|0=0x14), copy-1byte len=5 off=6 (tag=((5-4)<<2)|1=0x05, 0x06), literal 1 byte "!" (tag=0x00, '!')
        let snappySample = Data([0x0c, 0x14, 0x68, 0x65, 0x6c, 0x6c, 0x6f, 0x20, 0x05, 0x06, 0x00, 0x21])
        let decompressed = Snappy.decompress(snappySample)
        try expect(decompressed == Data("hello hello!".utf8), "snappy decompression")

        // 5. Douyin Account Detection Tests (Cookies + LevelDB WAL + Snappy SSTable + IndexedDB)
        let now = Date(timeIntervalSince1970: 1_797_900_000)
        let futureUTC = Int64((now.timeIntervalSince1970 + 86400 + 11_644_473_600) * 1_000_000)
        let pastUTC = Int64((now.timeIntervalSince1970 - 86400 + 11_644_473_600) * 1_000_000)
        let recentUTC = Int64((now.timeIntervalSince1970 - 60 + 11_644_473_600) * 1_000_000)

        // 5a. Empty profile -> missing
        let emptyResult = DouyinIdentity.detect(in: edgeProfile, now: now)
        try expect(emptyResult.state == .missing && !emptyResult.blocked, "empty douyin missing")

        // 5b. Non-douyin host cookie + guest ttwid cookie -> still missing
        try writeCookiesDB(
            at: edgeProfile.user.appendingPathComponent("Cookies"),
            rows: [
                ("notdouyin.com", "sessionid", "", futureUTC, 1, recentUTC),
                (".douyin.com", "ttwid", "", futureUTC, 1, recentUTC),
            ])
        try expect(DouyinIdentity.detect(in: edgeProfile, now: now).state == .missing, "ignore guest and spoofing host")

        // 5c. Active Douyin session cookie only -> loggedInUnknown
        try writeCookiesDB(
            at: edgeProfile.user.appendingPathComponent("Cookies"),
            rows: [
                (".douyin.com", "sessionid", "", futureUTC, 1, recentUTC),
                (".douyin.com", "uid_tt", "", futureUTC, 1, recentUTC),
            ])
        let cookieOnly = DouyinIdentity.detect(in: edgeProfile, now: now)
        try expect(cookieOnly.state == .loggedInUnknown && cookieOnly.lastActivity != nil, "cookie-only loggedInUnknown")

        // Apply unknown detection -> adds placeholder
        try expect(edgeProfile.applyDouyinDetection(cookieOnly), "apply unknown detection")
        try expect(
            edgeProfile.accounts.count == 1 && edgeProfile.accounts[0].isDouyin
                && edgeProfile.accounts[0].douyinState == .loggedInUnknown,
            "placeholder account added")

        // 5d. Add LevelDB WAL log with nested JSON user info -> active with nickname + unique_id + sec_uid
        let lsDir = edgeProfile.user.appendingPathComponent("Local Storage/leveldb")
        try lsDir.makeDirectory()
        let userPayload = #"{"userInfo":"{\"nickname\":\"小笼包测试\",\"unique_id\":\"dy_xiaolongbao\",\"uid\":\"8899112233\",\"sec_uid\":\"MS4wLjABAAAA_testSecUid123456\"}"}"#
        let storageKey = Data("_https://www.douyin.com\0\u{01}user_info".utf8)
        let storageVal = Data("\u{01}".utf8) + Data(userPayload.utf8)
        let walData = buildLevelDBLog(seq: 10, puts: [(storageKey, storageVal)], deletes: [])
        try walData.write(to: lsDir.appendingPathComponent("000010.log"))

        let activeResult = DouyinIdentity.detect(in: edgeProfile, now: now)
        try expect(
            activeResult.state == .active && activeResult.nickname == "小笼包测试"
                && activeResult.uniqueID == "dy_xiaolongbao" && activeResult.uid == "8899112233"
                && activeResult.secUID == "MS4wLjABAAAA_testSecUid123456",
            "localStorage WAL extraction")
        try expect(activeResult.displayUser == "小笼包测试（抖音号：dy_xiaolongbao）", "douyin display user")

        // Upgrade placeholder in place (no duplicate account!)
        edgeProfile.applyDouyinDetection(activeResult)
        try expect(
            edgeProfile.accounts.count == 1 && edgeProfile.accounts[0].douyinState == .active
                && edgeProfile.accounts[0].user == "小笼包测试（抖音号：dy_xiaolongbao）"
                && edgeProfile.accounts[0].symbol == "douyin",
            "upgrade placeholder in place")

        // Search & AccountGroup reverse lookup for Douyin
        try expect(edgeProfile.matches("抖音") && edgeProfile.matches("dy_xiaolongbao") && edgeProfile.matches("小笼包"), "douyin profile search")
        let groups = AccountGroup.find(in: [edgeProfile], query: "dy_xiaolongbao")
        try expect(groups.count == 1 && groups[0].entries.count == 1, "douyin account reverse lookup")

        // DouyinDestination URL safety
        try expect(
            DouyinDestination.profile.url(secUID: "MS4wLjABAAAA_testSecUid123456")?.absoluteString
                == "https://www.douyin.com/user/MS4wLjABAAAA_testSecUid123456",
            "douyin secUID profile URL")
        try expect(
            DouyinDestination.profile.url(secUID: "../evil?x=1")?.absoluteString == "https://www.douyin.com/user/self",
            "douyin reject bad secUID")

        // 5e. Deletion tombstone in newer WAL overrides older user_info -> falls back to loggedInUnknown
        let deleteWal = buildLevelDBLog(seq: 20, puts: [], deletes: [storageKey])
        try deleteWal.write(to: lsDir.appendingPathComponent("000020.log"))
        let afterDelete = DouyinIdentity.detect(in: edgeProfile, now: now)
        try expect(afterDelete.state == .loggedInUnknown, "leveldb deletion tombstone respected")

        // 5f. IndexedDB detection (creator.douyin.com) with a different account -> preserves old account as signedOut
        let idbDir = edgeProfile.user.appendingPathComponent("IndexedDB/https_creator.douyin.com_0.indexeddb.leveldb")
        try idbDir.makeDirectory()
        let creatorPayload = Data([0xff, 0x0d]) + Data(#"{"nickname":"创作者二号","short_id":"99887766"}"#.utf8)
        let idbWal = buildLevelDBLog(seq: 1, puts: [(Data("rec1".utf8), creatorPayload)], deletes: [])
        try idbWal.write(to: idbDir.appendingPathComponent("000001.log"))
        let idbResult = DouyinIdentity.detect(in: edgeProfile, now: now)
        try expect(
            idbResult.state == .active && idbResult.nickname == "创作者二号" && idbResult.uniqueID == "99887766",
            "indexeddb creator extraction")
        edgeProfile.applyDouyinDetection(idbResult)
        try expect(
            edgeProfile.accounts.count == 2
                && edgeProfile.accounts[0].douyinState == .signedOut
                && edgeProfile.accounts[1].douyinState == .active,
            "preserve previous douyin account as signedOut on switch")

        // 5g. Expired session cookies -> signedOut
        try writeCookiesDB(
            at: edgeProfile.user.appendingPathComponent("Cookies"),
            rows: [(".douyin.com", "sessionid", "", pastUTC, 1, pastUTC)])
        let expiredResult = DouyinIdentity.detect(in: edgeProfile, now: now)
        try expect(expiredResult.state == .signedOut, "expired cookie -> signedOut")
        edgeProfile.applyDouyinDetection(expiredResult)
        try expect(edgeProfile.accounts.allSatisfy { $0.douyinState == .signedOut }, "mark all douyin signedOut")

        // Persist Edge profile with Douyin accounts to SQLite and verify round-trip
        try db.save(edgeProfile)
        let reloaded = try db.all().first { $0.id == edgeProfile.id }
        try expect(reloaded == edgeProfile, "sqlite round-trip edge + douyin")

        // Session indicators are local hints, never proof of the owner of a saved label.
        let cookies = edgeProfile.user.appendingPathComponent("Cookies")
        let rows = Website.supported.map { ("." + $0.domain, $0.markers[0], "fixture-only", futureUTC, Int64(1), recentUTC) }
        try writeCookiesDB(at: cookies, rows: rows)
        let valid = Data("_https://chatgpt.com\0\u{01}currentUser".utf8)
        let other = Data("_https://notgithub.com\0\u{01}user_info".utf8)
        let value = Data("\u{01}".utf8) + Data(#"{"email":"new@example.org","ignore":"fixture-only"}"#.utf8)
        try buildLevelDBLog(seq: 30, puts: [(valid, value), (other, value)], deletes: [])
            .write(to: lsDir.appendingPathComponent("000030.log"))
        let saved = Account(service: "ChatGPT", user: "old@example.org")
        edgeProfile.accounts.append(saved)
        guard let snapshot = WebsiteAccounts.read(edgeProfile, now: now) else { throw Problem("snapshot") }
        snapshot.apply(to: &edgeProfile)
        snapshot.apply(to: &edgeProfile)
        let hints = edgeProfile.accounts.filter { $0.sessionHint == true }
        try expect(hints.count == Website.supported.count && Set(hints.map(\.service)).count == hints.count, "one hint per site")
        try expect(hints.first { $0.service == "ChatGPT" }?.user == "new@example.org", "cached identity")
        try expect(hints.first { $0.service == "GitHub" }?.user == "身份待确认", "reject spoofed origin")
        try expect(edgeProfile.accounts.contains(saved), "preserve previous labels")
        try expect(!String(decoding: try JSONEncoder().encode(edgeProfile), as: UTF8.self).contains("fixture-only"), "metadata only")
        try fm.removeItem(at: cookies)
        WebsiteAccounts.read(edgeProfile, now: now)?.apply(to: &edgeProfile)
        try expect(edgeProfile.accounts.filter { $0.sessionHint == true } == hints, "unavailable keeps history")
        try writeCookiesDB(at: cookies, rows: [
            ("notgithub.com", "user_session", "", futureUTC, 1, recentUTC),
            (".github.com", "user_session", "", pastUTC, 1, pastUTC),
            (".github.com", "theme", "", futureUTC, 1, recentUTC),
        ])
        WebsiteAccounts.read(edgeProfile, now: now)?.apply(to: &edgeProfile)
        try expect(!edgeProfile.accounts.contains { $0.sessionHint == true } && edgeProfile.accounts.contains(saved),
            "expiry, unrelated markers and spoofed domains")
        print("Website sessions, account identities and expiry OK")

        // Optional integration check against an explicitly supplied LevelDB fixture.
        if let path = ProcessInfo.processInfo.environment["MP_TEST_LEVELDB"], !path.isEmpty {
            let sample = ChromiumLevelDB.readAll(in: URL(fileURLWithPath: path))
            try expect(sample.readable && !sample.entries.isEmpty, "LevelDB sample read")
        }

        print("Edge support, Snappy/LevelDB reader, and Douyin account detection OK")
    }

    private static func writeCookiesDB(
        at url: URL, rows: [(host: String, name: String, value: String, expires: Int64, hasExpires: Int64, lastAccess: Int64)]
    ) throws {
        try? fm.removeItem(at: url)
        var db: OpaquePointer?
        guard sqlite3_open(url.path, &db) == SQLITE_OK, let db else { throw Problem("cannot create test cookies db") }
        defer { sqlite3_close(db) }
        let create = """
            CREATE TABLE cookies (
                creation_utc INTEGER NOT NULL,
                host_key TEXT NOT NULL,
                name TEXT NOT NULL,
                value TEXT NOT NULL,
                expires_utc INTEGER NOT NULL,
                has_expires INTEGER NOT NULL,
                last_access_utc INTEGER NOT NULL
            );
            """
        guard sqlite3_exec(db, create, nil, nil, nil) == SQLITE_OK else { throw Problem("create cookies table failed") }
        var stmt: OpaquePointer?
        let insert = "INSERT INTO cookies VALUES (?,?,?,?,?,?,?)"
        guard sqlite3_prepare_v2(db, insert, -1, &stmt, nil) == SQLITE_OK, let stmt else { throw Problem("prepare failed") }
        defer { sqlite3_finalize(stmt) }
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        for row in rows {
            sqlite3_reset(stmt)
            sqlite3_bind_int64(stmt, 1, row.lastAccess)
            sqlite3_bind_text(stmt, 2, row.host, -1, transient)
            sqlite3_bind_text(stmt, 3, row.name, -1, transient)
            sqlite3_bind_text(stmt, 4, row.value, -1, transient)
            sqlite3_bind_int64(stmt, 5, row.expires)
            sqlite3_bind_int64(stmt, 6, row.hasExpires)
            sqlite3_bind_int64(stmt, 7, row.lastAccess)
            guard sqlite3_step(stmt) == SQLITE_DONE else { throw Problem("insert cookie failed") }
        }
    }

    private static func buildLevelDBLog(seq: UInt64, puts: [(Data, Data)], deletes: [Data]) -> Data {
        func appendVarint(_ v: Int, to buf: inout [UInt8]) {
            var n = UInt64(v)
            while n >= 0x80 {
                buf.append(UInt8((n & 0x7f) | 0x80))
                n >>= 7
            }
            buf.append(UInt8(n))
        }
        var batch = [UInt8]()
        var s = seq
        for _ in 0..<8 {
            batch.append(UInt8(s & 0xff))
            s >>= 8
        }
        var count = UInt32(puts.count + deletes.count)
        for _ in 0..<4 {
            batch.append(UInt8(count & 0xff))
            count >>= 8
        }
        for (k, v) in puts {
            batch.append(1)
            appendVarint(k.count, to: &batch)
            batch.append(contentsOf: k)
            appendVarint(v.count, to: &batch)
            batch.append(contentsOf: v)
        }
        for k in deletes {
            batch.append(0)
            appendVarint(k.count, to: &batch)
            batch.append(contentsOf: k)
        }
        var record = [UInt8]()
        record.append(contentsOf: [0, 0, 0, 0])  // crc placeholder
        record.append(UInt8(batch.count & 0xff))
        record.append(UInt8((batch.count >> 8) & 0xff))
        record.append(1)  // Full record
        record.append(contentsOf: batch)
        return Data(record)
    }
}
