import Foundation

public enum QuotaWindowType: String, Codable, Sendable, Equatable {
    case fiveHour
    case weekly
    case other

    public var sortOrder: Int {
        switch self {
        case .fiveHour: return 0
        case .weekly: return 1
        case .other: return 2
        }
    }

    public func shortLabel(rawLabel: String, language: AppLanguage = .korean) -> String {
        switch self {
        case .fiveHour:
            return language == .korean ? "5시간" : "5-Hour"
        case .weekly:
            return language == .korean ? "주간" : "Weekly"
        case .other:
            return rawLabel
        }
    }
}

public struct QuotaEntry: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let groupName: String
    public let limitLabel: String
    public let windowType: QuotaWindowType
    public let remainingPercent: Int
    public let resetAtRaw: String?
    public let resetAtDate: Date?

    public init(
        id: String? = nil,
        groupName: String,
        limitLabel: String,
        windowType: QuotaWindowType,
        remainingPercent: Int,
        resetAtRaw: String?,
        resetAtDate: Date?
    ) {
        self.id = id ?? "\(groupName)::\(limitLabel)"
        self.groupName = groupName
        self.limitLabel = limitLabel
        self.windowType = windowType
        self.remainingPercent = min(max(remainingPercent, 0), 100)
        self.resetAtRaw = resetAtRaw
        self.resetAtDate = resetAtDate
    }
}

public struct QuotaGroup: Codable, Sendable, Equatable, Identifiable {
    public var id: String { name }
    public let name: String
    public let shortCode: String
    public let entries: [QuotaEntry]

    public init(name: String, shortCode: String? = nil, entries: [QuotaEntry]) {
        self.name = name
        self.shortCode = shortCode ?? Self.deriveShortCode(from: name)
        self.entries = entries
    }

    public static func deriveShortCode(from groupName: String) -> String {
        let lower = groupName.lowercased()
        if lower.contains("gemini") {
            return "G"
        }
        if lower.contains("claude") {
            return "C"
        }
        if let first = groupName.trimmingCharacters(in: .whitespacesAndNewlines).first {
            return String(first).uppercased()
        }
        return "?"
    }
}

public struct QuotaSnapshot: Codable, Sendable, Equatable {
    public let fetchedAt: Date
    public let groups: [QuotaGroup]
    public let rawOutput: String

    public init(fetchedAt: Date, groups: [QuotaGroup], rawOutput: String) {
        self.fetchedAt = fetchedAt
        self.groups = groups
        self.rawOutput = rawOutput
    }

    public var menuBarSummary: String {
        let parts: [String] = groups.compactMap { group in
            let primary = group.entries.first(where: { $0.windowType == .fiveHour }) ?? group.entries.first
            guard let entry = primary else { return nil }
            return group.shortCode.isEmpty
                ? "\(entry.remainingPercent)%"
                : "\(group.shortCode)\(entry.remainingPercent)"
        }
        return parts.joined(separator: " ")
    }
}
