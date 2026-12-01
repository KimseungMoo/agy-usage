import AgyUsageCore
import Foundation

enum LaunchAgentError: LocalizedError {
    case executableMissing(String)
    case launchctlFailed(code: Int32, stderr: String)

    var errorDescription: String? {
        localizedMessage(for: .systemDefault())
    }

    func localizedMessage(for language: AppLanguage) -> String {
        switch language {
        case .korean:
            switch self {
            case .executableMissing(let path):
                return "앱 실행 파일을 찾을 수 없습니다 (\(path))"
            case .launchctlFailed(let code, let stderr):
                let detail = stderr.isEmpty ? "" : " (\(stderr))"
                return "launchctl 실행 실패 (코드 \(code))\(detail)"
            }
        case .english:
            switch self {
            case .executableMissing(let path):
                return "App executable not found (\(path))"
            case .launchctlFailed(let code, let stderr):
                let detail = stderr.isEmpty ? "" : " (\(stderr))"
                return "launchctl failed (code \(code))\(detail)"
            }
        }
    }
}

struct LaunchAgentManager: Sendable {
    static let label = "io.github.kimseungmoo.agy-usage"

    private var fileManager: FileManager { .default }

    var plistURL: URL {
        fileManager.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/LaunchAgents", isDirectory: true)
            .appendingPathComponent("\(Self.label).plist", isDirectory: false)
    }

    func executablePath() -> String {
        let bundlePath = Bundle.main.bundlePath
        if bundlePath.hasSuffix(".app"),
           let exePath = Bundle.main.executablePath,
           bundlePath.hasPrefix("/Applications/") || bundlePath.hasPrefix(fileManager.homeDirectoryForCurrentUser.appendingPathComponent("Applications").path)
        {
            return exePath
        }
        return "/Applications/AgyUsage.app/Contents/MacOS/AgyUsage"
    }

    func isEnabled() -> Bool {
        fileManager.fileExists(atPath: plistURL.path)
    }

    func setEnabled(_ enabled: Bool) throws {
        let uid = getuid()
        let domainTarget = "gui/\(uid)/\(Self.label)"

        if enabled {
            let exePath = executablePath()
            guard fileManager.isExecutableFile(atPath: exePath) else {
                throw LaunchAgentError.executableMissing(exePath)
            }

            let launchAgentsDir = plistURL.deletingLastPathComponent()
            try fileManager.createDirectory(at: launchAgentsDir, withIntermediateDirectories: true)

            let plistContent = Self.renderPlist(executablePath: exePath)
            try plistContent.write(to: plistURL, atomically: true, encoding: .utf8)

            try runLaunchctl(arguments: ["enable", domainTarget])
        } else {
            if fileManager.fileExists(atPath: plistURL.path) {
                try fileManager.removeItem(at: plistURL)
            }
            // Disable future auto-launch without calling `bootout`, so the currently open app stays alive.
            try? runLaunchctl(arguments: ["disable", domainTarget])
        }
    }

    static func renderPlist(executablePath: String) -> String {
        let escapedExecutable = xmlEscape(executablePath)
        return """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0">
        <dict>
            <key>Label</key>
            <string>\(label)</string>
            <key>AssociatedBundleIdentifiers</key>
            <array>
                <string>\(label)</string>
            </array>
            <key>ProgramArguments</key>
            <array>
                <string>\(escapedExecutable)</string>
            </array>
            <key>LimitLoadToSessionType</key>
            <string>Aqua</string>
            <key>RunAtLoad</key>
            <true/>
            <key>KeepAlive</key>
            <false/>
        </dict>
        </plist>
        """
    }

    private static func xmlEscape(_ value: String) -> String {
        value
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&apos;")
    }

    private func runLaunchctl(arguments: [String]) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/launchctl")
        process.arguments = arguments

        let stderrPipe = Pipe()
        process.standardOutput = FileHandle.nullDevice
        process.standardError = stderrPipe

        try process.run()
        let stderrData = stderrPipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()

        if process.terminationStatus != 0 {
            let stderrText = String(data: stderrData, encoding: .utf8)?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            throw LaunchAgentError.launchctlFailed(code: process.terminationStatus, stderr: stderrText)
        }
    }
}
