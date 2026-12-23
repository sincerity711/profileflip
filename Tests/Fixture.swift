import SwiftUI

extension App {
    func fixture() {
        let layout = manager.layout
        let output = layout.home.deletingLastPathComponent()
        func write(_ s: String) {
            try? Data(s.utf8).write(to: output.appendingPathComponent("result.txt"), options: .atomic)
        }
        func capture(_ file: String, view source: NSView? = nil) {
            guard let view = source ?? (window.attachedSheet ?? window).contentView,
                let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)
            else { return }
            view.cacheDisplay(in: view.bounds, to: rep)
            try? rep.representation(using: .png, properties: [:])?.write(
                to: output.appendingPathComponent(file + ".png"))
        }
        Task {
            do {
                write("starting")
                if output.appendingPathComponent("cold").exists {
                    guard let target = manager.profiles.first(where: { $0.name == "Sandbox" }) else { throw Problem("no cold target") }
                    for _ in 0..<200 {
                        try await Task.sleep(nanoseconds: 150_000_000)
                        if let error = manager.error { throw Problem(error) }
                        if manager.browser.state(target).running && !manager.busy.contains(target.id) { break }
                    }
                    guard manager.browser.state(target).running else { throw Problem("cold start failed") }
                    try await Task.sleep(nanoseconds: 1_500_000_000)
                    try manager.browser.quit(target)
                    guard !window.isVisible, NSApp.activationPolicy() == .accessory else { throw Problem("cold shortcut showed manager") }
                    write("PASS")
                    quitManager()
                    return
                }
                let db = try Database(layout)
                if manager.primary == nil {
                    try layout.primary.appendingPathComponent("Default").makeDirectory()
                    let source = Profile(name: "Default", color: 0, badge: "D", path: layout.primary.path,
                        identity: try layout.primary.identity(), primary: true)
                    try db.save(source)
                    try manager.reload()
                }
                guard let source = manager.primary else { throw Problem("no Default") }
                for (id, name) in [("a", "Example Notes"), ("b", "Example Reader"), ("c", "Example Calendar")] {
                    let dir = source.user.appendingPathComponent("Extensions/" + String(repeating: id, count: 32) + "/1.0")
                    try dir.makeDirectory()
                    try JSONSerialization.data(withJSONObject: ["name": name]).write(to: dir.appendingPathComponent("manifest.json"))
                }
                if !manager.profiles.contains(where: { $0.name == "Sandbox" }) {
                    for (n, name) in ["Default", "Work", "Research", "Sandbox"].enumerated() {
                        if n > 0 {
                            let kind: BrowserKind = name == "Research" ? .edge : .chrome
                            manager.edit(nil, name: name, browser: kind, color: n, badge: String(n), plan: Inheritance())
                        }
                        guard var p = manager.profiles.first(where: { $0.name == name }) else {
                            throw Problem(manager.error ?? "create failed")
                        }
                        if n < 3 {
                            p.accounts = [
                                Account(service: "Google", user: "person\(n)@example.com", chromePrimary: true, googleState: .active),
                                Account(service: "ChatGPT", user: "team\(n)@example.com"),
                            ]
                            if n == 0 {
                                p.accounts.append(Account(service: "Claude", user: "ai@example.com"))
                                p.accounts.append(Account(service: "Google", user: "secondary@example.com", googleState: .active))
                            }
                            if name == "Research" {
                                p.accounts.append(
                                    Account(
                                        service: "抖音", user: "示例创作者（抖音号：demo_dy）",
                                        address: "https://www.douyin.com/", source: "抖音本机检测 · Cookie + Local Storage",
                                        douyinState: .active, douyinChecked: Date(), douyinHandle: "demo_dy"))
                            }
                            try db.save(p)
                        }
                    }
                    try manager.reload()
                }
                guard var preview = manager.primary else { throw Problem("missing fixture") }
                preview.accounts.removeAll { $0.service == "Claude" || $0.isHistory }
                preview.accounts.append(Account(service: "Claude", user: "archive@example.org", observation: .loginPage))
                preview.accounts.append(Account(service: "ChatGPT", user: "past@example.com", observation: .previous))
                try db.save(preview)
                if var work = manager.profiles.first(where: { $0.name == "Work" }) {
                    work.accounts = [
                        Account(service: "Google", user: "design.studio@example.com", googleState: .active),
                        Account(service: "Notion", user: "studio@example.org", observation: .matched),
                        Account(service: "GitHub", user: "design-team", observation: .matched),
                        Account(service: "Figma", user: "studio@example.org"),
                    ]
                    try db.save(work)
                }
                try manager.reload()
                await manager.refreshExtensions(source)
                manager.go("home")
                try await Task.sleep(nanoseconds: 700_000_000)
                capture("home")
                manager.panel = .history(source.id)
                try await Task.sleep(nanoseconds: 600_000_000)
                capture("history")
                manager.panel = nil
                try await Task.sleep(nanoseconds: 500_000_000)
                manager.panel = .editor(nil)
                try await Task.sleep(nanoseconds: 600_000_000)
                capture("editor")
                manager.panel = nil
                guard let target = manager.profiles.first(where: { $0.name == "Sandbox" }) else { throw Problem("no target") }
                manager.go(target.id)
                try await Task.sleep(nanoseconds: 600_000_000)
                capture("detail")
                manager.panel = .extensions(target)
                try await Task.sleep(nanoseconds: 800_000_000)
                capture("extensions")
                manager.panel = nil
                try await Task.sleep(nanoseconds: 400_000_000)
                window.performClose(nil)
                try await Task.sleep(nanoseconds: 350_000_000)
                guard !window.isVisible, NSApp.activationPolicy() == .accessory else {
                    throw Problem("red close did not enter menu bar mode")
                }
                status.button?.performClick(nil)
                try await Task.sleep(nanoseconds: 400_000_000)
                guard quickPanel.isShown else { throw Problem("tray did not open") }
                capture("tray", view: quickPanel.contentViewController?.view)
                show()
                try await Task.sleep(nanoseconds: 350_000_000)
                guard window.isVisible, !quickPanel.isShown, NSApp.activationPolicy() == .regular else {
                    throw Problem("cannot restore manager from tray")
                }
                for (key, code) in [("w", UInt16(13)), ("q", UInt16(12))] {
                    guard let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [.command],
                        timestamp: 0, windowNumber: window.windowNumber, context: nil, characters: key,
                        charactersIgnoringModifiers: key, isARepeat: false, keyCode: code),
                        NSApp.mainMenu?.performKeyEquivalent(with: event) == true else { throw Problem("missing Cmd-" + key) }
                    try await Task.sleep(nanoseconds: 350_000_000)
                    guard !window.isVisible, NSApp.activationPolicy() == .accessory else {
                        throw Problem("Cmd-" + key + " failed")
                    }
                    if key == "w" {
                        show()
                        try await Task.sleep(nanoseconds: 350_000_000)
                    }
                }
                manager.custom = false
                try await NSWorkspace.shared.openApplication(at: layout.shortcut(target), configuration: .init())
                for _ in 0..<180 {
                    try await Task.sleep(nanoseconds: 150_000_000)
                    if let error = manager.error { throw Problem(error) }
                    if manager.browser.state(target).running && !manager.busy.contains(target.id) { break }
                }
                guard manager.browser.state(target).running else { throw Problem("shortcut did not launch") }
                guard !window.isVisible, NSApp.activationPolicy() == .accessory else {
                    throw Problem("hot shortcut restored manager unexpectedly")
                }
                status.button?.performClick(nil)
                try await Task.sleep(nanoseconds: 500_000_000)
                guard quickPanel.isShown, manager.running.contains(target.id), status.button?.title == " 1" else { throw Problem("missing live profile") }
                capture("tray-running", view: quickPanel.contentViewController?.view)
                choose(target)
                try await Task.sleep(nanoseconds: 1_500_000_000)
                guard !quickPanel.isShown, !window.isVisible, manager.error == nil else {
                    throw Problem(manager.error ?? "tray switch restored manager")
                }
                try manager.browser.quit(target)
                for _ in 0..<60 where manager.browser.state(target).running {
                    try await Task.sleep(nanoseconds: 100_000_000)
                }
                manager.poll()
                guard status.button?.title == "" else { throw Problem("stale tray count") }
                write("PASS")
            } catch {
                for p in manager.profiles where manager.browser.state(p).running { try? manager.browser.quit(p) }
                write(error.localizedDescription)
            }
            exit(0)
        }
    }
}
