import Foundation

public enum RefreshTrigger: Sendable {
    case shortcut
    case manual
    case menuClick
}

public enum RefreshDecision: Sendable, Equatable {
    case fetch
    case useCache(remainingCooldown: TimeInterval)
    case alreadyInFlight
    case cacheOnly
}

public struct UsagePolicy: Sendable {
    public let shortcutCooldown: TimeInterval
    public let manualCooldown: TimeInterval

    public init(shortcutCooldown: TimeInterval = 60, manualCooldown: TimeInterval = 15) {
        self.shortcutCooldown = shortcutCooldown
        self.manualCooldown = manualCooldown
    }

    public func decide(
        trigger: RefreshTrigger,
        isInFlight: Bool,
        lastFetchedAt: Date?,
        now: Date = Date()
    ) -> RefreshDecision {
        if isInFlight {
            return .alreadyInFlight
        }

        switch trigger {
        case .menuClick:
            return .cacheOnly
        case .shortcut:
            return evaluateCooldown(limit: shortcutCooldown, lastFetchedAt: lastFetchedAt, now: now)
        case .manual:
            return evaluateCooldown(limit: manualCooldown, lastFetchedAt: lastFetchedAt, now: now)
        }
    }

    private func evaluateCooldown(
        limit: TimeInterval,
        lastFetchedAt: Date?,
        now: Date
    ) -> RefreshDecision {
        guard let lastFetchedAt else {
            return .fetch
        }
        let elapsed = max(0, now.timeIntervalSince(lastFetchedAt))
        if elapsed < limit {
            return .useCache(remainingCooldown: limit - elapsed)
        }
        return .fetch
    }
}

public final class QuotaCacheStore: Sendable {
    public let fileURL: URL

    public init(fileURL: URL = QuotaCacheStore.defaultFileURL()) {
        self.fileURL = fileURL
    }

    public convenience init(provider: UsageProvider) {
        self.init(fileURL: Self.defaultFileURL(for: provider))
    }

    public static func defaultFileURL(for provider: UsageProvider = .antigravity) -> URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support", isDirectory: true)
        let filename: String
        switch provider {
        case .antigravity: filename = "last-usage.json"
        case .codex: filename = "last-codex-usage.json"
        }
        return appSupport
            .appendingPathComponent("AgyUsage", isDirectory: true)
            .appendingPathComponent(filename, isDirectory: false)
    }

    public func load() -> QuotaSnapshot? {
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            return nil
        }
        do {
            let data = try Data(contentsOf: fileURL)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            return try decoder.decode(QuotaSnapshot.self, from: data)
        } catch {
            return nil
        }
    }

    public func save(_ snapshot: QuotaSnapshot) throws {
        let directory = fileURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(snapshot)
        try data.write(to: fileURL, options: .atomic)
    }
}
