import Foundation

public enum UsageProvider: String, CaseIterable, Codable, Sendable, Equatable, Identifiable {
    case antigravity
    case codex

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .antigravity: return "Antigravity"
        case .codex: return "Codex"
        }
    }

    public var headerTitle: String {
        switch self {
        case .antigravity: return "Antigravity Usage"
        case .codex: return "Codex Usage"
        }
    }

    public var fallbackMenuBarLabel: String {
        switch self {
        case .antigravity: return "agy"
        case .codex: return "cdx"
        }
    }

    public var cliCommandLabel: String {
        switch self {
        case .antigravity: return "agy /usage"
        case .codex: return "codex rateLimits"
        }
    }
}
