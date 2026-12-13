import Foundation

enum AppLanguage: String, CaseIterable, Identifiable {
    case system = "system"
    case english = "en"
    case turkish = "tr"
    case german = "de"
    case spanish = "es"
    case french = "fr"
    case chineseSimplified = "zh-Hans"
    case japanese = "ja"

    var id: String { rawValue }

    var nativeName: String {
        switch self {
        case .system: return L10n.string("settings.language.system", language: .system)
        case .english: return "English"
        case .turkish: return "Türkçe"
        case .german: return "Deutsch"
        case .spanish: return "Español"
        case .french: return "Français"
        case .chineseSimplified: return "简体中文"
        case .japanese: return "日本語"
        }
    }

    var resolvedCode: String {
        if self != .system {
            return rawValue
        }
        let supported = ["en", "tr", "de", "es", "fr", "zh-Hans", "ja"]
        for preferred in Locale.preferredLanguages {
            let lower = preferred.lowercased()
            if lower.hasPrefix("zh") {
                return "zh-Hans"
            }
            for code in supported where code != "zh-Hans" {
                if lower == code || lower.hasPrefix("\(code)-") || lower.hasPrefix("\(code)_") {
                    return code
                }
            }
        }
        return "en"
    }
}

enum L10n {
    private static let resourceBundle: Bundle = {
        let bundleName = "OpenFlowBar_OpenFlowBar.bundle"
        if let resURL = Bundle.main.resourceURL?.appendingPathComponent(bundleName),
           let bundle = Bundle(url: resURL) {
            return bundle
        }
        if let rootURL = Bundle.main.bundleURL.appendingPathComponent(bundleName) as URL?,
           let bundle = Bundle(url: rootURL) {
            return bundle
        }
        return Bundle.module
    }()

    static func bundle(for language: AppLanguage) -> Bundle {
        let code = language.resolvedCode
        for candidate in [code, code.lowercased()] {
            if let path = resourceBundle.path(forResource: candidate, ofType: "lproj"),
               let localized = Bundle(path: path) {
                return localized
            }
        }
        if let enPath = resourceBundle.path(forResource: "en", ofType: "lproj"),
           let enBundle = Bundle(path: enPath) {
            return enBundle
        }
        return resourceBundle
    }

    static func string(_ key: String, language: AppLanguage) -> String {
        let b = bundle(for: language)
        let value = b.localizedString(forKey: key, value: nil, table: nil)
        if value != key {
            return value
        }
        if let enPath = resourceBundle.path(forResource: "en", ofType: "lproj"),
           let enBundle = Bundle(path: enPath) {
            return enBundle.localizedString(forKey: key, value: key, table: nil)
        }
        return key
    }

    static func format(_ key: String, language: AppLanguage, _ args: CVarArg...) -> String {
        let fmt = string(key, language: language)
        return String(format: fmt, arguments: args)
    }
}
