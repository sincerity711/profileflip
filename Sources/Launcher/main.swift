import AppKit

func fail(_ text: String) -> Never {
    let alert = NSAlert()
    alert.messageText = "My Profiles"
    alert.informativeText = text
    alert.runModal()
    exit(1)
}
#if FIXTURE
    let managerID = "local.myprofiles.fixture"
#else
    let managerID = "local.myprofiles.manager"
#endif
guard let manager = Bundle.main.object(forInfoDictionaryKey: "ManagerPath") as? String,
    let request = Bundle.main.url(forResource: "Open", withExtension: "myprofile"),
    Bundle(path: manager)?.bundleIdentifier == managerID
else {
    let preference = UserDefaults(suiteName: managerID)?.string(forKey: "interfaceLanguage")
    let chinese = preference == "zh-Hans" || (preference != "en" && Locale.preferredLanguages.first?.hasPrefix("zh") == true)
    fail(chinese ? "找不到管理器。请打开 My Profiles，重新生成快捷方式。"
        : "Can’t find My Profiles. Open My Profiles and recreate the shortcut.")
}
let config = NSWorkspace.OpenConfiguration()
// Bring the manager forward so it can hand activation to the verified Chrome PID.
config.activates = true
NSWorkspace.shared.open([request], withApplicationAt: URL(fileURLWithPath: manager), configuration: config) {
    _, error in
    if let error { fail(error.localizedDescription) }
    exit(0)
}
RunLoop.main.run()
