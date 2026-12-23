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
            if !iconOnly { Text(name).lineLimit(1) }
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
                Text(site != nil ? "打开网站" : model.running.contains(p.id) ? "切换" : "打开")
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
            Button("更名或换图标") { model.panel = .editor(p) }
            Button("在 Finder 中显示快捷方式") { NSWorkspace.shared.activateFileViewerSelecting([model.layout.shortcut(p)]) }
            if model.custom && !model.running.contains(p.id) {
                Button("用原版 \(p.browser.shortName) 打开") { model.open(p, original: true) }
            }
            if model.running.contains(p.id) { Button("退出此浏览器") { model.quit(p) } }
            if !p.primary {
                Divider()
                Button("移除…", role: .destructive) { model.panel = .remove(p) }
            }
        } label: {
            Image(systemName: "ellipsis").font(.title3).frame(width: 25, height: 25).contentShape(Rectangle())
        }
        .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().help("管理 " + p.name)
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
    let showPrimary: Bool

    private var status: (icon: String, color: Color, label: String, help: String)? {
        if account.sessionHint == true {
            return ("clock", .secondary, "本机会话", "发现会话记录，需在网页中确认身份和登录状态")
        }
        if let state = account.googleState, let summary = account.googleSummary {
            switch state {
            case .active: return ("checkmark.circle.fill", .green, "", summary)
            case .verification: return ("exclamationmark.triangle.fill", .orange, "需验证", summary)
            case .listed: return ("questionmark.circle", .secondary, "待核对", summary)
            case .signedOut, .missing: return ("clock", .secondary, state.rawValue, summary)
            }
        }
        if let state = account.douyinState, let summary = account.douyinSummary {
            let help = summary + (account.douyinChecked.map { " · " + $0.formatted() } ?? "")
            switch state {
            case .active: return ("checkmark.circle.fill", .green, "", help)
            case .loggedInUnknown: return ("checkmark.circle", .blue, "已登录", help)
            case .signedOut: return ("exclamationmark.triangle.fill", .orange, "已过期", help)
            case .missing: return ("clock", .secondary, "未登录", help)
            }
        }
        guard let note = account.observation else { return nil }
        let help = note.description + (account.observed.map { " · " + $0.formatted() } ?? "")
        switch note {
        case .matched: return ("checkmark.circle.fill", .green, "", help)
        case .verification: return ("exclamationmark.triangle.fill", .orange, "需验证", help)
        case .previous, .loginPage: return ("clock", .secondary, "历史", help)
        }
    }

    var body: some View {
        HStack(spacing: 7) {
            Service(name: account.service, address: account.address).foregroundStyle(.secondary)
                .frame(width: 80, alignment: .leading)
            Text(account.user).fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading).help(account.user)
            if showPrimary && account.chromePrimary == true {
                Text("主账户").font(.caption).foregroundStyle(.secondary).fixedSize().help("Chrome 主账户")
            }
            if let status {
                HStack(spacing: 4) {
                    if !status.label.isEmpty { Text(status.label) }
                    Image(systemName: status.icon)
                }.font(.caption).fixedSize().foregroundStyle(status.color)
                    .accessibilityElement(children: .ignore).accessibilityLabel(status.help).help(status.help)
            }
        }.font(.system(size: 12.5))
    }
}

struct Tile: View {
    @EnvironmentObject var model: Manager
    let p: Profile
    var body: some View {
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
                More(p: p)
            }
            VStack(alignment: .leading, spacing: 8) {
                if p.accounts.isEmpty {
                    Text("暂无账户记录").font(.callout).foregroundStyle(.secondary)
                }
                let accounts = p.homeAccounts
                let multipleGoogle = accounts.lazy.filter(\.isGoogle).prefix(2).count == 2
                ForEach(accounts.prefix(4)) { account in
                    TileAccount(account: account, showPrimary: multipleGoogle)
                }
                if accounts.count > 4 {
                    Button("查看全部 \(accounts.count) 条记录") { model.go(p.id) }.buttonStyle(.link).font(.caption)
                }
            }.padding(.vertical, 12).frame(
                maxWidth: .infinity, minHeight: 91, maxHeight: .infinity, alignment: .leading)
            Divider()
            HStack {
                Button {
                    model.go(p.id)
                } label: {
                    Label(
                        model.inventoryUnavailable(p) ? "无法读取扩展" : "\(model.inventory(p).count) 个扩展",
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
                Text(a.user).textSelection(.enabled).lineLimit(2)
                if a.sessionHint == true {
                    Text("本机会话 · 请在网页核对身份" + (a.observed.map { " · " + $0.formatted() } ?? "")).font(.caption).foregroundStyle(.secondary)
                } else if a.source == "Chrome 账户列表" {
                    Text("Chrome 账户列表 · 网页登录状态未知").font(.caption).foregroundStyle(.secondary)
                } else if let summary = a.googleSummary {
                    Text(summary + (a.googleChecked.map { " · " + $0.formatted() } ?? "")).font(.caption)
                        .foregroundStyle(a.googleState == .active ? Color.green : .secondary)
                } else if let summary = a.douyinSummary {
                    let color: Color =
                        a.douyinState == .active
                        ? .green : (a.douyinState == .loggedInUnknown ? .blue : (a.douyinState == .signedOut ? .orange : .secondary))
                    Text(summary + (a.douyinChecked.map { " · " + $0.formatted() } ?? "")).font(.caption)
                        .foregroundStyle(color)
                } else if let note = a.observation {
                    Text(note.description + (a.observed.map { " · " + $0.formatted() } ?? "")).font(.caption)
                        .foregroundStyle(
                            note == .matched ? Color.green : (note == .verification ? .orange : .secondary))
                }
                if a.googleSummary == nil && a.douyinSummary == nil && a.observation == nil, let date = a.confirmed {
                    Text("上次确认 " + date.formatted()).font(.caption).foregroundStyle(.secondary)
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
                Label("全部浏览器", systemImage: "chevron.left")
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
                Text("账户").font(.title3.bold())
                if let date = p.checkedAt {
                    Text("更新于 " + date.formatted()).font(.caption).foregroundStyle(.secondary)
                }
            }
            VStack(alignment: .leading, spacing: 0) {
                if p.accounts.isEmpty {
                    Text("暂无账户记录").foregroundStyle(.secondary).padding(.vertical, 20)
                }
                ForEach(p.accounts) { a in
                    if p.accounts.first?.id != a.id { Divider() }
                    AccountRow(p: p, a: a)
                }
            }.frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 16).surface()
            HStack {
                Text("浏览器扩展").font(.title3.bold())
                Spacer()
                if !p.primary {
                    let sourceName = model.primary(for: p.browser)?.name ?? p.browser.primarySuggestedName
                    Button("从 \(sourceName) 导入") { model.panel = .extensions(p) }
                        .buttonStyle(ActionStyle(small: true)).disabled(model.busy.contains(p.id))
                }
            }
            VStack(alignment: .leading, spacing: 0) {
                let all = p.displayedExtensions(model.inventory(p))
                if all.isEmpty {
                    Text(model.inventoryUnavailable(p) ? "无法读取扩展目录。" : "暂未发现扩展").foregroundStyle(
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
                        Text(item.name).lineLimit(1)
                        Spacer()
                        Text(item.status == "已安装" && model.inaccessible.contains(p.id) ? "上次记录" : item.status)
                            .foregroundStyle(.secondary)
                        if item.status == "待确认" || item.status == "未成功", let url = item.storeURL {
                            Button(item.status == "待确认" ? "前往安装" : "重试安装") { model.open(p, site: url) }
                        }
                    }.padding(.vertical, 11)
                    if all.last?.id != item.id { Divider() }
                }
            }.padding(.horizontal, 16).frame(maxWidth: .infinity, alignment: .leading).surface()
            if !p.inherited.isEmpty {
                Text("创建时已继承 · " + p.inherited.joined(separator: "、")).foregroundStyle(.secondary)
            }
            Text("浏览器数据").font(.title3.bold())
            HStack {
                Text(p.path).textSelection(.enabled).foregroundStyle(.secondary)
                Spacer()
                Button("在 Finder 显示") { NSWorkspace.shared.activateFileViewerSelecting([p.root]) }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            Task { await model.refreshExtensions(p) }
        }
    }
}
