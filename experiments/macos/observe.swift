import AppKit
import ApplicationServices
import CryptoKit

func signature(_ icon: NSImage?) -> String {
    guard let icon, let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 64, pixelsHigh: 64, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 256, bitsPerPixel: 32), let ctx = NSGraphicsContext(bitmapImageRep: bitmap), let pixels = bitmap.bitmapData else { return "unknown" }
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = ctx
    icon.draw(in: NSRect(x: 0, y: 0, width: 64, height: 64))
    NSGraphicsContext.restoreGraphicsState()
    return SHA256.hash(data: Data(bytes: pixels, count: 64*256)).prefix(6).map { String(format:"%02x", $0) }.joined()
}

let args = CommandLine.arguments
let ws = NSWorkspace.shared
print("Accessibility=\(AXIsProcessTrusted()) screenshots=\(CGPreflightScreenCaptureAccess())")
let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String:Any]] ?? []
for i in stride(from: 1, to: args.count, by: 2) {
    let path = args[i+1]
    let pid = Int32(args[i])!
    guard let app = NSRunningApplication(processIdentifier: pid) else {
        print("pid=\(pid) unavailable")
        continue
    }
    let count = windows.filter { $0[kCGWindowOwnerPID as String] as? Int32 == pid && $0[kCGWindowLayer as String] as? Int == 0 }.count
    print("pid=\(pid) name=\(app.localizedName ?? "?") id=\(app.bundleIdentifier ?? "?") bundle=\(app.bundleURL?.lastPathComponent ?? "?") regular=\(app.activationPolicy == .regular) windows=\(count) launcherIcon=\(signature(ws.icon(forFile: path))) appIcon=\(signature(app.icon))")
    if ProcessInfo.processInfo.environment["PROBE_ACTIVATE"] == "1" {
        let requested = app.activate(options: [])
        RunLoop.current.run(until: Date().addingTimeInterval(0.5))
        print("pid=\(pid) activationRequested=\(requested) frontmost=\(ws.frontmostApplication?.processIdentifier == pid)")
    }
}
if let target = ProcessInfo.processInfo.environment["PROBE_TERMINATE"],
   let pid = Int32(target), let app = NSRunningApplication(processIdentifier: pid),
   app.bundleIdentifier == "com.google.Chrome",
   args.count == 7, args[3] == target {
    print("pid=\(pid) terminateRequested=\(app.terminate())")
}
