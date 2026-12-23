// Minimal native app that stays open for the lifetime of its own Chrome child.
import AppKit

let app = NSApplication.shared
app.setActivationPolicy(.regular)
let config = Bundle.main.url(forResource: "launch", withExtension: "json")!
let args = try JSONDecoder().decode([String].self, from: Data(contentsOf: config))
let dirArg = args.first { $0.hasPrefix("--user-data-dir=") }!
let dir = URL(fileURLWithPath: String(dirArg.dropFirst("--user-data-dir=".count)))
let browser = Process()
browser.executableURL = URL(fileURLWithPath: args[0])
browser.arguments = Array(args.dropFirst())
browser.terminationHandler = { _ in
    DispatchQueue.main.async { NSApplication.shared.terminate(nil) }
}
try browser.run()
try String(browser.processIdentifier).write(to: dir.appendingPathComponent("launch.pid"),
                                          atomically: true, encoding: .utf8)
try String(ProcessInfo.processInfo.processIdentifier).write(to: dir.appendingPathComponent("parent.pid"),
                                                         atomically: true, encoding: .utf8)
app.run()
