import Foundation

/// Language of the menu. English unless the user picks another one.
enum Language: String, CaseIterable {
    case english = "en"
    case russian = "ru"

    private static let key = "language"

    static var current: Language {
        get { UserDefaults.standard.string(forKey: key).flatMap(Language.init) ?? .english }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: key) }
    }

    /// The language's own name, so it can be found whatever the current language is.
    var nativeName: String {
        switch self {
        case .english: return "English"
        case .russian: return "Русский"
        }
    }
}
