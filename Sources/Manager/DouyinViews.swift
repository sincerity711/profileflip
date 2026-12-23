import SwiftUI

struct DouyinOpen: View {
    @EnvironmentObject var model: Manager
    let profile: Profile, account: Account
    var body: some View {
        Menu {
            Text(account.user)
            if let handle = account.douyinHandle, !handle.isEmpty {
                Text("抖音号：" + handle)
            }
            ForEach(DouyinDestination.allCases, id: \.self) { dest in
                if let url = dest.url(secUID: account.douyinSecUID) {
                    Button(dest.rawValue) { model.open(profile, site: url) }
                }
            }
            Divider()
            Button("标注昵称或抖音号…") { model.panel = .douyinLabel(profile, account) }
        } label: {
            Label("打开抖音", systemImage: "arrow.up.right")
        }
        .fixedSize().disabled(model.busy.contains(profile.id))
        .help("在「\(profile.name)」中打开抖音相关页面。")
    }
}
