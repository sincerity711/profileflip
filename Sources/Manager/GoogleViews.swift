import SwiftUI

struct GoogleOpen: View {
    @EnvironmentObject var model: Manager
    let profile: Profile, account: Account
    var body: some View {
        Menu {
            Text(account.user)
            ForEach(GoogleDestination.allCases, id: \.self) { dest in
                if let url = dest.url(for: account.user.trimmed) {
                    Button(dest.title) { model.open(profile, site: url) }
                }
            }
            Divider()
            Button(L("google.chooser")) { model.open(profile, site: GoogleIdentity.chooser) }
            if !account.address.trimmed.isEmpty, let url = account.site {
                Button(L("profile.openSite")) { model.open(profile, site: url) }
            }
        } label: {
            Label(L("google.open"), systemImage: "arrow.up.right")
        }
        .fixedSize().disabled(model.busy.contains(profile.id)).help(L("google.help"))
    }
}
