import AppKit

enum Artwork {
    static let colors: [NSColor] = [0x317af2, 0xe84447, 0x13a472, 0xed990a, 0x8654ef, 0xe34d97, 0x007f9d].map {
        value in
        NSColor(
            srgbRed: CGFloat(value >> 16) / 255, green: CGFloat(value >> 8 & 255) / 255,
            blue: CGFloat(value & 255) / 255, alpha: 1)
    }
    static func logo(_ name: String) -> NSImage? {
        if let file = Bundle.main.url(forResource: name, withExtension: "png", subdirectory: "Logos") {
            return NSImage(contentsOf: file)
        }
        #if CHECKS
            return NSImage(contentsOfFile: "Resources/Logos/" + name + ".png")
        #else
            return nil
        #endif
    }

    static let brand = Bundle.main.url(forResource: "AppIcon", withExtension: "png")
        .flatMap { NSImage(contentsOf: $0) } ?? NSImage(named: NSImage.applicationIconName)!

    static func image(_ index: Int = 0, _ badge: String = "", kind: BrowserKind = .chrome) -> NSImage {
        NSImage(size: NSSize(width: 512, height: 512), flipped: false) { rect in
            let color = colors[index]
            let box = NSBezierPath(roundedRect: rect.insetBy(dx: 18, dy: 18), xRadius: 112, yRadius: 112)
            NSGradient(colors: [.white, NSColor(white: 0.94, alpha: 1)])?.draw(in: box, angle: -65)
            let tinted = !badge.isEmpty || index != 0
            if tinted {
                let dark = color.blended(withFraction: 0.18, of: .black)!
                let light = color.blended(withFraction: 0.32, of: .white)!
                NSGradient(starting: light, ending: dark)?.draw(in: box, angle: -65)
            }
            let rim = rect.insetBy(dx: 48, dy: 48)
            NSColor.white.setFill()
            NSBezierPath(ovalIn: rim).fill()
            let prefix = kind.logoPrefix
            let browserLogo = logo(tinted ? "\(prefix)-\(index)" : prefix) ?? logo(prefix)
            browserLogo?.draw(in: rim.insetBy(dx: 10, dy: 10))
            guard !badge.isEmpty else { return true }
            let disk = NSRect(x: 291, y: 3, width: 218, height: 218)
            NSGraphicsContext.saveGraphicsState()
            let shadow = NSShadow()
            shadow.shadowColor = NSColor.black.withAlphaComponent(0.28)
            shadow.shadowBlurRadius = 12
            shadow.shadowOffset = NSSize(width: 0, height: -4)
            shadow.set()
            NSColor.white.setFill()
            NSBezierPath(ovalIn: disk).fill()
            NSGraphicsContext.restoreGraphicsState()
            let fill = color.blended(withFraction: index == 3 ? 0.19 : 0.08, of: .black)!
            fill.setFill()
            NSBezierPath(ovalIn: disk.insetBy(dx: 12, dy: 12)).fill()
            let text = badge as NSString
            let font = NSFont.systemFont(ofSize: 136, weight: .heavy)
            let raw = text.size(withAttributes: [.font: font])
            let scale = min(1, 157 / max(1, raw.width))
            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 136 * scale, weight: .heavy), .foregroundColor: NSColor.white,
            ]
            let size = text.size(withAttributes: attrs)
            text.draw(
                at: CGPoint(x: disk.midX - size.width / 2, y: disk.midY - size.height / 2 + 3), withAttributes: attrs)
            return true
        }
    }
    static func write(_ image: NSImage, to url: URL) throws {
        let iconset = url.deletingLastPathComponent().appendingPathComponent(UUID().uuidString + ".iconset")
        try iconset.makeDirectory()
        defer { try? fm.removeItem(at: iconset) }
        for size in [16, 32, 128, 256, 512] {
            for scale in 1...2 {
                let n = size * scale
                guard
                    let rep = NSBitmapImageRep(
                        bitmapDataPlanes: nil, pixelsWide: n, pixelsHigh: n, bitsPerSample: 8, samplesPerPixel: 4,
                        hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
                    let context = NSGraphicsContext(bitmapImageRep: rep)
                else { throw Problem(L("error.draw")) }
                NSGraphicsContext.saveGraphicsState()
                NSGraphicsContext.current = context
                context.imageInterpolation = .high
                image.draw(in: NSRect(x: 0, y: 0, width: n, height: n))
                NSGraphicsContext.restoreGraphicsState()
                let file = "icon_\(size)x\(size)" + (scale == 2 ? "@2x" : "") + ".png"
                try rep.representation(using: .png, properties: [:])?.write(to: iconset.appendingPathComponent(file))
            }
        }
        try command("/usr/bin/iconutil", ["-c", "icns", iconset.path, "-o", url.path], L("error.icon"))
    }
}
func command(_ path: String, _ args: [String], _ failure: String) throws {
    let job = Process()
    job.executableURL = URL(fileURLWithPath: path)
    job.arguments = args
    job.standardError = FileHandle.nullDevice
    job.standardOutput = FileHandle.nullDevice
    try job.run()
    job.waitUntilExit()
    guard job.terminationStatus == 0 else { throw Problem(failure) }
}
func exchange(_ from: URL, _ to: URL) throws {
    if !to.exists {
        try fm.moveItem(at: from, to: to)
        return
    }
    guard renamex_np(from.path, to.path, UInt32(RENAME_SWAP)) == 0 else {
        throw Problem(L("error.replace", to.lastPathComponent))
    }
}
struct Shortcuts {
    let layout: Layout
    func owns(_ url: URL, _ p: Profile) -> Bool {
        guard url.canonical.path == url.path,
            let info = NSDictionary(contentsOf: url.appendingPathComponent("Contents/Info.plist"))
        else { return false }
        return info["CFBundleIdentifier"] as? String == "local.myprofiles.entry." + p.id
            && info["ProfileID"] as? String == p.id
    }
    func install(_ p: Profile, replacing old: Profile?, commit: () throws -> Void) throws {
        try p.validate()
        try p.checkDirectory()
        try layout.applications.makeDirectory()
        let dest = layout.shortcut(p)
        if dest.exists && !owns(dest, p) { throw Problem(L("error.existingApp")) }
        let stage = layout.applications.appendingPathComponent(".mp-\(UUID().uuidString).app")
        defer { try? fm.removeItem(at: stage) }
        let contents = stage.appendingPathComponent("Contents")
        let resources = contents.appendingPathComponent("Resources")
        try resources.makeDirectory()
        try contents.appendingPathComponent("MacOS").makeDirectory()
        let launcher = layout.manager.appendingPathComponent("Contents/Helpers/Launcher")
        try fm.copyItem(at: launcher, to: contents.appendingPathComponent("MacOS/Launcher"))
        try Artwork.write(
            Artwork.image(p.color, p.badge, kind: p.browser), to: resources.appendingPathComponent("Icon.icns"))
        let info: [String: Any] = [
            "CFBundleIdentifier": "local.myprofiles.entry." + p.id, "ProfileID": p.id,
            "CFBundleName": "MP · " + p.name, "CFBundleExecutable": "Launcher", "CFBundleIconFile": "Icon.icns",
            "CFBundleVersion": "2", "CFBundlePackageType": "APPL", "LSUIElement": true,
            "ManagerPath": layout.manager.path,
        ]
        try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0).write(
            to: contents.appendingPathComponent("Info.plist"))
        try Data(p.id.utf8).write(to: resources.appendingPathComponent("Open.myprofile"))
        try command("/usr/bin/codesign", ["--force", "--sign", "-", stage.path], L("error.sign"))
        try command("/usr/bin/codesign", ["--verify", stage.path], L("error.verify"))
        guard !dest.exists || owns(dest, p) else { throw Problem(L("error.destination")) }
        try exchange(stage, dest)
        do { try commit() } catch {
            if stage.exists { try exchange(stage, dest) } else if owns(dest, p) { try fm.removeItem(at: dest) }
            throw error
        }
        if let old {
            let previous = layout.shortcut(old)
            if previous.path.lowercased() != dest.path.lowercased(), owns(previous, old) {
                try? fm.removeItem(at: previous)
            }
        }
        NSWorkspace.shared.noteFileSystemChanged(dest.path)
    }
}
