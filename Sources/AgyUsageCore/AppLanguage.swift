import Foundation

public enum AppLanguage: String, CaseIterable, Codable, Sendable, Equatable {
    case korean = "ko"
    case english = "en"

    public var displayName: String {
        switch self {
        case .korean: return "한국어"
        case .english: return "English"
        }
    }

    public static func systemDefault(preferredLanguages: [String] = Locale.preferredLanguages) -> AppLanguage {
        guard let first = preferredLanguages.first?.lowercased() else {
            return .english
        }
        return first.hasPrefix("ko") ? .korean : .english
    }
}
