import Foundation

public enum UsageParser {
    private static let csiPattern = #"\u{001B}\[[0-9;?]*[ -/]*[@-~]"#
    private static let oscPattern = #"\u{001B}\][^\u{0007}\u{001B}]*(?:\u{0007}|\u{001B}\\)"#
    private static let singleEscPattern = #"\u{001B}[@-Z\\\-_]"#

    private static let primaryRowPattern = #"^(.+?)(?:\t+|\s{2,})(.+?)\s+(\d{1,3})%(?:\s+(.+))?$"#
    private static let fallbackRowPattern =
        #"^(.+?)\s+((?:Weekly|Five\s*Hour|5\s*Hour|Daily|Monthly|Hourly)[^%]*?)\s+(\d{1,3})%(?:\s+(.+))?$"#

    private static let tzAbbreviations: [String: String] = [
        "KST": "Asia/Seoul",
        "JST": "Asia/Tokyo",
        "UTC": "UTC",
        "GMT": "GMT",
        "PST": "PST",
        "PDT": "PDT",
        "EST": "EST",
        "EDT": "EDT",
        "CST": "CST",
        "CDT": "CDT",
    ]

    public static func stripANSI(_ text: String) -> String {
        var cleaned = text.replacingOccurrences(of: "\r\n", with: "\n")
        for pattern in [oscPattern, csiPattern, singleEscPattern] {
            cleaned = cleaned.replacingOccurrences(of: pattern, with: "", options: .regularExpression)
        }
        let lines = cleaned.components(separatedBy: "\n").map { line -> String in
            guard line.contains("\r") else { return line }
            let segments = line.components(separatedBy: "\r")
            // Spinner frames end with \r before the final output line; keep the last non-empty segment.
            if let lastNonEmpty = segments.reversed().first(where: { !$0.trimmingCharacters(in: .whitespaces).isEmpty }) {
                return lastNonEmpty
            }
            return segments.last ?? ""
        }
        return lines.joined(separator: "\n")
    }

    public static func parse(_ raw: String, fetchedAt: Date = Date()) -> QuotaSnapshot {
        let cleaned = stripANSI(raw).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else {
            return QuotaSnapshot(fetchedAt: fetchedAt, groups: [], rawOutput: "")
        }

        let primaryRegex = try? NSRegularExpression(pattern: primaryRowPattern)
        let fallbackRegex = try? NSRegularExpression(
            pattern: fallbackRowPattern,
            options: [.caseInsensitive]
        )

        var groupOrder: [String] = []
        var entriesByGroup: [String: [QuotaEntry]] = [:]

        for rawLine in cleaned.components(separatedBy: "\n") {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            if line.isEmpty || line.caseInsensitiveCompare("Quota:") == .orderedSame {
                continue
            }

            guard let matched = matchRow(line: line, primary: primaryRegex, fallback: fallbackRegex) else {
                continue
            }

            let windowType = classifyWindowType(matched.limitLabel)
            let resetDate = parseResetDate(matched.resetRaw)
            let entry = QuotaEntry(
                groupName: matched.groupName,
                limitLabel: matched.limitLabel,
                windowType: windowType,
                remainingPercent: matched.percent,
                resetAtRaw: matched.resetRaw,
                resetAtDate: resetDate
            )

            if entriesByGroup[matched.groupName] == nil {
                groupOrder.append(matched.groupName)
                entriesByGroup[matched.groupName] = []
            }
            entriesByGroup[matched.groupName]?.append(entry)
        }

        let groups: [QuotaGroup] = groupOrder.compactMap { groupName in
            guard let entries = entriesByGroup[groupName], !entries.isEmpty else { return nil }
            let sorted = entries.sorted { lhs, rhs in
                if lhs.windowType.sortOrder != rhs.windowType.sortOrder {
                    return lhs.windowType.sortOrder < rhs.windowType.sortOrder
                }
                return lhs.limitLabel < rhs.limitLabel
            }
            return QuotaGroup(name: groupName, entries: sorted)
        }

        return QuotaSnapshot(fetchedAt: fetchedAt, groups: groups, rawOutput: cleaned)
    }

    public static func classifyWindowType(_ limitLabel: String) -> QuotaWindowType {
        let lower = limitLabel.lowercased()
        if lower.contains("five hour") || lower.contains("5 hour") || lower.contains("5-hour") || lower.contains("5h") {
            return .fiveHour
        }
        if lower.contains("weekly") || lower.contains("7 day") || lower.contains("7d") {
            return .weekly
        }
        return .other
    }

    public static func parseResetDate(_ raw: String?) -> Date? {
        guard let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return nil
        }

        let isoFractional = ISO8601DateFormatter()
        isoFractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = isoFractional.date(from: raw) {
            return date
        }

        let isoStandard = ISO8601DateFormatter()
        isoStandard.formatOptions = [.withInternetDateTime]
        if let date = isoStandard.date(from: raw) {
            return date
        }

        let parts = raw.split(separator: " ", omittingEmptySubsequences: true)
        if parts.count >= 3 {
            let tzToken = String(parts[2]).uppercased()
            let dateTimePart = "\(parts[0]) \(parts[1])"
            if let tzId = tzAbbreviations[tzToken],
               let tz = TimeZone(identifier: tzId) ?? TimeZone(abbreviation: tzId)
            {
                let formatter = makeDateFormatter(format: "yyyy-MM-dd HH:mm", timeZone: tz)
                if let date = formatter.date(from: dateTimePart) {
                    return date
                }
            }
        }

        let zonedFormatter = makeDateFormatter(format: "yyyy-MM-dd HH:mm zzz", timeZone: .current)
        if let date = zonedFormatter.date(from: raw) {
            return date
        }

        let localFormatter = makeDateFormatter(format: "yyyy-MM-dd HH:mm", timeZone: .current)
        return localFormatter.date(from: raw)
    }

    public static func formatResetDescription(
        entry: QuotaEntry,
        now: Date = Date(),
        language: AppLanguage = .korean
    ) -> String? {
        guard let date = entry.resetAtDate else {
            if let raw = entry.resetAtRaw, !raw.isEmpty {
                return language == .korean ? "리셋 \(raw)" : "Resets \(raw)"
            }
            return nil
        }

        let formatter = makeDateFormatter(format: "MM/dd HH:mm", timeZone: .current)
        let formatted = formatter.string(from: date)
        let remaining = Int(date.timeIntervalSince(now))

        if remaining <= 0 {
            return language == .korean ? "리셋 \(formatted) · 곧 리셋" : "Resets \(formatted) · soon"
        }

        let totalMinutes = remaining / 60
        let days = totalMinutes / (24 * 60)
        let hours = (totalMinutes % (24 * 60)) / 60
        let minutes = totalMinutes % 60

        let countdown: String
        switch language {
        case .korean:
            if days > 0 {
                countdown = hours > 0 ? "\(days)일 \(hours)시간 후" : "\(days)일 후"
            } else if hours > 0 {
                countdown = minutes > 0 ? "\(hours)시간 \(minutes)분 후" : "\(hours)시간 후"
            } else {
                countdown = "\(max(1, minutes))분 후"
            }
            return "리셋 \(formatted) · \(countdown)"
        case .english:
            if days > 0 {
                countdown = hours > 0 ? "in \(days)d \(hours)h" : "in \(days)d"
            } else if hours > 0 {
                countdown = minutes > 0 ? "in \(hours)h \(minutes)m" : "in \(hours)h"
            } else {
                countdown = "in \(max(1, minutes))m"
            }
            return "Resets \(formatted) · \(countdown)"
        }
    }

    public static func formatRelativeAge(
        since date: Date,
        now: Date = Date(),
        language: AppLanguage = .korean
    ) -> String {
        let elapsed = max(0, Int(now.timeIntervalSince(date)))
        if elapsed < 60 {
            return language == .korean ? "방금 확인" : "Just now"
        }
        let minutes = elapsed / 60
        if minutes < 60 {
            return language == .korean ? "\(minutes)분 전 확인" : "\(minutes)m ago"
        }
        let hours = minutes / 60
        if hours < 24 {
            return language == .korean ? "\(hours)시간 전 확인" : "\(hours)h ago"
        }
        let days = hours / 24
        return language == .korean ? "\(days)일 전 확인" : "\(days)d ago"
    }

    private struct MatchedRow {
        let groupName: String
        let limitLabel: String
        let percent: Int
        let resetRaw: String?
    }

    private static func matchRow(
        line: String,
        primary: NSRegularExpression?,
        fallback: NSRegularExpression?
    ) -> MatchedRow? {
        let nsLine = line as NSString
        let fullRange = NSRange(location: 0, length: nsLine.length)

        let match = primary?.firstMatch(in: line, range: fullRange)
            ?? fallback?.firstMatch(in: line, range: fullRange)
        guard let match, match.numberOfRanges >= 4 else { return nil }

        let groupName = substring(nsLine, match.range(at: 1))
        let limitLabel = substring(nsLine, match.range(at: 2))
        let percentStr = substring(nsLine, match.range(at: 3))
        let resetRaw = match.numberOfRanges > 4 && match.range(at: 4).location != NSNotFound
            ? substring(nsLine, match.range(at: 4))
            : nil

        guard !groupName.isEmpty, !limitLabel.isEmpty, let percent = Int(percentStr) else {
            return nil
        }

        return MatchedRow(
            groupName: groupName,
            limitLabel: limitLabel,
            percent: percent,
            resetRaw: resetRaw?.isEmpty == true ? nil : resetRaw
        )
    }

    private static func substring(_ string: NSString, _ range: NSRange) -> String {
        guard range.location != NSNotFound else { return "" }
        return string.substring(with: range).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func makeDateFormatter(format: String, timeZone: TimeZone) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = timeZone
        formatter.dateFormat = format
        return formatter
    }
}
