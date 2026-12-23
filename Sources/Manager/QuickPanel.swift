import SwiftUI

struct QuickPanel: View {
    @EnvironmentObject var model: Manager
    let show, create, settings, quit: () -> Void
    let choose: (Profile) -> Void

    var body: some View {
        let active = model.profiles.filter { model.running.contains($0.id) }
        let others = model.profiles.filter { !model.running.contains($0.id) }
        let sections = (active.isEmpty ? 0 : 1) + (others.isEmpty ? 0 : 1)
        let height = CGFloat(model.profiles.count * 44 + sections * 27 + 10)
        VStack(spacing: 0) {
            HStack(spacing: 9) {
                Image(nsImage: Artwork.brand).resizable().frame(width: 25, height: 25)
                Text("My Profiles").font(.system(size: 15, weight: .semibold))
                Spacer()
                Button(action: create) {
                    Label(L("profile.new"), systemImage: "plus")
                }.help(L("profile.new"))
                Button(action: settings) {
                    Label(L("settings.title"), systemImage: "gearshape")
                }.help(L("settings.title"))
            }.labelStyle(.iconOnly).buttonStyle(.accessoryBar).padding(.horizontal, 14).frame(height: 50)
            Divider()
            if model.profiles.isEmpty {
                Button(L("tray.empty"), action: show).buttonStyle(.link).padding(.vertical, 26)
            } else {
                ScrollView {
                    VStack(spacing: 0) {
                        section(L("profile.running"), active)
                        section(L("tray.stopped"), others)
                    }.padding(.horizontal, 7).padding(.vertical, 5)
                }.scrollBounceBehavior(.basedOnSize).frame(height: min(380, height))
            }
            Divider()
            HStack {
                Button(action: show) {
                    Label(L("menu.show"), systemImage: "macwindow")
                }.foregroundStyle(Color.accentColor)
                Spacer()
                Button(L("tray.quit"), action: quit).foregroundStyle(.secondary)
                    .help(L("tray.quitHelp"))
            }.buttonStyle(.accessoryBar).padding(.horizontal, 10).frame(height: 43)
        }.id(model.language).environment(\.locale, model.language.locale).frame(width: 310).fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder private func section(_ title: String, _ profiles: [Profile]) -> some View {
        if !profiles.isEmpty {
            Text("\(title)  \(profiles.count)").font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
                .padding(.leading, 10).frame(maxWidth: .infinity, alignment: .leading).frame(height: 27)
            ForEach(profiles) { p in
                QuickRow(p: p, choose: choose)
            }
        }
    }
}

private struct QuickRow: View {
    @EnvironmentObject var model: Manager
    @MPState private var hovered = false
    let p: Profile
    let choose: (Profile) -> Void

    var body: some View {
        let active = model.running.contains(p.id)
        let issue = model.issues[p.id]
        let action = issue != nil ? L("tray.review") : active ? L("profile.switch") : L("profile.open")
        Button {
            choose(p)
        } label: {
            HStack(spacing: 10) {
                Badge(p, 30)
                Text(p.name).lineLimit(1).truncationMode(.middle).fontWeight(.medium)
                Spacer(minLength: 5)
                if model.busy.contains(p.id) {
                    ProgressView().controlSize(.small)
                } else {
                    HStack(spacing: 5) {
                        if issue != nil {
                            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                        } else if active {
                            Circle().fill(.green).frame(width: 6, height: 6)
                        }
                        Text(action)
                        Image(systemName: "arrow.up.right").font(.system(size: 10, weight: .semibold))
                    }.font(.callout).foregroundStyle(hovered ? Color.accentColor : .secondary).fixedSize()
                }
            }.padding(.horizontal, 10).frame(height: 44)
                .background(Color.accentColor.opacity(hovered ? 0.12 : 0), in: RoundedRectangle(cornerRadius: 8))
                .contentShape(Rectangle())
        }.buttonStyle(.plain).disabled(model.busy.contains(p.id))
            .onHover { hovered = $0 }.help(issue ?? (action + " " + p.name))
            .accessibilityLabel(action + " " + p.name)
    }
}
