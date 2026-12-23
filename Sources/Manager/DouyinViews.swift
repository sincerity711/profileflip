import SwiftUI

struct DouyinOpen: View {
    @EnvironmentObject var model: Manager
    let profile: Profile, account: Account
    var body: some View {
        Menu {
            Text(account.displayUser)
            if let handle = account.douyinHandle, !handle.isEmpty {
                Text(L("douyin.id") + handle)
            }
            ForEach(DouyinDestination.allCases, id: \.self) { dest in
                if let url = dest.url(secUID: account.douyinSecUID) {
                    Button(L(dest.rawValue)) { model.open(profile, site: url) }
                }
            }
        } label: {
            Label(L("douyin.open"), systemImage: "arrow.up.right")
        }
        .fixedSize().disabled(model.busy.contains(profile.id))
        .help(L("douyin.help", profile.name))
    }
}
