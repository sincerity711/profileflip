import SwiftUI

struct Sidebar: View {
    @EnvironmentObject var model: Manager
    @Environment(\.colorScheme) var scheme
    @ViewBuilder func row(_ id: String, _ name: String, _ symbol: String, _ count: Int? = nil, _ p: Profile? = nil)
        -> some View
    {
        let selected = model.selected == id && model.query.isEmpty
        Button {
            model.go(id)
        } label: {
            HStack(spacing: 9) {
                if let p { Badge(p, 24) } else { Image(systemName: symbol).font(.system(size: 15)).frame(width: 24) }
                Text(name).fontWeight(selected ? .semibold : .regular).lineLimit(1)
                Spacer(minLength: 2)
                if let count { Text(String(count)).foregroundStyle(.secondary).font(.callout) }
                if let p, model.running.contains(p.id) { Circle().fill(.green).frame(width: 7, height: 7) }
            }.padding(.horizontal, 9).frame(height: 37).contentShape(Rectangle())
                .foregroundStyle(selected ? Color.accentColor : Color.primary)
                .background(
                    selected ? Color.accentColor.opacity(0.13) : .clear, in: RoundedRectangle(cornerRadius: 9))
        }.buttonStyle(.plain)
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Image(nsImage: Artwork.brand).resizable().frame(width: 30, height: 30)
                Text("My Profiles").font(.system(size: 17, weight: .bold))
            }.padding(.leading, 6).padding(.top, 18).padding(.bottom, 17)
            row("home", L("profile.all"), "square.grid.2x2", model.profiles.count)
            row("accounts", L("account.index"), "person.2", model.counts)
            Text(L("profile.list")).font(.system(size: 11, weight: .semibold)).tracking(0.7).foregroundStyle(.secondary)
                .padding(.leading, 11).padding(.top, 22).padding(.bottom, 5)
            ScrollView {
                VStack(spacing: 3) { ForEach(model.profiles) { p in row(p.id, p.name, "", nil, p) } }
            }
            Divider().padding(.vertical, 5)
            Button {
                model.scan()
                model.panel = .importing
            } label: {
                Label(L("profile.import"), systemImage: "square.and.arrow.down").frame(maxWidth: .infinity, alignment: .leading)
                    .padding(9)
            }
            Button {
                model.panel = .settings
            } label: {
                Label(L("settings.title"), systemImage: "gearshape").frame(maxWidth: .infinity, alignment: .leading).padding(9)
            }
        }.buttonStyle(.plain).padding(.horizontal, 12).padding(.bottom, 14).frame(width: 202)
            .background(
                LinearGradient(
                    colors: [Color.blue.opacity(0.065), Color.indigo.opacity(0.095)], startPoint: .topLeading,
                    endPoint: .bottomTrailing)
            )
            .background(scheme == .dark ? Color.canvas : .white)
    }
}

struct Home: View {
    @EnvironmentObject var model: Manager
    @FocusState var focused: Bool
    @Environment(\.colorScheme) var scheme
    var q: String { model.query.trimmed }
    var results: [Profile] { model.profiles.filter { $0.matches(q) } }
    func heading(_ name: String, _ subtitle: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(name).font(.system(size: 23, weight: .bold))
            Text(subtitle).foregroundStyle(.secondary)
            Spacer()
        }.padding(.bottom, 3)
    }
    var list: some View {
        let groups = AccountGroup.find(in: model.profiles, query: q)
        return VStack(alignment: .leading, spacing: 12) {
            if groups.isEmpty { Text(L("account.noMatch")).foregroundStyle(.secondary).padding(.vertical, 18) }
            ForEach(groups) { group in
                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        Text(group.entries.first.map { $0.account.unknownIdentity ? $0.account.displayService : $0.account.displayUser } ?? group.id).fontWeight(.semibold).textSelection(
                            .enabled)
                        Spacer()
                        Text(localizedCount("count.profiles", group.owners) + " · " + localizedCount("count.entries", group.entries.count)).font(.caption).foregroundStyle(
                            .secondary)
                    }.padding(.vertical, 12)
                    ForEach(group.entries) { entry in
                        Divider()
                        AccountRow(p: entry.profile, a: entry.account, showOwner: true)
                    }
                }.padding(.horizontal, 16).frame(maxWidth: .infinity, alignment: .leading).surface()
            }
        }
    }
    var toolbar: some View {
        HStack(spacing: 10) {
            HStack {
                Image(systemName: "magnifyingglass")
                TextField(L("search.prompt"), text: $model.query).textFieldStyle(.plain).focused($focused).foregroundStyle(
                    .primary)
                if model.query.isEmpty {
                    Text("⌘ K").font(.callout)
                } else {
                    Button {
                        model.query = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                    }.buttonStyle(.plain)
                }
            }.padding(.horizontal, 11).frame(height: 35).foregroundStyle(.secondary).background(
                .primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 9))
            Button {
                model.panel = .editor(nil)
            } label: {
                Label(L("profile.add"), systemImage: "plus")
            }.buttonStyle(ActionStyle(primary: true)).keyboardShortcut("n")

        }.padding(.top, 15).padding(.bottom, 10)
            .onReceive(NotificationCenter.default.publisher(for: .focusSearch)) { _ in focused = true }
    }
    @ViewBuilder var content: some View {
        if !q.isEmpty {
            heading(L("search.results"), localizedCount("count.profiles", results.count))
            ForEach(results.filter { $0.name.localizedCaseInsensitiveContains(q) }) { p in
                HStack {
                    Badge(p, 34)
                    Button(p.name) { model.go(p.id) }.buttonStyle(.plain)
                    Spacer()
                    OpenButton(p: p)
                }.padding(12).surface()
            }
            list
        } else if model.selected == "accounts" {
            heading(L("account.index"), localizedCount("count.entries", model.counts))
            list
            Text(L("account.privacy")).foregroundStyle(.secondary)
        } else if let p = model.profile(model.selected) {
            Detail(p: p)
        } else {
            heading(L("profile.all"), localizedCount("count.profiles", model.profiles.count) + " · " + L("count.running", model.running.count))
            if model.profiles.isEmpty {
                VStack(spacing: 15) {
                    Image(nsImage: Artwork.brand).resizable().frame(width: 66, height: 66)
                    Text(model.discovered.isEmpty ? L("profile.createFirst") : localizedCount("count.found", model.discovered.count)).font(
                        .title2.bold())
                    Text(L("profile.emptyHelp")).foregroundStyle(.secondary)
                    HStack {
                        Button(L("profile.review")) {
                            model.scan()
                            model.panel = .importing
                        }.buttonStyle(ActionStyle(primary: true))
                        Button(L("profile.new")) { model.panel = .editor(nil) }.buttonStyle(ActionStyle())
                    }
                }.frame(maxWidth: .infinity).padding(.vertical, 47).surface(tint: .blue)
                ForEach(model.discovered) { p in
                    HStack {
                        Badge(p, 34)
                        Text(p.name).fontWeight(.medium)
                        Spacer()
                        Text(L("profile.unmanaged")).foregroundStyle(.secondary)
                    }.padding(.horizontal, 14)
                }
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 300), spacing: 16, alignment: .top)], spacing: 16) {
                    ForEach(model.profiles) { p in Tile(p: p) }
                }
            }
        }
    }
    var body: some View {
        HStack(spacing: 0) {
            Sidebar()
            Divider()
            VStack(spacing: 0) {
                toolbar.padding(.horizontal, 23)
                ScrollView {
                    VStack(alignment: .leading, spacing: 15) { content }
                        .padding(.horizontal, 23).padding(.top, 12).padding(.bottom, 25)
                }.id(q.isEmpty ? model.selected : "search")
            }.background(
                scheme == .dark
                    ? Color(red: 0.124, green: 0.13, blue: 0.15) : Color(red: 0.978, green: 0.983, blue: 0.996))
        }
        .id(model.language).environment(\.locale, model.language.locale)
        .frame(minWidth: 900, minHeight: 590)
        .overlay(alignment: .bottom) {
            if let text = model.notice {
                Text(text).padding(.horizontal, 16).padding(.vertical, 10).background(.regularMaterial, in: Capsule())
                    .shadow(radius: 4).padding(.bottom, 22).allowsHitTesting(false)
            }
        }
        .sheet(item: $model.panel) { panel in
            Panels(panel: panel).environmentObject(model).errors(model, active: true)
        }
        .errors(model, active: model.panel == nil)
    }
}
extension View {
    func errors(_ model: Manager, active: Bool) -> some View {
        alert(
            "My Profiles",
            isPresented: Binding(get: { active && model.error != nil }, set: { if !$0 { model.error = nil } })
        ) {
            Button(L("common.ok")) { model.error = nil }
        } message: {
            Text(model.error ?? "")
        }
    }
}
