import SwiftUI

struct Panels: View {
    @EnvironmentObject var model: Manager
    let panel: Panel
    @MPState var checked = Set<String>()
    @MPState var working = false
    func footer(_ title: String, disabled: Bool = false, action: @escaping () -> Void) -> some View {
        HStack {
            Spacer()
            Button("取消") { model.panel = nil }.keyboardShortcut(.cancelAction)
            Button(title, action: action).buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction).disabled(
                disabled)
        }.controlSize(.large)
    }
    @ViewBuilder var body: some View {
        VStack(alignment: .leading, spacing: 17) {
            switch panel {
            case .editor(let p): Editor(original: p)
            case .extensions(let p): ExtensionImport(target: p)
            case .douyinLabel(let p, let a): DouyinLabelEditor(profile: p, account: a)
            case .history(let id):
                if let profile = model.profile(id) {
                    let records = profile.history
                    HStack {
                        Text("历史账户").font(.title2.bold())
                        Text(profile.name).foregroundStyle(.secondary).lineLimit(1)
                        Spacer()
                        Text("\(records.count) 条").foregroundStyle(.secondary)
                    }
                    Text("删除只影响本机记录，不会退出网站或清除 Cookie。")
                        .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    ScrollView {
                        VStack(spacing: 0) {
                            ForEach(records) { a in
                                if a.id != records.first?.id { Divider() }
                                HStack(spacing: 12) {
                                    Service(name: a.service, address: a.address, iconOnly: true)
                                        .frame(width: 31, height: 31)
                                        .background(.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(a.user).fontWeight(.medium).lineLimit(1).truncationMode(.middle)
                                            .textSelection(.enabled).help(a.user)
                                        Text(a.service + " · " + a.historyReason)
                                            .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                    }
                                    Spacer()
                                    DeleteHistoryButton(p: profile, a: a)
                                }.padding(.horizontal, 12).frame(height: 62)
                            }
                        }
                    }.frame(height: min(315, CGFloat(records.count) * 63)).scrollBounceBehavior(.basedOnSize)
                        .surface()
                }
                HStack {
                    Spacer()
                    Button("完成") { model.panel = nil }.keyboardShortcut(.cancelAction).controlSize(.large)
                }
            case .importing:
                Text("接管已有浏览器").font(.title2.bold())
                Text("勾选后将创建 MP · 快捷方式，并在本机自动识别常用网站的账户和会话。原启动器和登录数据会保留。").foregroundStyle(.secondary).fixedSize(
                    horizontal: false, vertical: true)
                if model.discovered.isEmpty {
                    Text("没有发现未接管的本机目录。").padding(.vertical)
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 14) {
                            ForEach(model.discovered) { p in
                                Toggle(
                                    isOn: Binding(
                                        get: { checked.contains(p.id) },
                                        set: { on in if on { checked.insert(p.id) } else { checked.remove(p.id) } })
                                ) {
                                    HStack(alignment: .top, spacing: 10) {
                                        Badge(p, 38)
                                        VStack(alignment: .leading, spacing: 4) {
                                            HStack(spacing: 6) {
                                                Text(p.name).fontWeight(.semibold)
                                                Text(p.browser.shortName).font(.caption).foregroundStyle(.secondary)
                                                    .padding(.horizontal, 5).padding(.vertical, 1)
                                                    .background(.primary.opacity(0.07), in: Capsule())
                                            }
                                            Text(p.path).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                                                .fixedSize(horizontal: false, vertical: true)
                                            ForEach(p.accounts) { a in
                                                HStack {
                                                    Service(name: a.service, address: a.address)
                                                    Text(a.user)
                                                }.font(.callout)
                                            }
                                        }
                                    }
                                }.frame(maxWidth: .infinity, alignment: .leading)
                                Divider()
                            }
                        }.padding(4)
                    }.frame(height: min(398, CGFloat(model.discovered.count) * 113))
                }
                footer("接管所选 (\(checked.count))", disabled: checked.isEmpty || working) {
                    working = true
                    model.adopt(checked)
                    working = false
                    checked.removeAll()
                }
            case .remove(let p):
                Text("移除「\(p.name)」？").font(.title2.bold())
                Text("将删除管理记录、\(p.accounts.count) 条账户记录和继承清单。生成的快捷方式及托管 \(p.browser.shortName) 副本将移入废纸篓。")
                Text("保留原启动器、登录状态及浏览器数据，可重新接管。").fontWeight(.medium)
                Text(p.path).textSelection(.enabled).foregroundStyle(.secondary)
                HStack {
                    Spacer()
                    Button("取消") { model.panel = nil }.keyboardShortcut(.cancelAction)
                    if model.running.contains(p.id) {
                        Button("先退出此浏览器") { model.quit(p) }
                    } else {
                        Button("确认移除", role: .destructive) { model.remove(p) }
                    }
                }.controlSize(.large)
            case .settings:
                Text("启动设置").font(.title2.bold())
                Toggle("为浏览器生成独立运行图标（实验）", isOn: $model.custom)
                Text("开启后，下次冷启动会用 APFS 克隆已签名的 Chrome / Edge，并设置 Finder 图标。原版升级后会重建副本。首次启动可能需要数十秒。").foregroundStyle(
                    .secondary)
                Label(
                    "请固定 ~/Applications 中的 MP · 快捷方式。直接固定运行中的浏览器副本可能误开主环境。",
                    systemImage: "exclamationmark.triangle.fill"
                ).foregroundStyle(.orange)
                Text("关闭时仍使用独立目录和带图标的快捷方式。已运行的实例不会被强制重启。")
                Divider()
                Button("显示本机管理目录") { NSWorkspace.shared.open(model.layout.base) }
                HStack {
                    Spacer()
                    Button("完成") { model.panel = nil }.keyboardShortcut(.defaultAction)
                }
            }
        }.padding(24).frame(width: 510).fixedSize(horizontal: false, vertical: true).background(Color.canvas)
    }
}
struct Editor: View {
    @EnvironmentObject var model: Manager
    let original: Profile?
    @MPState var name: String
    @MPState var browser: BrowserKind
    @MPState var color: Int
    @MPState var badge: String
    @MPState var inherit = false
    @MPState var plan = Inheritance()
    init(original: Profile?) {
        self.original = original
        _name = MPState(initialValue: original?.name ?? "")
        _browser = MPState(initialValue: original?.browser ?? .chrome)
        _color = MPState(initialValue: original?.color ?? 4)
        _badge = MPState(initialValue: original?.badge ?? "")
    }
    var display: String { badge.isEmpty && original == nil ? String(name.trimmed.prefix(1)).uppercased() : badge }
    var body: some View {
        Text(original == nil ? "新建浏览器" : "编辑浏览器").font(.title2.bold())
        if original == nil {
            Picker("浏览器内核", selection: $browser) {
                ForEach(BrowserKind.allCases, id: \.self) { kind in
                    Text(kind.displayName).tag(kind)
                }
            }.pickerStyle(.segmented)
            if model.layout.app(for: browser) == nil {
                Label("本机未检测到 \(browser.displayName)，创建后安装该浏览器即可直接打开。", systemImage: "info.circle")
                    .font(.callout).foregroundStyle(.orange)
            }
        }
        HStack(spacing: 20) {
            Badge(color, display, browser, 78)
            VStack(alignment: .leading, spacing: 10) {
                TextField("名称，例如 Work", text: $name)
                TextField("角标编号或缩写，最多两个字符", text: $badge)
            }.textFieldStyle(.roundedBorder).controlSize(.large)
        }
        HStack(spacing: 13) {
            Text("图标颜色").foregroundStyle(.secondary)
            ForEach(Artwork.colors.indices, id: \.self) { i in
                Button {
                    color = i
                } label: {
                    Circle().fill(Color(nsColor: Artwork.colors[i])).frame(width: 24, height: 24)
                        .overlay { if color == i { Image(systemName: "checkmark").bold().foregroundStyle(.white) } }
                }.buttonStyle(.plain).accessibilityLabel("颜色 \(i+1)")
            }
        }
        if original == nil {
            Divider()
            if let source = model.primary(for: browser) {
                Picker("", selection: $inherit) {
                    Text("空白环境").tag(false)
                    Text("从 \(source.name) 一次性继承").tag(true)
                }.labelsHidden().pickerStyle(.segmented)
                if inherit {
                    Toggle("网页书签（仅 HTTP / HTTPS）", isOn: $plan.bookmarks).disabled(
                        !source.user.appendingPathComponent("Bookmarks").exists)
                    Toggle("偏好 · 书签栏和主页按钮", isOn: $plan.preferences).disabled(
                        !source.user.appendingPathComponent("Preferences").exists)
                    Text("扩展 · 创建后逐项在 \(browser.storeName) 确认安装").fontWeight(.medium)
                    let items = model.inventory(source)
                    if items.isEmpty {
                        Text("未发现可选扩展。").foregroundStyle(.secondary)
                    } else {
                        ScrollView {
                            VStack(alignment: .leading, spacing: 8) {
                                ForEach(items) { a in
                                    Toggle(
                                        a.name,
                                        isOn: Binding(
                                            get: { plan.addons.contains { $0.id == a.id } },
                                            set: { on in
                                                plan.addons.removeAll { $0.id == a.id }
                                                if on { plan.addons.append(a) }
                                            }))
                                }
                            }.frame(maxWidth: .infinity, alignment: .leading)
                        }.frame(height: min(124, CGFloat(items.count) * 27))
                    }
                    Text(
                        "将复制 \(Int(plan.bookmarks ? 1 : 0) + Int(plan.preferences ? 1 : 0)) 项设置或书签，\(plan.addons.count) 个扩展待安装。"
                    ).font(.callout)
                }
            }
            Text("新目录不会继承登录状态、密码、历史、扩展私有数据或账户记录。").foregroundStyle(.secondary)
        }
        Divider()
        HStack {
            Text("MP · " + (name.trimmed.isEmpty ? "名称" : name.trimmed) + ".app").foregroundStyle(.secondary)
                .lineLimit(1)
            Spacer()
            Button("取消") { model.panel = nil }.keyboardShortcut(.cancelAction)
            Button(original == nil ? "创建" : "保存") {
                model.edit(
                    original, name: name, browser: browser, color: color, badge: display,
                    plan: inherit ? plan : Inheritance())
            }
            .keyboardShortcut(.defaultAction).buttonStyle(.borderedProminent).disabled(
                name.trimmed.isEmpty || display.count > 2)
        }.controlSize(.large)
        .onChange(of: browser) { _, _ in
            inherit = false
            plan = Inheritance()
        }
    }
}
// The standalone Command Line Tools SDK ships the State wrapper without the SwiftUI macro plug-in.
typealias MPState<Value> = SwiftUI.State<Value>

struct DouyinLabelEditor: View {
    @EnvironmentObject var model: Manager
    let profile: Profile
    let account: Account
    @MPState private var nickname: String
    @MPState private var handle: String

    init(profile: Profile, account: Account) {
        self.profile = profile
        self.account = account
        let initialNick = account.user == DouyinIdentity.unknownPlaceholder ? "" : account.user
        _nickname = MPState(initialValue: initialNick)
        _handle = MPState(initialValue: account.douyinHandle ?? "")
    }

    var body: some View {
        HStack(spacing: 10) {
            Badge(profile, 38)
            VStack(alignment: .leading, spacing: 3) {
                Text("标注抖音账户").font(.title2.bold())
                Text("所属浏览器 · " + profile.name).foregroundStyle(.secondary)
            }
        }
        Text("当抖音未在本地缓存昵称时，可以打开主页核对后在此补充昵称或抖音号，便于搜索和区分。").foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
        VStack(alignment: .leading, spacing: 10) {
            TextField("抖音昵称", text: $nickname)
            TextField("抖音号（可选）", text: $handle)
        }.textFieldStyle(.roundedBorder).controlSize(.large)
        HStack {
            if let url = DouyinDestination.profile.url(secUID: account.douyinSecUID) {
                Button("打开抖音主页核对") { model.open(profile, site: url) }
            }
            Spacer()
            Button("取消") { model.panel = nil }.keyboardShortcut(.cancelAction)
            Button("保存") {
                model.labelDouyin(profile: profile, account: account, nickname: nickname, handle: handle)
            }.buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
                .disabled(nickname.trimmed.isEmpty && handle.trimmed.isEmpty)
        }.controlSize(.large)
    }
}

struct ExtensionImport: View {
    @EnvironmentObject var model: Manager
    let target: Profile
    @MPState private var loading = true
    @MPState private var selected = Set<String>()

    var body: some View {
        let source = model.primary(for: target.browser)
        let sourceName = source?.name ?? target.browser.primarySuggestedName
        let items = Addon.available(from: source.map(model.inventory) ?? [], excluding: model.inventory(target))
        let ids = Set(items.map(\.id))
        let choices = selected.intersection(ids)
        HStack {
            Badge(target, 38)
            VStack(alignment: .leading, spacing: 3) {
                Text("从 \(sourceName) 导入扩展").font(.title2.bold())
                Text("目标浏览器 · " + target.name).foregroundStyle(.secondary)
            }
        }
        if let source {
            if loading {
                ProgressView().controlSize(.small)
            } else if model.inventoryUnavailable(source) {
                Text("无法读取 \(source.name) 的扩展目录，也没有可用的历史记录。")
            } else if items.isEmpty {
                Text(model.inventory(source).isEmpty ? "\(source.name) 中暂无可导入的扩展。" : "目标浏览器已有这些扩展。")
            } else {
                if model.inaccessible.contains(source.id) || model.inaccessible.contains(target.id) {
                    Text(model.inventoryUnavailable(target) ? "无法读取目标扩展，请确认勾选项。" : "部分目录无法读取，已使用上次保存的扩展清单。")
                        .foregroundStyle(.secondary)
                }
                HStack {
                    Text("已选 \(choices.count) / \(items.count)").fontWeight(.medium)
                    Spacer()
                    Button(choices == ids ? "取消全选" : "全选") { selected = choices == ids ? [] : ids }
                        .buttonStyle(.link)
                }
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(items) { item in
                            Toggle(isOn: Binding(
                                get: { selected.contains(item.id) },
                                set: { if $0 { selected.insert(item.id) } else { selected.remove(item.id) } }
                            )) {
                                HStack {
                                    if let icon = model.addonIcons[source.id]?[item.id] {
                                        Image(nsImage: icon).resizable().scaledToFit().frame(width: 18, height: 18)
                                    }
                                    Text(item.name).lineLimit(1).help(item.name)
                                    Spacer()
                                }
                            }.frame(height: 32)
                        }
                    }.padding(.horizontal, 10)
                }.frame(height: min(CGFloat(items.count) * 32, 224)).padding(.vertical, 5).surface()
                Text("将在「\(target.name)」打开 \(choices.count) 个 \(target.browser.storeName)页面。请逐个确认安装。扩展设置和登录状态不会复制。")
                    .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        } else {
            Text("请先在「接管已有浏览器」中选择 \(target.browser.primarySuggestedName)。")
        }
        HStack {
            Spacer()
            Button("取消") { model.panel = nil }.keyboardShortcut(.cancelAction)
            Button("导入并打开商店") { model.importExtensions(into: target, selected: choices) }
                .buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
                .disabled(loading || choices.isEmpty || model.busy.contains(target.id))
        }.controlSize(.large)
        .task {
            guard let source else { return }
            await model.refreshExtensions(source)
            await model.refreshExtensions(target)
            let available = Addon.available(from: model.inventory(source), excluding: model.inventory(target))
            selected = Set(available.map(\.id))
            loading = false
        }
    }
}
