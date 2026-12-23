import SwiftUI

struct Panels: View {
    @EnvironmentObject var model: Manager
    let panel: Panel
    @MPState var checked = Set<String>()
    @MPState var working = false
    func footer(_ title: String, disabled: Bool = false, action: @escaping () -> Void) -> some View {
        HStack {
            Spacer()
            Button(L("common.cancel")) { model.panel = nil }.keyboardShortcut(.cancelAction)
            Button(title, action: action).buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction).disabled(
                disabled)
        }.controlSize(.large)
    }
    @ViewBuilder var body: some View {
        VStack(alignment: .leading, spacing: 17) {
            switch panel {
            case .editor(let p): Editor(original: p)
            case .extensions(let p): ExtensionImport(target: p)
            case .importing:
                Text(L("profile.import")).font(.title2.bold())
                Text(L("import.help")).foregroundStyle(.secondary).fixedSize(
                    horizontal: false, vertical: true)
                if model.discovered.isEmpty {
                    Text(L("import.empty")).padding(.vertical)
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
                                        }
                                    }
                                }.frame(maxWidth: .infinity, alignment: .leading)
                                Divider()
                            }
                        }.padding(4)
                    }.frame(height: min(398, CGFloat(model.discovered.count) * 113))
                }
                footer(L("import.selected", checked.count), disabled: checked.isEmpty || working) {
                    working = true
                    model.adopt(checked)
                    working = false
                    checked.removeAll()
                }
            case .remove(let p):
                Text(L("remove.title", p.name)).font(.title2.bold())
                Text(L("remove.help", p.browser.shortName))
                Text(L("remove.keep")).fontWeight(.medium)
                Text(p.path).textSelection(.enabled).foregroundStyle(.secondary)
                HStack {
                    Spacer()
                    Button(L("common.cancel")) { model.panel = nil }.keyboardShortcut(.cancelAction)
                    if model.running.contains(p.id) {
                        Button(L("remove.quit")) { model.quit(p) }
                    } else {
                        Button(L("remove.confirm"), role: .destructive) { model.remove(p) }
                    }
                }.controlSize(.large)
            case .settings:
                Text(L("settings.title")).font(.title2.bold())
                Picker(L("settings.language"), selection: $model.language) {
                    ForEach(AppLanguage.allCases, id: \.self) { language in
                        Text(language.title).tag(language)
                    }
                }.pickerStyle(.segmented).id(model.language)
                Divider()
                Toggle(L("settings.icons"), isOn: $model.custom)
                Text(L("settings.iconsHelp")).foregroundStyle(
                    .secondary)
                Label(
                    L("settings.pin"),
                    systemImage: "exclamationmark.triangle.fill"
                ).foregroundStyle(.orange)
                Text(L("settings.off"))
                Divider()
                Button(L("settings.folder")) { NSWorkspace.shared.open(model.layout.base) }
                HStack {
                    Spacer()
                    Button(L("common.done")) { model.panel = nil }.keyboardShortcut(.defaultAction)
                }
            }
        }.environment(\.locale, model.language.locale).padding(24).frame(width: 510).fixedSize(horizontal: false, vertical: true).background(Color.canvas)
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
        Text(original == nil ? L("profile.new") : L("editor.edit")).font(.title2.bold())
        if original == nil {
            Picker(L("editor.browser"), selection: $browser) {
                ForEach(BrowserKind.allCases, id: \.self) { kind in
                    Text(kind.displayName).tag(kind)
                }
            }.pickerStyle(.segmented)
            if model.layout.app(for: browser) == nil {
                Label(L("editor.missing", browser.displayName), systemImage: "info.circle")
                    .font(.callout).foregroundStyle(.orange)
            }
        }
        HStack(spacing: 20) {
            Badge(color, display, browser, 78)
            VStack(alignment: .leading, spacing: 10) {
                TextField(L("editor.name"), text: $name)
                TextField(L("editor.badge"), text: $badge)
            }.textFieldStyle(.roundedBorder).controlSize(.large)
        }
        HStack(spacing: 13) {
            Text(L("editor.icon")).foregroundStyle(.secondary)
            ForEach(Artwork.colors.indices, id: \.self) { i in
                Button {
                    color = i
                } label: {
                    Circle().fill(Color(nsColor: Artwork.colors[i])).frame(width: 24, height: 24)
                        .overlay { if color == i { Image(systemName: "checkmark").bold().foregroundStyle(.white) } }
                }.buttonStyle(.plain).accessibilityLabel(L("editor.color", i+1))
            }
        }
        if original == nil {
            Divider()
            if let source = model.primary(for: browser) {
                Picker("", selection: $inherit) {
                    Text(L("editor.blank")).tag(false)
                    Text(L("editor.copy", source.name)).tag(true)
                }.labelsHidden().pickerStyle(.segmented)
                if inherit {
                    Toggle(L("editor.bookmarks"), isOn: $plan.bookmarks).disabled(
                        !source.user.appendingPathComponent("Bookmarks").exists)
                    Toggle(L("editor.prefs"), isOn: $plan.preferences).disabled(
                        !source.user.appendingPathComponent("Preferences").exists)
                    Text(L("editor.extensions", browser.storeName)).fontWeight(.medium)
                    let items = model.inventory(source)
                    if items.isEmpty {
                        Text(L("editor.none")).foregroundStyle(.secondary)
                    } else {
                        ScrollView {
                            VStack(alignment: .leading, spacing: 8) {
                                ForEach(items) { a in
                                    Toggle(
                                        a.displayName,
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
                        L("editor.plan", Int(plan.bookmarks ? 1 : 0) + Int(plan.preferences ? 1 : 0), plan.addons.count)
                    ).font(.callout)
                }
            }
            Text(L("editor.privacy")).foregroundStyle(.secondary)
        }
        Divider()
        HStack {
            Text("MP · " + (name.trimmed.isEmpty ? L("editor.placeholder") : name.trimmed) + ".app").foregroundStyle(.secondary)
                .lineLimit(1)
            Spacer()
            Button(L("common.cancel")) { model.panel = nil }.keyboardShortcut(.cancelAction)
            Button(original == nil ? L("common.create") : L("common.save")) {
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
                Text(L("extensions.title", sourceName)).font(.title2.bold())
                Text(L("extensions.target") + target.name).foregroundStyle(.secondary)
            }
        }
        if let source {
            if loading {
                ProgressView().controlSize(.small)
            } else if model.inventoryUnavailable(source) {
                Text(L("extensions.sourceError", source.name))
            } else if items.isEmpty {
                Text(model.inventory(source).isEmpty ? L("extensions.sourceEmpty", source.name) : L("extensions.present"))
            } else {
                if model.inventoryUnavailable(target) {
                    Text(L("extensions.targetError")).foregroundStyle(.secondary)
                }
                HStack {
                    Text(L("extensions.selection", choices.count, items.count)).fontWeight(.medium)
                    Spacer()
                    Button(choices == ids ? L("extensions.deselect") : L("menu.selectAll")) { selected = choices == ids ? [] : ids }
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
                                    Text(item.displayName).lineLimit(1).help(item.displayName)
                                    Spacer()
                                }
                            }.frame(height: 32)
                        }
                    }.padding(.horizontal, 10)
                }.frame(height: min(CGFloat(items.count) * 32, 224)).padding(.vertical, 5).surface()
                Text(L("extensions.notice", target.name, choices.count, target.browser.storeName))
                    .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        } else {
            Text(L("extensions.needsPrimary", target.browser.primarySuggestedName))
        }
        HStack {
            Spacer()
            Button(L("common.cancel")) { model.panel = nil }.keyboardShortcut(.cancelAction)
            Button(L("extensions.continue")) { model.importExtensions(into: target, selected: choices) }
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
