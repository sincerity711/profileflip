import SwiftUI
import Combine

extension Notification.Name { static let focusSearch = Notification.Name("MyProfiles.focusSearch") }

@main @MainActor
final class App: NSObject, NSApplicationDelegate, NSWindowDelegate {
    var window: NSWindow!
    var manager: Manager!
    private(set) var status: NSStatusItem!
    private var timer: Timer?
    private var requests = [URL]()
    let quickPanel = NSPopover()
    private var subscriptions = Set<AnyCancellable>()
    static func main() {
        let application = NSApplication.shared
        if CommandLine.arguments.count == 2 && CommandLine.arguments[1] == "--build-icon" {
            do {
                try Artwork.write(
                    Artwork.brand,
                    to: URL(fileURLWithPath: fm.currentDirectoryPath).appendingPathComponent(".build/App.icns"))
            } catch {
                print(error.localizedDescription)
                exit(1)
            }
            return
        }
        let delegate = App()
        application.delegate = delegate
        withExtendedLifetime(delegate) { application.run() }
    }
    func applicationDidFinishLaunching(_ notification: Notification) {
        #if FIXTURE
            manager = Manager(
                layout: Layout(
                    home: Bundle.main.bundleURL.deletingLastPathComponent().appendingPathComponent("sandbox"),
                    manager: Bundle.main.bundleURL, readme: nil))
        #else
            manager = Manager()
        #endif
        let root = Home().environmentObject(manager)
        let controller = NSHostingController(rootView: root)
        window = NSWindow(contentViewController: controller)
        window.styleMask = [.titled, .closable, .resizable, .miniaturizable, .fullSizeContentView]
        window.title = "My Profiles"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.setContentSize(NSSize(width: 1020, height: 690))
        window.minSize = NSSize(width: 900, height: 615)
        window.center()
        window.setFrameAutosaveName("MyProfiles.Main")
        makeMenus()
        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.manager.poll() }
        }
        manager.$error.compactMap { $0 }.sink { [weak self] _ in
            self?.show()
        }.store(in: &subscriptions)
        manager.$running.map(\.count).removeDuplicates().sink { [weak self] count in
            self?.updateStatus(count)
        }.store(in: &subscriptions)
        // A shortcut launch stays in menu bar mode until the user asks for the window.
        if requests.isEmpty && manager.error == nil { show() }
        for url in requests { manager.route(url) }
        requests.removeAll()
        #if FIXTURE
            fixture()
        #endif
    }
    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls {
            if manager == nil { requests.append(url) } else { manager.route(url) }
        }
    }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        show()
        return true
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        tuckAway()
        return false
    }

    @objc func tuckAway() {
        quickPanel.performClose(nil)
        window.orderOut(nil)
        NSApp.setActivationPolicy(.accessory)
    }

    @objc func show() {
        quickPanel.performClose(nil)
        if NSApp.activationPolicy() != .regular { NSApp.setActivationPolicy(.regular) }
        if window.isMiniaturized { window.deminiaturize(nil) }
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc func quitManager() {
        NSApp.terminate(nil)
    }
    func makeMenus() {
        let bar = NSMenu()
        func submenu(_ name: String) -> NSMenu {
            let item = bar.addItem(withTitle: name, action: nil, keyEquivalent: "")
            let menu = NSMenu(title: name)
            item.submenu = menu
            return menu
        }
        let app = submenu("My Profiles")
        app.addItem(withTitle: "启动设置…", action: #selector(settings), keyEquivalent: ",").target = self
        app.addItem(withTitle: "隐藏 My Profiles", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        app.addItem(.separator())
        app.addItem(withTitle: "收起到菜单栏", action: #selector(tuckAway), keyEquivalent: "q").target = self
        let quit = app.addItem(withTitle: "彻底退出 My Profiles", action: #selector(quitManager), keyEquivalent: "q")
        quit.keyEquivalentModifierMask = [.command, .option]
        quit.target = self
        let file = submenu("文件")
        file.addItem(withTitle: "新建浏览器", action: #selector(create), keyEquivalent: "n").target = self
        file.addItem(withTitle: "关闭窗口", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        let edit = submenu("编辑")
        for (title, key, action) in [
            ("撤销", "z", "undo:"), ("重做", "Z", "redo:"), ("剪切", "x", "cut:"), ("复制", "c", "copy:"),
            ("粘贴", "v", "paste:"), ("全选", "a", "selectAll:"),
        ] {
            edit.addItem(withTitle: title, action: Selector(action), keyEquivalent: key)
        }
        edit.addItem(withTitle: "搜索", action: #selector(search), keyEquivalent: "k").target = self
        let win = submenu("窗口")
        win.addItem(withTitle: "显示管理器", action: #selector(show), keyEquivalent: "0").target = self
        win.addItem(withTitle: "最小化", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        NSApp.mainMenu = bar
        status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = status.button {
            button.image = NSImage(systemSymbolName: "person.crop.rectangle.stack", accessibilityDescription: "My Profiles")
            button.imagePosition = .imageLeading
            button.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
            button.target = self
            button.action = #selector(togglePanel)
        }
        quickPanel.behavior = .transient
        quickPanel.animates = false
        let view = QuickPanel(
            show: { [weak self] in self?.show() },
            create: { [weak self] in self?.create() },
            settings: { [weak self] in self?.settings() },
            quit: { [weak self] in self?.quitManager() },
            choose: { [weak self] in self?.choose($0) }
        ).environmentObject(manager)
        quickPanel.contentViewController = NSHostingController(rootView: view)
    }

    private func updateStatus(_ count: Int) {
        status.button?.title = count == 0 ? "" : " " + String(count)
        let label = "My Profiles · \(count) 个浏览器运行中"
        status.button?.toolTip = label
        status.button?.setAccessibilityLabel(label)
    }

    @objc func togglePanel() {
        guard let button = status.button else { return }
        if quickPanel.isShown {
            quickPanel.performClose(nil)
            return
        }
        manager.poll()
        quickPanel.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        quickPanel.contentViewController?.view.window?.makeKey()
    }

    func choose(_ p: Profile) {
        quickPanel.performClose(nil)
        if manager.issues[p.id] != nil {
            manager.go(p.id)
            show()
        } else {
            manager.open(p)
        }
    }

    @objc func search() {
        show()
        NotificationCenter.default.post(name: .focusSearch, object: nil)
    }
    @objc func create() {
        show()
        if manager.panel == nil { manager.panel = .editor(nil) }
    }
    @objc func settings() {
        show()
        if manager.panel == nil { manager.panel = .settings }
    }
}
