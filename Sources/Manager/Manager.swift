import SwiftUI

enum Panel: Identifiable {
    case editor(Profile?)
    case history(String)
    case importing
    case extensions(Profile)
    case douyinLabel(Profile, Account)
    case remove(Profile)
    case settings
    var id: String {
        switch self {
        case .editor: return "editor"
        case .extensions: return "extensions"
        case .douyinLabel(_, let a): return "douyin-" + a.id
        case .history(let id): return "history-" + id
        case .importing: return "import"
        case .remove: return "remove"
        case .settings: return "settings"
        }
    }
}

@MainActor
final class Manager: ObservableObject {
    let layout: Layout
    let browser: Browser
    let shortcuts: Shortcuts
    private var database: Database?
    @Published var profiles = [Profile]()
    @Published var discovered = [Profile]()
    @Published var selected = "home"
    @Published var query = ""
    @Published var panel: Panel?
    @Published var error: String?
    @Published var notice: String?
    @Published var busy = Set<String>()
    private var accountRefreshInProgress = false
    private var lastAccountRefresh = [String: Date]()
    @Published var running = Set<String>()
    @Published var issues = [String: String]()
    @Published var disk = [String: [Addon]]()
    @Published var addonIcons = [String: [String: NSImage]]()
    @Published var inaccessible = Set<String>()
    func inventoryUnavailable(_ p: Profile) -> Bool { p.inventory == nil && inaccessible.contains(p.id) }
    @Published var custom = UserDefaults.standard.bool(forKey: "custom") {
        didSet {
            #if !FIXTURE
                UserDefaults.standard.set(custom, forKey: "custom")
            #endif
        }
    }
    init(layout: Layout = .current) {
        self.layout = layout
        browser = Browser(layout: layout)
        shortcuts = Shortcuts(layout: layout)
        do {
            database = try Database(layout)
            try reload()
            if profiles.isEmpty { scan() }
        } catch { self.error = error.localizedDescription }
    }
    func primary(for kind: BrowserKind) -> Profile? { profiles.first { $0.primary && $0.browser == kind } }
    var primary: Profile? { primary(for: .chrome) ?? profiles.first(where: \.primary) }
    var counts: Int { profiles.reduce(0) { $0 + $1.accounts.count } }
    func profile(_ id: String) -> Profile? { profiles.first { $0.id == id } }
    func inventory(_ p: Profile) -> [Addon] {
        if !inaccessible.contains(p.id), let current = disk[p.id] { return current }
        return p.inventory ?? []
    }
    func refreshExtensions(_ p: Profile) async {
        let result = await Task.detached { Inheritance.inspectExtensions(p) }.value
        guard profile(p.id)?.identity == p.identity else { return }
        disk[p.id] = result.list
        addonIcons[p.id] = result.icons
        if result.blocked { inaccessible.insert(p.id) } else { inaccessible.remove(p.id) }
    }
    // One worker at a time. The next poll picks up profiles added while the worker was busy.
    private func refreshAccounts() {
        guard !accountRefreshInProgress, let database else { return }
        let now = Date()
        let targets = profiles.filter { p in
            guard let last = lastAccountRefresh[p.id] else { return true }
            return running.contains(p.id) && now.timeIntervalSince(last) >= 120
        }
        guard !targets.isEmpty else { return }
        accountRefreshInProgress = true
        for p in targets { lastAccountRefresh[p.id] = now }
        Task {
            defer { accountRefreshInProgress = false }
            for target in targets {
                guard profile(target.id)?.identity == target.identity else { continue }
                let snapshot = await Task.detached(priority: .utility) {
                    autoreleasepool { WebsiteAccounts.read(target) }
                }.value
                guard let snapshot, var current = profile(target.id), current.identity == target.identity,
                    (try? current.checkDirectory()) != nil else { continue }
                snapshot.apply(to: &current)
                guard current != profile(target.id) else { continue }
                do {
                    try database.save(current)
                    if let index = profiles.firstIndex(where: { $0.id == target.id }) { profiles[index] = current }
                } catch {
                    self.error = error.localizedDescription
                }
            }
        }
    }
    func deleteHistory(_ account: Account, from target: Profile) {
        perform {
            guard let database, let index = profiles.firstIndex(where: { $0.id == target.id }),
                profiles[index].identity == target.identity, account.isHistory,
                let row = profiles[index].accounts.firstIndex(where: {
                    $0.id == account.id && $0.isHistory && $0.user == account.user && $0.service == account.service
                })
            else { throw Problem("账户记录已变化，请重新查看。") }
            var updated = profiles[index]
            updated.accounts.remove(at: row)
            try database.save(updated)
            profiles[index] = updated
            if case .history(let id) = panel, id == updated.id {
                if !updated.history.isEmpty { return }
                panel = nil
            }
            message("已删除本机历史记录")
        }
    }

    func labelDouyin(profile target: Profile, account: Account, nickname: String, handle: String) {
        perform {
            guard let database, var p = profile(target.id), p.identity == target.identity,
                let idx = p.accounts.firstIndex(where: { $0.id == account.id })
            else { throw Problem("找不到此账户记录。") }
            let cleanNick = nickname.trimmed
            let cleanHandle = handle.trimmed
            guard !cleanNick.isEmpty || !cleanHandle.isEmpty else {
                throw Problem("请至少填写抖音昵称或抖音号。")
            }
            if !cleanNick.isEmpty && !cleanHandle.isEmpty
                && cleanNick.caseInsensitiveCompare(cleanHandle) != .orderedSame
            {
                p.accounts[idx].user = "\(cleanNick)（抖音号：\(cleanHandle)）"
            } else if !cleanNick.isEmpty {
                p.accounts[idx].user = cleanNick
            } else {
                p.accounts[idx].user = "抖音号：\(cleanHandle)"
            }
            p.accounts[idx].douyinHandle = cleanHandle.isEmpty ? p.accounts[idx].douyinHandle : cleanHandle
            p.accounts[idx].confirmed = Date()
            if p.accounts[idx].douyinState == .loggedInUnknown {
                p.accounts[idx].douyinState = .active
            }
            if p.accounts[idx].source.hasPrefix("抖音本机检测") {
                p.accounts[idx].source = "抖音本机检测 · 手动标注"
            }
            try database.save(p)
            try reload()
            panel = nil
            message("已更新「\(p.name)」的抖音账户标注。")
        }
    }
    func importExtensions(into target: Profile, selected: Set<String>) {
        perform {
            guard let database, let source = primary(for: target.browser), var p = profile(target.id),
                !p.primary, p.identity == target.identity, !busy.contains(p.id)
            else { throw Problem("无法确认目标浏览器，请稍后重试。") }
            try source.checkDirectory()
            try p.checkDirectory()
            let choices = Addon.available(from: inventory(source), excluding: inventory(p))
                .filter { selected.contains($0.id) }
            guard !choices.isEmpty else { throw Problem("没有需要安装的扩展。") }
            p.queueExtensions(choices)
            try database.save(p)
            try reload()
            panel = nil
            go(p.id)
            launch(p, sites: choices.compactMap(\.storeURL))
        }
    }
    func status(_ p: Profile) -> String {
        if busy.contains(p.id) { return "正在处理…" }
        if issues[p.id] != nil { return "需要检查" }
        return running.contains(p.id) ? "运行中" : "已关闭"
    }
    func go(_ id: String) {
        query = ""
        selected = id
        notice = nil
    }
    func message(_ text: String) {
        notice = text
        Task {
            try? await Task.sleep(nanoseconds: 5_000_000_000)
            if notice == text { notice = nil }
        }
    }
    func poll() {
        var live = Set<String>()
        var blocked = [String: String]()
        for p in profiles {
            let state = browser.state(p)
            if state.running { live.insert(p.id) }
            if let reason = state.message { blocked[p.id] = reason }
        }
        for id in running.symmetricDifference(live) { lastAccountRefresh[id] = nil }
        if running != live { running = live }
        refreshAccounts()
        if issues != blocked { issues = blocked }
    }
    func scan() { discovered = Discovery(layout: layout).scan(excluding: profiles) }
    func reload() throws {
        guard let database else { throw Problem("本机数据库不可用。") }
        profiles = try database.all()
        poll()
        for p in profiles where disk[p.id] == nil {
            Task { await refreshExtensions(p) }
        }
    }
    func perform(_ work: () throws -> Void) {
        do { try work() } catch { self.error = error.localizedDescription }
    }
    func install(_ p: Profile, old: Profile? = nil) throws {
        guard !busy.contains(p.id), let database else { throw Problem("请等待当前操作完成。") }
        try shortcuts.install(p, replacing: old) { try database.save(p) }
    }
    func adopt(_ selected: Set<String>) {
        perform {
            defer {
                try? reload()
                scan()
            }
            for p in discovered where selected.contains(p.id) { try install(p) }
            panel = nil
            go("home")
            message("已原地接管 \(selected.count) 个浏览器，旧入口已保留。")
        }
    }
    func edit(
        _ original: Profile?, name: String, browser: BrowserKind = .chrome, color: Int, badge: String,
        plan: Inheritance
    ) {
        perform {
            let name = name.trimmed
            guard
                !profiles.contains(where: {
                    $0.id != original?.id && $0.name.localizedCaseInsensitiveCompare(name) == .orderedSame
                })
            else { throw Problem("已有同名浏览器，请换个名称。") }
            var target = ""
            if let original, var p = profile(original.id) {
                p.name = name
                p.badge = badge.trimmed
                p.color = color
                try install(p, old: original)
                target = p.id
            } else if original == nil {
                try plan.create(
                    layout: layout, name: name, browser: browser, color: color, badge: badge.trimmed,
                    source: primary(for: browser)
                ) { p in
                    try install(p)
                    target = p.id
                }
            } else {
                throw Problem("找不到此 Profile。")
            }
            try reload()
            panel = nil
            go(target)
            message("快捷方式已更新。运行中的图标会在下次启动时更新。")
        }
    }
    func open(_ p: Profile, site: URL? = nil, original: Bool = false) {
        launch(p, sites: site.map { [$0] } ?? [], original: original)
    }
    private func launch(_ p: Profile, sites: [URL], original: Bool = false) {
        guard busy.insert(p.id).inserted else { return }
        let useClone = custom && !original
        Task {
            defer {
                busy.remove(p.id)
                poll()
            }
            do { try await browser.open(p, sites: sites, custom: useClone) } catch let pending as ActivationDeferred {
                message(pending.localizedDescription)
            } catch {
                self.error =
                    error.localizedDescription
                    + (useClone ? "\n可从更多菜单选择「用原版 \(p.browser.shortName) 打开」，运行图标可能相同。" : "")
                NSApp.activate(ignoringOtherApps: true)
            }
        }
    }
    func route(_ request: URL) {
        guard request.isFileURL,
            let p = profiles.first(where: {
                layout.shortcut($0).appendingPathComponent("Contents/Resources/Open.myprofile").path == request.path
            }),
            shortcuts.owns(layout.shortcut(p), p), (try? String(contentsOf: request, encoding: .utf8)) == p.id
        else {
            error = "无法验证快捷方式。请在对应浏览器的更多菜单中选择「更名或换图标」，点击「保存」更新快捷方式。"
            return
        }
        open(p)
    }
    func quit(_ p: Profile) {
        perform {
            try browser.quit(p)
            message("已请求「\(p.name)」正常退出。")
        }
    }
    func remove(_ p: Profile) {
        perform {
            guard !p.primary, !busy.contains(p.id), case .stopped = browser.state(p), !browser.cloneInUse(p),
                let database
            else {
                throw Problem("请先正常退出目标浏览器并检查目录。")
            }
            let url = layout.shortcut(p)
            if shortcuts.owns(url, p) { try fm.trashItem(at: url, resultingItemURL: nil) }
            if browser.ownsClone(p) { try fm.trashItem(at: layout.cloneRoot(p), resultingItemURL: nil) }
            try database.remove(p)
            try reload()
            panel = nil
            go("home")
            message("已移除管理记录，浏览器数据仍保留在原目录。")
        }
    }
}
