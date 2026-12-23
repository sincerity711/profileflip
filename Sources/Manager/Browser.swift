import AppKit

enum BrowserState {
    case stopped
    case running(NSRunningApplication)
    case blocked(String)
    var running: Bool {
        if case .running = self { return true }
        return false
    }
    var message: String? {
        if case .blocked(let reason) = self { return reason }
        return nil
    }
}

struct ActivationDeferred: LocalizedError {
    var errorDescription: String? {
        if NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "com.apple.UserNotificationCenter" {
            return L("error.prompt")
        }
        return L("error.front")
    }
}
struct Browser {
    let layout: Layout
    // KERN_PROCARGS2 separates arguments with NULs, including paths containing spaces.
    static func arguments(_ pid: pid_t) -> [String]? {
        var mib: [Int32] = [CTL_KERN, KERN_PROCARGS2, pid]
        var length = Int(sysconf(_SC_ARG_MAX))
        guard length > 0 else { return nil }
        var buffer = [UInt8](repeating: 0, count: length)
        guard sysctl(&mib, 3, &buffer, &length, nil, 0) == 0, length > 4 else { return nil }
        let count = Int(buffer.withUnsafeBytes { $0.loadUnaligned(as: Int32.self) })
        guard count > 0, let end = buffer[4..<length].firstIndex(of: 0) else { return nil }
        var cursor = end
        while cursor < length && buffer[cursor] == 0 { cursor += 1 }
        var args = [String]()
        while cursor < length && args.count < count {
            guard let next = buffer[cursor..<length].firstIndex(of: 0) else { return nil }
            args.append(String(decoding: buffer[cursor..<next], as: UTF8.self))
            cursor = next + 1
        }
        return args.count == count ? args : nil
    }
    static func executable(_ bundle: URL, kind: BrowserKind = .chrome) -> URL {
        bundle.appendingPathComponent("Contents/MacOS/" + kind.executableName)
    }
    private func matchesProcess(_ app: NSRunningApplication, for p: Profile) -> Bool {
        let kind = p.browser
        guard !app.isTerminated, app.bundleIdentifier == kind.bundleIdentifier,
            let executable = app.executableURL?.canonical,
            let args = Self.arguments(app.processIdentifier)
        else { return false }
        let official = layout.app(for: kind).map { Self.executable($0, kind: kind).canonical.path == executable.path } ?? false
        let owned = Self.executable(layout.clone(p), kind: kind).canonical.path == executable.path && ownsClone(p)
        let values = args.filter { $0.hasPrefix("--user-data-dir=") }
        let implicit =
            p.primary && p.path == layout.primary(for: kind).path && official && values.isEmpty
            && !args.contains("--user-data-dir")
        return (official || owned)
            && (values == ["--user-data-dir=" + p.path] || implicit)
            && !args.contains("--profile-directory")
            && args.filter({ $0.hasPrefix("--profile-directory=") }).allSatisfy({ $0 == "--profile-directory=Default" })
    }
    private func matchingRunningApps(for p: Profile) -> [NSRunningApplication] {
        NSRunningApplication.runningApplications(withBundleIdentifier: p.browser.bundleIdentifier)
            .filter { matchesProcess($0, for: p) }
    }
    func state(_ p: Profile) -> BrowserState {
        do { try p.checkDirectory() } catch { return .blocked(error.localizedDescription) }
        let kind = p.browser
        let lock = p.root.appendingPathComponent("SingletonLock")
        var info = stat()
        guard lstat(lock.path, &info) == 0 else {
            if errno == ENOENT { return .stopped }
            if errno == EPERM || errno == EACCES {
                let matches = matchingRunningApps(for: p)
                if matches.isEmpty { return .stopped }
                if matches.count == 1 { return .running(matches[0]) }
                return .blocked(L("error.processes", kind.shortName))
            }
            return .blocked(L("error.lock"))
        }
        let link: String
        do {
            link = try fm.destinationOfSymbolicLink(atPath: lock.path)
        } catch where isPermissionDenied(error) {
            let matches = matchingRunningApps(for: p)
            if matches.count == 1 { return .running(matches[0]) }
            return .blocked(L("error.lockProcess", kind.shortName))
        } catch {
            return .blocked(L("error.lockMismatch", kind.shortName, kind.shortName))
        }
        guard let suffix = link.split(separator: "-").last, let pid = Int32(suffix), pid > 1,
            let app = NSRunningApplication(processIdentifier: pid), !app.isTerminated,
            app.bundleIdentifier == kind.bundleIdentifier
        else {
            return .blocked(L("error.lockMismatch", kind.shortName, kind.shortName))
        }
        guard matchesProcess(app, for: p) else {
            return .blocked(L("error.mismatch"))
        }
        return .running(app)
    }
    func quit(_ p: Profile) throws {
        guard case .running(let app) = state(p), app.terminate() else {
            throw Problem(L("error.quit", p.browser.shortName))
        }
    }
    static func windows(_ pid: pid_t) -> Bool {
        let windows =
            CGWindowListCopyWindowInfo([.optionAll, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]
            ?? []
        return windows.contains {
            $0[kCGWindowOwnerPID as String] as? Int32 == pid && $0[kCGWindowLayer as String] as? Int == 0
        }
    }
    func version(_ app: URL, kind: BrowserKind = .chrome) throws -> String {
        guard let plist = NSDictionary(contentsOf: app.appendingPathComponent("Contents/Info.plist")),
            plist["CFBundleIdentifier"] as? String == kind.bundleIdentifier,
            let version = plist["CFBundleShortVersionString"] as? String,
            !version.isEmpty, fm.isExecutableFile(atPath: Self.executable(app, kind: kind).path)
        else {
            throw Problem(L("error.executable", kind.displayName))
        }
        return version
    }
    func verify(_ app: URL, kind: BrowserKind = .chrome) throws {
        try command(
            "/usr/bin/codesign",
            [
                "--verify",
                "-R=identifier \"\(kind.bundleIdentifier)\" and anchor apple generic and certificate leaf[subject.OU] = \(kind.teamID)",
                app.path,
            ], L("error.signature", kind.shortName, kind.signerName))
    }
    func ownsClone(_ p: Profile) -> Bool {
        let root = layout.cloneRoot(p)
        return root.canonical.path == root.path
            && (try? String(contentsOf: root.appendingPathComponent("owner"), encoding: .utf8)) == p.id
    }
    func prepare(_ p: Profile, custom: Bool) throws -> URL {
        try p.checkDirectory()
        let kind = p.browser
        guard let source = layout.app(for: kind) else { throw Problem(L("error.install", kind.displayName)) }
        let latest = try version(source, kind: kind)
        let last = p.root.appendingPathComponent("Last Version")
        if last.exists {
            do {
                let previous = try String(contentsOf: last, encoding: .utf8).trimmed
                guard !previous.isEmpty, previous.compare(latest, options: .numeric) != .orderedDescending else {
                    throw Problem(L("error.downgrade", kind.shortName, kind.shortName))
                }
            } catch let problem as Problem {
                throw problem
            } catch where isPermissionDenied(error) {
                // macOS AppProtection may block reading Last Version inside the browser's primary data container.
            }
        }
        try verify(source, kind: kind)
        guard custom else { return source }
        let root = layout.cloneRoot(p)
        let target = layout.clone(p)
        if !root.exists {
            try root.makeDirectory()
            try Data(p.id.utf8).write(to: root.appendingPathComponent("owner"), options: .withoutOverwriting)
        }
        guard ownsClone(p), target.canonical.path == target.path else { throw Problem(L("error.cloneOwner")) }
        let stamp = root.appendingPathComponent("appearance")
        if (try? version(target, kind: kind)) == latest, (try? String(contentsOf: stamp, encoding: .utf8)) == p.appearance,
            target.appendingPathComponent("Icon\r").exists, (try? verify(target, kind: kind)) != nil
        {
            return target
        }
        let stage = root.appendingPathComponent(".staging-\(UUID().uuidString).app")
        guard clonefile(source.path, stage.path, 0) == 0 else { throw Problem(L("error.clone")) }
        defer { try? fm.removeItem(at: stage) }
        try verify(stage, kind: kind)
        guard NSWorkspace.shared.setIcon(Artwork.image(p.color, p.badge, kind: kind), forFile: stage.path, options: []),
            try version(stage, kind: kind) == latest, try version(source, kind: kind) == latest
        else { throw Problem(L("error.iconUpdate", kind.shortName)) }
        try verify(stage, kind: kind)
        try command("/usr/sbin/spctl", ["--assess", "--type", "execute", stage.path], L("error.assessment"))
        guard case .stopped = state(p), !cloneInUse(p) else { throw Problem(L("error.cloneRunning", kind.shortName)) }
        try exchange(stage, target)
        try Data(p.appearance.utf8).write(to: stamp, options: .atomic)
        return target
    }
    func cloneInUse(_ p: Profile) -> Bool {
        NSRunningApplication.runningApplications(withBundleIdentifier: p.browser.bundleIdentifier).contains {
            $0.bundleURL?.canonical.path == layout.clone(p).canonical.path
        }
    }
    @MainActor func activate(_ app: NSRunningApplication, _ p: Profile) async throws {
        if NSWorkspace.shared.frontmostApplication?.processIdentifier == app.processIdentifier { return }
        // loginwindow owns the foreground during a locked session. Never try to displace it.
        if NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "com.apple.loginwindow" {
            #if CHECKS
                print("SKIP foreground check: locked session")
            #endif
            return
        }
        for attempt in 0..<3 {
            guard case .running(let current) = state(p), current.processIdentifier == app.processIdentifier else {
                break
            }
            if attempt == 1 && NSApp.isActive {
                NSApp.yieldActivation(to: current)
                current.activate(from: .current, options: [.activateAllWindows])
            } else {
                current.activate(options: [.activateAllWindows])
            }
            for _ in 0..<8 {
                try await Task.sleep(nanoseconds: 75_000_000)
                if NSWorkspace.shared.frontmostApplication?.processIdentifier == app.processIdentifier { return }
            }
        }
        throw ActivationDeferred()
    }
    @MainActor func open(_ p: Profile, sites: [URL] = [], custom: Bool) async throws {
        let kind = p.browser
        let initial = state(p)
        if let reason = initial.message { throw Problem(reason) }
        var expected: pid_t?
        var bundle: URL
        if case .running(let app) = initial, let current = app.bundleURL {
            if sites.isEmpty && Self.windows(app.processIdentifier) {
                app.unhide()
                try await activate(app, p)
                return
            }
            bundle = current
            expected = app.processIdentifier
            try await Task.detached { try verify(current, kind: kind) }.value
        } else {
            bundle = try await Task.detached { try prepare(p, custom: custom) }.value
        }
        let final = state(p)
        if let expected {
            guard case .running(let app) = final, app.processIdentifier == expected else {
                throw Problem(L("error.processChanged"))
            }
        } else if case .stopped = final {
            guard let source = layout.app(for: kind), try version(source, kind: kind) == version(bundle, kind: kind) else {
                throw Problem(L("error.versionChanged", kind.shortName))
            }
        } else {
            throw Problem(L("error.folderBusy"))
        }
        var args = [
            "--user-data-dir=" + p.path, "--profile-directory=Default", "--no-first-run",
            "--no-default-browser-check",
        ]
        #if CHECKS
            args += ["--use-mock-keychain", "--disable-background-networking"]
        #endif
        for site in sites {
            guard ["https", "http"].contains(site.scheme?.lowercased()), site.host != nil, site.user == nil,
                site.password == nil
            else { throw Problem(L("error.url")) }
            args.append(site.absoluteString)
        }
        if sites.isEmpty && expected != nil {
            args += ["--new-window", "about:blank"]
        }
        let config = NSWorkspace.OpenConfiguration()
        config.arguments = args
        config.createsNewApplicationInstance = true
        config.activates = true
        let launched: NSRunningApplication?
        do {
            launched = try await NSWorkspace.shared.openApplication(at: bundle, configuration: config)
        } catch {
            // When forwarding URLs to an already-running instance, the helper process may exit before LaunchServices returns.
            guard expected != nil else { throw error }
            launched = nil
        }
        let target = expected ?? launched?.processIdentifier ?? 0
        guard target > 0 else { throw Problem(L("error.launch", p.name)) }
        for _ in 0..<240 {
            try await Task.sleep(nanoseconds: 125_000_000)
            if case .running(let app) = state(p), app.processIdentifier == target, Self.windows(target),
                expected == nil || (launched?.isTerminated ?? true)
            {
                try await activate(app, p)
                return
            }
            if expected == nil, let launched, launched.isTerminated {
                break
            }
        }
        throw Problem(L("error.window", p.name, kind.shortName))
    }
}
