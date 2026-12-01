import Foundation

public enum MenuBarDisplayMode: String, CaseIterable, Codable, Sendable, Equatable {
    case items
    case lowest
    case iconOnly
}

public enum MenuBarBaseColorPreset: String, CaseIterable, Codable, Sendable, Equatable {
    case system
    case highContrast
    case emerald
    case cyan
}

public enum QuotaHighlightLevel: String, Codable, Sendable, Equatable {
    case normal
    case warning
    case danger

    public var severity: Int {
        switch self {
        case .normal: return 0
        case .warning: return 1
        case .danger: return 2
        }
    }

    public static func level(for percent: Int) -> QuotaHighlightLevel {
        if percent <= 20 {
            return .danger
        }
        if percent <= 50 {
            return .warning
        }
        return .normal
    }
}

public struct AntigravityMenuBarConfig: Codable, Sendable, Equatable {
    public var mode: MenuBarDisplayMode
    public var showGemini: Bool
    public var showClaude: Bool
    public var showPercentSign: Bool

    public init(
        mode: MenuBarDisplayMode = .items,
        showGemini: Bool = true,
        showClaude: Bool = true,
        showPercentSign: Bool = false
    ) {
        self.mode = mode
        self.showGemini = showGemini
        self.showClaude = showClaude
        self.showPercentSign = showPercentSign
    }
}

public struct CodexMenuBarConfig: Codable, Sendable, Equatable {
    public var mode: MenuBarDisplayMode
    public var showFiveHour: Bool
    public var showWeekly: Bool
    public var showPercentSign: Bool

    public init(
        mode: MenuBarDisplayMode = .items,
        showFiveHour: Bool = true,
        showWeekly: Bool = true,
        showPercentSign: Bool = false
    ) {
        self.mode = mode
        self.showFiveHour = showFiveHour
        self.showWeekly = showWeekly
        self.showPercentSign = showPercentSign
    }
}

public struct MenuBarCustomization: Codable, Sendable, Equatable {
    public var antigravity: AntigravityMenuBarConfig
    public var codex: CodexMenuBarConfig
    public var baseColorPreset: MenuBarBaseColorPreset
    public var highlightWarningEnabled: Bool

    private enum CodingKeys: String, CodingKey {
        case antigravity
        case codex
        case baseColorPreset
        case highlightWarningEnabled
    }

    public init(
        antigravity: AntigravityMenuBarConfig = AntigravityMenuBarConfig(),
        codex: CodexMenuBarConfig = CodexMenuBarConfig(),
        baseColorPreset: MenuBarBaseColorPreset = .system,
        highlightWarningEnabled: Bool = false
    ) {
        self.antigravity = antigravity
        self.codex = codex
        self.baseColorPreset = baseColorPreset
        self.highlightWarningEnabled = highlightWarningEnabled
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.antigravity = try container.decodeIfPresent(AntigravityMenuBarConfig.self, forKey: .antigravity)
            ?? AntigravityMenuBarConfig()
        self.codex = try container.decodeIfPresent(CodexMenuBarConfig.self, forKey: .codex)
            ?? CodexMenuBarConfig()
        self.baseColorPreset = try container.decodeIfPresent(MenuBarBaseColorPreset.self, forKey: .baseColorPreset)
            ?? .system
        self.highlightWarningEnabled = try container.decodeIfPresent(Bool.self, forKey: .highlightWarningEnabled)
            ?? false
    }

    public func displayMode(for provider: UsageProvider) -> MenuBarDisplayMode {
        switch provider {
        case .antigravity: return antigravity.mode
        case .codex: return codex.mode
        }
    }

    public mutating func setDisplayMode(_ mode: MenuBarDisplayMode, for provider: UsageProvider) {
        switch provider {
        case .antigravity: antigravity.mode = mode
        case .codex: codex.mode = mode
        }
    }

    public func showPercentSign(for provider: UsageProvider) -> Bool {
        switch provider {
        case .antigravity: return antigravity.showPercentSign
        case .codex: return codex.showPercentSign
        }
    }

    public mutating func setShowPercentSign(_ show: Bool, for provider: UsageProvider) {
        switch provider {
        case .antigravity: antigravity.showPercentSign = show
        case .codex: codex.showPercentSign = show
        }
    }
}

public struct MenuBarSegment: Sendable, Equatable {
    public let text: String
    public let remainingPercent: Int
    public let highlightLevel: QuotaHighlightLevel

    public init(text: String, remainingPercent: Int, highlightLevel: QuotaHighlightLevel) {
        self.text = text
        self.remainingPercent = remainingPercent
        self.highlightLevel = highlightLevel
    }
}

public struct MenuBarPresentation: Sendable, Equatable {
    public let segments: [MenuBarSegment]
    public let fallbackText: String?
    public let isIconOnly: Bool
    public let isLoadingSuffix: Bool
    public let iconHighlightLevel: QuotaHighlightLevel
    public let baseColorPreset: MenuBarBaseColorPreset

    public init(
        segments: [MenuBarSegment],
        fallbackText: String?,
        isIconOnly: Bool,
        isLoadingSuffix: Bool,
        iconHighlightLevel: QuotaHighlightLevel,
        baseColorPreset: MenuBarBaseColorPreset = .system
    ) {
        self.segments = segments
        self.fallbackText = fallbackText
        self.isIconOnly = isIconOnly
        self.isLoadingSuffix = isLoadingSuffix
        self.iconHighlightLevel = iconHighlightLevel
        self.baseColorPreset = baseColorPreset
    }

    public var plainTitle: String {
        guard !isIconOnly else { return "" }
        let base: String
        if !segments.isEmpty {
            base = segments.map(\.text).joined(separator: " ")
        } else {
            base = fallbackText ?? ""
        }
        guard !base.isEmpty else { return "" }
        return isLoadingSuffix ? "\(base) …" : base
    }

    public var hasHighlightedSegment: Bool {
        segments.contains { $0.highlightLevel != .normal }
    }
}

public enum MenuBarFormatter {
    private struct MetricItem {
        let label: String
        let percent: Int
        let useSpaceWithPercent: Bool
    }

    public static func build(
        provider: UsageProvider,
        snapshot: QuotaSnapshot?,
        isLoading: Bool,
        loadingLabel: String,
        customization: MenuBarCustomization
    ) -> MenuBarPresentation {
        let mode = customization.displayMode(for: provider)
        let baseColorPreset = customization.baseColorPreset

        guard let snapshot else {
            if isLoading && mode != .iconOnly {
                return MenuBarPresentation(
                    segments: [],
                    fallbackText: loadingLabel,
                    isIconOnly: false,
                    isLoadingSuffix: false,
                    iconHighlightLevel: .normal,
                    baseColorPreset: baseColorPreset
                )
            }
            if mode == .iconOnly {
                return MenuBarPresentation(
                    segments: [],
                    fallbackText: nil,
                    isIconOnly: true,
                    isLoadingSuffix: false,
                    iconHighlightLevel: .normal,
                    baseColorPreset: baseColorPreset
                )
            }
            return MenuBarPresentation(
                segments: [],
                fallbackText: provider.fallbackMenuBarLabel,
                isIconOnly: false,
                isLoadingSuffix: false,
                iconHighlightLevel: .normal,
                baseColorPreset: baseColorPreset
            )
        }

        let metrics = extractMetrics(provider: provider, snapshot: snapshot, customization: customization)

        let worstLevel: QuotaHighlightLevel
        if customization.highlightWarningEnabled {
            worstLevel = metrics
                .map { QuotaHighlightLevel.level(for: $0.percent) }
                .max(by: { $0.severity < $1.severity }) ?? .normal
        } else {
            worstLevel = .normal
        }

        if mode == .iconOnly || metrics.isEmpty {
            return MenuBarPresentation(
                segments: [],
                fallbackText: nil,
                isIconOnly: true,
                isLoadingSuffix: false,
                iconHighlightLevel: worstLevel,
                baseColorPreset: baseColorPreset
            )
        }

        let chosen: [MetricItem]
        switch mode {
        case .items:
            chosen = metrics
        case .lowest:
            if let lowest = metrics.min(by: { $0.percent < $1.percent }) {
                chosen = [lowest]
            } else {
                chosen = []
            }
        case .iconOnly:
            chosen = []
        }

        let showPercent = customization.showPercentSign(for: provider)
        let segments = chosen.map { item in
            let text: String
            if showPercent {
                text = item.useSpaceWithPercent ? "\(item.label) \(item.percent)%" : "\(item.label)\(item.percent)%"
            } else {
                text = item.useSpaceWithPercent ? "\(item.label):\(item.percent)" : "\(item.label)\(item.percent)"
            }
            let level: QuotaHighlightLevel = customization.highlightWarningEnabled
                ? QuotaHighlightLevel.level(for: item.percent)
                : .normal
            return MenuBarSegment(text: text, remainingPercent: item.percent, highlightLevel: level)
        }

        return MenuBarPresentation(
            segments: segments,
            fallbackText: nil,
            isIconOnly: false,
            isLoadingSuffix: isLoading,
            iconHighlightLevel: worstLevel,
            baseColorPreset: baseColorPreset
        )
    }

    private static func extractMetrics(
        provider: UsageProvider,
        snapshot: QuotaSnapshot,
        customization: MenuBarCustomization
    ) -> [MetricItem] {
        switch provider {
        case .antigravity:
            let cfg = customization.antigravity
            return snapshot.groups.compactMap { group in
                let code = group.shortCode
                if code == "G", !cfg.showGemini { return nil }
                if code == "C", !cfg.showClaude { return nil }
                let primary = group.entries.first(where: { $0.windowType == .fiveHour }) ?? group.entries.first
                guard let entry = primary else { return nil }
                return MetricItem(label: code, percent: entry.remainingPercent, useSpaceWithPercent: false)
            }
        case .codex:
            let cfg = customization.codex
            let entries = snapshot.groups.flatMap(\.entries)
            var result: [MetricItem] = []
            if cfg.showFiveHour, let fiveHour = entries.first(where: { $0.windowType == .fiveHour }) {
                result.append(MetricItem(label: "5h", percent: fiveHour.remainingPercent, useSpaceWithPercent: true))
            }
            if cfg.showWeekly, let weekly = entries.first(where: { $0.windowType == .weekly }) {
                result.append(MetricItem(label: "w", percent: weekly.remainingPercent, useSpaceWithPercent: true))
            }
            return result
        }
    }
}
