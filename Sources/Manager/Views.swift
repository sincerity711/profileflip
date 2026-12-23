import SwiftUI

extension Color {
    static let mpBlue = Color(red: 0.13, green: 0.42, blue: 0.93)
    static let panel = Color(nsColor: .controlBackgroundColor)
    static let canvas = Color(nsColor: .windowBackgroundColor)
}
struct ActionStyle: ButtonStyle {
    var primary = false
    var small = false
    @Environment(\.isEnabled) var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.system(size: small ? 12 : 13, weight: .medium))
            .foregroundStyle(primary ? .white : Color.accentColor)
            .padding(.horizontal, small ? 11 : 14).frame(height: small ? 29 : 34)
            .background(
                primary ? Color.mpBlue : Color.accentColor.opacity(0.105), in: RoundedRectangle(cornerRadius: 8)
            )
            .opacity(!enabled ? 0.45 : configuration.isPressed ? 0.63 : 1)
            .contentShape(Rectangle())
    }
}
struct Badge: View {
    let color: Int, text: String, kind: BrowserKind, size: CGFloat
    init(_ p: Profile, _ size: CGFloat = 48) { self.init(p.color, p.badge, p.browser, size) }
    init(_ color: Int, _ text: String, _ kind: BrowserKind = .chrome, _ size: CGFloat) {
        self.color = color
        self.text = text
        self.kind = kind
        self.size = size
    }
    var body: some View {
        Image(nsImage: Artwork.image(color, text, kind: kind)).resizable().interpolation(.high)
            .frame(width: size, height: size)
            .shadow(color: .black.opacity(0.15), radius: 1, y: 1)
    }
}
struct Status: View {
    @EnvironmentObject var model: Manager
    let p: Profile
    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(
                model.issues[p.id] != nil
                    ? Color.orange : model.running.contains(p.id) ? .green : .secondary.opacity(0.5)
            ).frame(width: 7, height: 7)
            Text(model.status(p)).font(.system(size: 12)).foregroundStyle(.secondary)
        }.help(model.issues[p.id] ?? model.status(p))
    }
}
struct Service: View {
    let name: String
    var address = ""
    var iconOnly = false
    @Environment(\.colorScheme) var scheme
    var body: some View {
        HStack(spacing: 6) {
            Group {
                if let key = Account(service: name, address: address).symbol, let logo = Artwork.logo(key) {
                    let monochrome = ["chatgpt", "github", "apple", "x", "perplexity"].contains(key)
                    Image(nsImage: logo).renderingMode(monochrome ? .template : .original)
                        .resizable().interpolation(.high).scaledToFit()
                        .foregroundStyle(scheme == .dark ? Color.white : .black)
                } else {
                    Image(systemName: "globe").foregroundStyle(.secondary)
                }
            }.frame(width: 17, height: 17).accessibilityHidden(true)
            if !iconOnly { Text(Account(service: name).displayService).lineLimit(1) }
        }
    }
}
struct OpenButton: View {
    @EnvironmentObject var model: Manager
    let p: Profile
    var site: URL? = nil
    var body: some View {
        Button {
            model.open(p, site: site)
        } label: {
            HStack(spacing: 6) {
                if model.busy.contains(p.id) { ProgressView().controlSize(.small) }
                Text(site != nil ? L("profile.openSite") : model.running.contains(p.id) ? L("profile.switch") : L("profile.open"))
                Image(systemName: "arrow.up.right").font(.system(size: 11, weight: .semibold))
            }
        }.buttonStyle(ActionStyle(small: true)).disabled(model.busy.contains(p.id))
    }
}
struct More: View {
    @EnvironmentObject var model: Manager
    let p: Profile
    var body: some View {
        Menu {
            Button(L("profile.rename")) { model.panel = .editor(p) }
            Button(L("profile.findShortcut")) { NSWorkspace.shared.activateFileViewerSelecting([model.layout.shortcut(p)]) }
            if model.custom && !model.running.contains(p.id) {
                Button(L("profile.original", p.browser.shortName)) { model.open(p, original: true) }
            }
            if model.running.contains(p.id) { Button(L("profile.quit")) { model.quit(p) } }
            if !p.primary {
                Divider()
                Button(L("profile.remove"), role: .destructive) { model.panel = .remove(p) }
            }
        } label: {
            Image(systemName: "ellipsis").font(.title3).frame(width: 25, height: 25).contentShape(Rectangle())
        }
        .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().help(L("profile.manage") + p.name)
    }
}
extension View {
    func surface(tint: Color = .clear) -> some View {
        self.background {
            RoundedRectangle(cornerRadius: 15).fill(Color.panel)
                .overlay(
                    RoundedRectangle(cornerRadius: 15).fill(
                        RadialGradient(
                            colors: [tint.opacity(0.10), .clear], center: .topLeading, startRadius: 1, endRadius: 235)
                    )
                )
                .overlay(RoundedRectangle(cornerRadius: 15).stroke(.primary.opacity(0.105), lineWidth: 1))
                .shadow(color: .black.opacity(0.04), radius: 3, y: 2)
        }
    }
}
private struct TileAccount: View {
    let account: Account
    var body: some View {
        HStack(spacing: 8) {
            Service(name: account.service, address: account.address)
                .frame(width: 82, alignment: .leading).foregroundStyle(.secondary)
                .help(account.displayService)
            Text(account.displayUser).lineLimit(1).truncationMode(.middle)
                .frame(maxWidth: .infinity, alignment: .leading).help(account.displayUser)
            if account.sessionHint == true {
                Image(systemName: "globe").font(.caption).foregroundStyle(.secondary)
                    .help(L("account.sessionHelp"))
            }
        }.font(.system(size: 12.5)).frame(height: 19)
    }
}

struct Tile: View {
    @EnvironmentObject var model: Manager
    let p: Profile
    var body: some View {
        let accounts = p.accounts
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Button {
                    model.go(p.id)
                } label: {
                    HStack(spacing: 12) {
                        Badge(p, 50)
                        VStack(alignment: .leading, spacing: 5) {
                            HStack(spacing: 6) {
                                Text(p.name).font(.system(size: 17, weight: .semibold)).lineLimit(1)
                                if p.browser == .edge {
                                    Text("Edge").font(.system(size: 10.5, weight: .medium))
                                        .foregroundStyle(.secondary)
                                        .padding(.horizontal, 5).padding(.vertical, 1.5)
                                        .background(.primary.opacity(0.07), in: Capsule())
                                }
                            }
                            Status(p: p)
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                }.buttonStyle(.plain)
                if accounts.count > 3 {
                    Button(L("account.all", accounts.count)) { model.go(p.id) }
                        .buttonStyle(.link).font(.caption).fixedSize().help(L("account.showAll"))
                }
                More(p: p)
            }
            VStack(alignment: .leading, spacing: 8) {
                if accounts.isEmpty {
                    Text(L("account.empty"))
                        .font(.callout).foregroundStyle(.secondary)
                }
                ForEach(accounts.prefix(3)) { account in
                    TileAccount(account: account)
                }
            }.frame(maxWidth: .infinity, minHeight: 73, alignment: .leading).padding(.vertical, 14)
            Divider()
            HStack {
                Button {
                    model.go(p.id)
                } label: {
                    Label(
                        model.inventoryUnavailable(p) ? L("extensions.unavailable") : localizedCount("count.extensions", model.inventory(p).count),
                        systemImage: "puzzlepiece.extension")
                }.buttonStyle(.plain).font(.system(size: 12)).foregroundStyle(.secondary)
                Spacer()
                OpenButton(p: p)
            }.padding(.top, 10)
        }.padding(.horizontal, 17).padding(.top, 16).padding(.bottom, 12)
            .surface(tint: Color(nsColor: Artwork.colors[p.color]))
    }
}
struct AccountRow: View {
    @EnvironmentObject var model: Manager
    let p: Profile, a: Account
    var showOwner = false
    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                Service(name: a.service, address: a.address).fontWeight(.medium)
                Text(a.displayUser).textSelection(.enabled).lineLimit(2)
                if a.sessionHint == true {
                    Text(L("account.session") + (a.observed.map { " · " + $0.displayTime } ?? "")).font(.caption).foregroundStyle(.secondary)
                } else if a.isGoogle {
                    Text(L("account.chrome")).font(.caption).foregroundStyle(.secondary)
                } else if let summary = a.douyinSummary {
                    let color: Color =
                        a.douyinState == .active
                        ? .green : (a.douyinState == .loggedInUnknown ? .blue : (a.douyinState == .signedOut ? .orange : .secondary))
                    Text(summary + (a.douyinChecked.map { " · " + $0.displayTime } ?? "")).font(.caption)
                        .foregroundStyle(color)
                }
            }
            Spacer()
            if showOwner {
                Button {
                    model.go(p.id)
                } label: {
                    HStack {
                        Badge(p, 26)
                        Text(p.name).lineLimit(1)
                    }
                }
                .buttonStyle(.plain).frame(maxWidth: 155, alignment: .leading)
            }
            if a.isGoogle {
                GoogleOpen(profile: p, account: a)
            } else if a.isDouyin {
                DouyinOpen(profile: p, account: a)
            } else {
                OpenButton(p: p, site: a.site)
            }
        }.padding(.vertical, 12)
    }
}
struct Detail: View {
    @EnvironmentObject var model: Manager
    let p: Profile
    var body: some View {
        VStack(alignment: .leading, spacing: 17) {
            Button {
                model.go("home")
            } label: {
                Label(L("profile.all"), systemImage: "chevron.left")
            }.buttonStyle(.plain).foregroundStyle(.secondary)
            HStack(spacing: 12) {
                Badge(p, 61)
                VStack(alignment: .leading, spacing: 5) {
                    Text(p.name).font(.title.bold()).lineLimit(1)
                    HStack(spacing: 8) {
                        Status(p: p)
                        Text("·").foregroundStyle(.tertiary)
                        Text(p.browser.displayName).font(.system(size: 12)).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                OpenButton(p: p)
                More(p: p)
            }
            if let issue = model.issues[p.id] {
                Label(issue, systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
            }
            HStack {
                Text(L("account.heading")).font(.title3.bold())
                if let date = p.checkedAt {
                    Text(L("account.read") + date.displayTime).font(.caption).foregroundStyle(.secondary)
                }
            }
            VStack(alignment: .leading, spacing: 0) {
                let accounts = p.accounts
                if accounts.isEmpty {
                    Text(L("account.empty")).foregroundStyle(.secondary).padding(.vertical, 20)
                }
                ForEach(accounts) { a in
                    if accounts.first?.id != a.id { Divider() }
                    AccountRow(p: p, a: a)
                }
            }.frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 16).surface()
            HStack {
                Text(L("extensions.heading")).font(.title3.bold())
                Spacer()
                if !p.primary {
                    let sourceName = model.primary(for: p.browser)?.name ?? p.browser.primarySuggestedName
                    Button(L("extensions.import", sourceName)) { model.panel = .extensions(p) }
                        .buttonStyle(ActionStyle(small: true)).disabled(model.busy.contains(p.id))
                }
            }
            VStack(alignment: .leading, spacing: 0) {
                let all = p.displayedExtensions(model.inventory(p))
                if all.isEmpty {
                    Text(model.inventoryUnavailable(p) ? L("extensions.readFailed") : L("extensions.none")).foregroundStyle(
                        .secondary
                    ).padding(.vertical, 14)
                }
                ForEach(all) { item in
                    HStack {
                        if let icon = model.addonIcons[p.id]?[item.id] {
                            Image(nsImage: icon).resizable().scaledToFit().frame(width: 19, height: 19)
                        } else if Account(service: item.name).symbol != nil {
                            Service(name: item.name, iconOnly: true).frame(width: 19)
                        } else {
                            Image(systemName: "puzzlepiece.extension").foregroundStyle(.secondary)
                        }
                        Text(item.displayName).lineLimit(1)
                        Spacer()
                        Text(L(item.status.rawValue))
                            .foregroundStyle(.secondary)
                        if item.status == .pending || item.status == .failed, let url = item.storeURL {
                            Button(item.status == .pending ? L("extensions.install") : L("extensions.retry")) { model.open(p, site: url) }
                        }
                    }.padding(.vertical, 11)
                    if all.last?.id != item.id { Divider() }
                }
            }.padding(.horizontal, 16).frame(maxWidth: .infinity, alignment: .leading).surface()
            if !p.inherited.isEmpty {
                Text(L("inherit.title") + p.inherited.map { L($0) }.joined(separator: " · ")).foregroundStyle(.secondary)
            }
            Text(L("profile.data")).font(.title3.bold())
            HStack {
                Text(p.path).textSelection(.enabled).foregroundStyle(.secondary)
                Spacer()
                Button(L("common.finder")) { NSWorkspace.shared.activateFileViewerSelecting([p.root]) }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            Task { await model.refreshExtensions(p) }
        }
    }
}
