import AppKit

extension Addon {
    static func available(from source: [Addon], excluding existing: [Addon]) -> [Addon] {
        var seen = Set(existing.map(\.id))
        return source.filter { $0.storeURL != nil && seen.insert($0.id).inserted }
    }
}

extension Profile {
    mutating func queueExtensions(_ choices: [Addon]) {
        addons += Addon.available(from: choices, excluding: addons).map {
            var pending = $0
            pending.status = .pending
            return pending
        }
    }
    func displayedExtensions(_ installed: [Addon]) -> [Addon] {
        let found = Set(installed.map(\.id))
        return addons.filter { !found.contains($0.id) && $0.status != .installed } + installed
    }
}

struct Inheritance {
    var bookmarks = false
    var preferences = false
    var addons = [Addon]()
    var isEmpty: Bool { !bookmarks && !preferences && addons.isEmpty }

    // Keep only folders and ordinary web links. Do not transfer sync IDs or metadata.
    static func cleanBookmarks(_ data: Data) throws -> Data {
        typealias Object = [String: Any]
        guard let json = try JSONSerialization.jsonObject(with: data) as? Object,
            let roots = json["roots"] as? [String: Object]
        else { throw Problem(L("error.bookmarks")) }
        var next = 3
        func clean(_ node: Object, rootID: Int? = nil) -> Object? {
            guard let name = node["name"] as? String, let type = node["type"] as? String else { return nil }
            if rootID == nil { next += 1 }
            var item: Object = ["type": type, "name": name, "id": String(rootID ?? next)]
            if type == "folder", let children = node["children"] as? [Object] {
                item["children"] = children.compactMap { clean($0) }
            } else if type == "url", let url = node["url"] as? String, Account(address: url).site != nil {
                item["url"] = url
            } else {
                return nil
            }
            return item
        }
        var output = [String: Object]()
        for (index, key) in ["bookmark_bar", "other", "synced"].enumerated() {
            guard let node = roots[key], node["type"] as? String == "folder",
                let result = clean(node, rootID: index + 1)
            else { throw Problem(L("error.bookmarkFolders")) }
            output[key] = result
        }
        return try JSONSerialization.data(withJSONObject: ["roots": output, "version": 1])
    }
    static func cleanPreferences(_ data: Data) throws -> Data {
        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        var output = [String: Any]()
        for (section, key) in [("bookmark_bar", "show_on_all_tabs"), ("browser", "show_home_button")] {
            if let group = json?[section] as? [String: Any], let value = group[key] as? NSNumber,
                CFGetTypeID(value) == CFBooleanGetTypeID()
            {
                output[section] = [key: value]
            }
        }
        return try JSONSerialization.data(withJSONObject: output)
    }
    func create(
        layout: Layout, name: String, browser: BrowserKind = .chrome, color: Int, badge: String, source: Profile?,
        save: (Profile) throws -> Void
    ) throws {
        let id = UUID().uuidString
        let dataDir = layout.data(for: browser)
        try dataDir.makeDirectory()
        let root = dataDir.appendingPathComponent(id)
        try fm.createDirectory(at: root, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        do {
            var p = Profile(
                id: id, name: name, browser: browser, color: color, badge: badge, path: root.path,
                identity: try root.identity(), primary: false)
            try p.user.makeDirectory()
            if !isEmpty {
                guard let source, source.primary, source.browser == browser else {
                    throw Problem(L("error.primary", browser.primarySuggestedName))
                }
                try source.checkDirectory()
                for filename in ["Bookmarks", "Preferences"] {
                    let marks = filename == "Bookmarks"
                    guard marks ? bookmarks : preferences else { continue }
                    let file = source.user.appendingPathComponent(filename)
                    guard file.canonical.path == file.path else { throw Problem(L("error.source")) }
                    let data = try Data(contentsOf: file)
                    let clean = try marks ? Self.cleanBookmarks(data) : Self.cleanPreferences(data)
                    try clean.write(to: p.user.appendingPathComponent(filename), options: .withoutOverwriting)
                    p.inherited.append(marks ? "inherit.bookmarks" : "inherit.preferences")
                }
                p.queueExtensions(addons)
            }
            try save(p)
        } catch {
            // Never remove a directory that Chrome might have started using.
            if !root.appendingPathComponent("Local State").exists,
                (try? fm.destinationOfSymbolicLink(atPath: root.appendingPathComponent("SingletonLock").path)) == nil
            {
                try? fm.removeItem(at: root)
            }
            throw error
        }
    }

    // Disk entries are estimates, not proof of an active installation.
    static func inspectExtensions(_ p: Profile) -> (list: [Addon], icons: [String: NSImage], blocked: Bool) {
        guard (try? p.checkDirectory()) != nil else { return ([], [:], true) }
        var icons = [String: NSImage]()
        let base = p.user.appendingPathComponent("Extensions")
        guard base.canonical.path == base.path else { return ([], [:], true) }
        let dirs: [URL]
        do {
            dirs = try fm.contentsOfDirectory(at: base, includingPropertiesForKeys: nil)
        } catch {
            return ([], [:], (error as NSError).code != NSFileReadNoSuchFileError)
        }
        let list = dirs.compactMap { dir -> Addon? in
            let id = dir.lastPathComponent
            // Exclude the legacy My Profiles helper and Chrome Web Store Payments.
            guard id.validExtensionID, id != "eaingjoplmkkdkfcejpohklgpkmdghei", id != "nmmhkkegccagdldgiimedpiccmgmieda",
                let versions = try? fm.contentsOfDirectory(
                    at: dir, includingPropertiesForKeys: nil, options: .skipsHiddenFiles),
                let latest = versions.max(by: {
                    $0.lastPathComponent.compare($1.lastPathComponent, options: .numeric) == .orderedAscending
                })
            else { return nil }
            let folder = base.appendingPathComponent(id).appendingPathComponent(latest.lastPathComponent)
            guard folder.canonical.path == folder.path else { return nil }
            func json(_ name: String) -> [String: Any]? {
                let file = folder.appendingPathComponent(name)
                guard file.path == file.canonical.path, let data = try? Data(contentsOf: file) else { return nil }
                return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
            }
            guard let manifest = json("manifest.json"), var name = manifest["name"] as? String else { return nil }
            var localizedNames = [AppLanguage: String]()
            if name.hasPrefix("__MSG_"), name.hasSuffix("__") {
                let key = String(name.dropFirst(6).dropLast(2))
                func translation(_ locale: String) -> String? {
                    guard !locale.contains("/"), locale != "..",
                        let item = json("_locales/\(locale)/messages.json")?.first(where: {
                            $0.key.caseInsensitiveCompare(key) == .orderedSame
                        }), let text = (item.value as? [String: Any])?["message"] as? String, !text.isEmpty
                    else { return nil }
                    return text
                }
                localizedNames[.english] = translation("en") ?? translation("en_US") ?? translation("en_GB")
                localizedNames[.chinese] = translation("zh_CN") ?? translation("zh")
                let fallback = (manifest["default_locale"] as? String).flatMap(translation)
                name = fallback ?? localizedNames[.english] ?? localizedNames[.chinese] ?? name
            }
            if let variants = manifest["icons"] as? [String: String] {
                for size in ["48", "64", "32", "128", "24", "16"] {
                    guard let relative = variants[size], !relative.contains(".."), !relative.hasPrefix("/") else {
                        continue
                    }
                    let file = folder.appendingPathComponent(relative)
                    guard file.canonical.path == file.path, file.pathExtension.lowercased() == "png",
                        let bytes = try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize, bytes < 1_048_576,
                        let icon = NSImage(contentsOf: file)
                    else { continue }
                    icons[id] = icon
                    break
                }
            }
            let updateURL = (manifest["update_url"] as? String ?? "").lowercased()
            let store = updateURL.contains("edge.microsoft.com") ? "edge" : nil
            return Addon(id: id, name: name, localizedNames: localizedNames, status: .found, store: store)
        }.sorted { $0.displayName.localizedStandardCompare($1.displayName) == .orderedAscending }
        return (list, icons, false)
    }
}
