import Foundation

enum AppLanguage: String, CaseIterable {
    case system, english = "en", chinese = "zh-Hans"
    static let preference = "interfaceLanguage"

    static var current: AppLanguage {
        AppLanguage(rawValue: UserDefaults.standard.string(forKey: preference) ?? "") ?? .system
    }
    var resolved: AppLanguage {
        guard self == .system else { return self }
        return Bundle.main.preferredLocalizations.first?.hasPrefix("zh") == true ? .chinese : .english
    }
    var locale: Locale {
        self == .system ? .autoupdatingCurrent : Locale(identifier: rawValue)
    }
    var title: String {
        switch self {
        case .system: return L("settings.system")
        case .english: return "English"
        case .chinese: return "简体中文"
        }
    }

    private static let bundles: [AppLanguage: Bundle] = {
        var result = [AppLanguage: Bundle]()
        for language in [AppLanguage.english, .chinese] {
            #if CHECKS && !FIXTURE
            let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("Resources")
            #else
            let root = Bundle.main.resourceURL!
            #endif
            result[language] = Bundle(url: root.appendingPathComponent(language.rawValue + ".lproj"))
        }
        return result
    }()

    func string(_ key: String) -> String {
        let bundle = Self.bundles[resolved] ?? Bundle.main
        return bundle.localizedString(forKey: key, value: nil, table: nil)
    }
}

// All interpolated values are objects, never format strings (including user-chosen names).
func L(_ key: String, _ arguments: Any...) -> String {
    let format = AppLanguage.current.string(key)
    guard !arguments.isEmpty else { return format }
    return String(format: format, arguments: arguments.map { String(describing: $0) })
}

func localizedCount(_ key: String, _ count: Int) -> String {
    L(count == 1 ? key + ".one" : key, count)
}

extension Date {
    var displayTime: String {
        formatted(Date.FormatStyle(date: .numeric, time: .shortened).locale(AppLanguage.current.locale))
    }
}
