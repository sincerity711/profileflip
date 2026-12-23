import SwiftUI

struct GoogleOpen: View {
    @EnvironmentObject var model: Manager
    let profile: Profile, account: Account
    var body: some View {
        Menu {
            Text(account.user)
            ForEach(GoogleDestination.allCases, id: \.self) { dest in
                if let url = dest.url(for: account.user.trimmed) {
                    Button(dest.rawValue) { model.open(profile, site: url) }
                }
            }
            Divider()
            Button("Google 账户选择页") { model.open(profile, site: GoogleIdentity.chooser) }
            if !account.address.trimmed.isEmpty, let url = account.site {
                Button("打开网站") { model.open(profile, site: url) }
            }
        } label: {
            Label("以此账户打开", systemImage: "arrow.up.right")
        }
        .fixedSize().disabled(model.busy.contains(profile.id)).help("使用邮箱定位 Google 账户，若会话已过期，请先核对页面右上角邮箱。")
    }
}
