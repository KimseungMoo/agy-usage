import Foundation

public enum CodexRunnerError: LocalizedError, Sendable, Equatable {
    case binaryNotFound
    case timedOut(seconds: Int)
    case authenticationRequired(detail: String)
    case nonZeroExit(code: Int32, stderr: String)
    case invalidResponse(String)
    case launchFailed(String)

    public var failureKind: UsageFailureKind {
        switch self {
        case .authenticationRequired:
            return .authenticationRequired
        case .binaryNotFound:
            return .cliNotFound
        case .timedOut:
            return .timedOut
        case .nonZeroExit, .invalidResponse, .launchFailed:
            return .commandFailed
        }
    }

    public var technicalDetail: String? {
        switch self {
        case .authenticationRequired(let detail), .invalidResponse(let detail), .launchFailed(let detail):
            return detail.isEmpty ? nil : detail
        case .nonZeroExit(let code, let stderr):
            return stderr.isEmpty ? "exit code \(code)" : stderr
        case .binaryNotFound, .timedOut:
            return nil
        }
    }

    public var errorDescription: String? {
        localizedMessage(for: .systemDefault())
    }

    public func localizedMessage(for language: AppLanguage) -> String {
        switch language {
        case .korean:
            switch self {
            case .binaryNotFound:
                return "codex CLI를 찾을 수 없습니다 (~/.local/bin/codex 확인 필요)"
            case .timedOut(let seconds):
                return "codex rateLimits 응답이 \(seconds)초 내에 완료되지 않았습니다"
            case .authenticationRequired(let detail):
                return detail.isEmpty
                    ? "codex 로그인이 필요합니다 (터미널에서 codex login 실행)"
                    : "codex 로그인이 필요합니다: \(detail)"
            case .nonZeroExit(let code, let stderr):
                let detail = stderr.isEmpty ? "" : ": \(stderr)"
                return "codex rateLimits 호출 실패 (종료 코드 \(code)\(detail))"
            case .invalidResponse(let detail):
                return "codex rateLimits 응답 파싱 실패: \(detail)"
            case .launchFailed(let message):
                return "codex 실행 실패: \(message)"
            }
        case .english:
            switch self {
            case .binaryNotFound:
                return "codex CLI not found (check ~/.local/bin/codex)"
            case .timedOut(let seconds):
                return "codex rateLimits timed out after \(seconds)s"
            case .authenticationRequired(let detail):
                return detail.isEmpty
                    ? "codex authentication required (run codex login in Terminal)"
                    : "codex authentication required: \(detail)"
            case .nonZeroExit(let code, let stderr):
                let detail = stderr.isEmpty ? "" : ": \(stderr)"
                return "codex rateLimits failed (exit code \(code)\(detail))"
            case .invalidResponse(let detail):
                return "Invalid codex rateLimits response: \(detail)"
            case .launchFailed(let message):
                return "Failed to launch codex: \(message)"
            }
        }
    }
}

public struct CodexRunner: Sendable {
    public let executableOverride: URL?

    public init(executableOverride: URL? = nil) {
        self.executableOverride = executableOverride
    }

    public static func resolveExecutablePath(
        override: URL? = nil,
        environment: [String: String] = ProcessInfo.processInfo.environment,
        fileManager: FileManager = .default
    ) -> URL? {
        let home = fileManager.homeDirectoryForCurrentUser.path
        var candidates: [URL] = []

        if let override {
            candidates.append(override)
        }

        let fixedPaths = [
            "\(home)/.local/bin/codex",
            "/opt/homebrew/bin/codex",
            "/usr/local/bin/codex",
            "\(home)/.npm-global/bin/codex",
            "\(home)/.bun/bin/codex",
            "\(home)/.volta/bin/codex",
        ]
        candidates.append(contentsOf: fixedPaths.map { URL(fileURLWithPath: $0) })

        if let pathEnv = environment["PATH"] {
            for dir in pathEnv.split(separator: ":").map(String.init) where !dir.isEmpty {
                candidates.append(URL(fileURLWithPath: dir).appendingPathComponent("codex"))
            }
        }

        var seen = Set<String>()
        for candidate in candidates {
            let resolvedPath = candidate.standardizedFileURL.path
            guard seen.insert(resolvedPath).inserted else { continue }
            if fileManager.isExecutableFile(atPath: resolvedPath) {
                return URL(fileURLWithPath: resolvedPath)
            }
        }
        return nil
    }

    public static func enrichedPath(
        existingPath: String? = ProcessInfo.processInfo.environment["PATH"],
        fileManager: FileManager = .default
    ) -> String {
        let home = fileManager.homeDirectoryForCurrentUser.path
        var parts = [
            "\(home)/.local/bin",
            "/opt/homebrew/bin",
            "/usr/local/bin",
            "\(home)/.volta/bin",
            "\(home)/.asdf/shims",
            "\(home)/.fnm/aliases/default/bin",
            "\(home)/.local/share/mise/shims",
            "\(home)/.bun/bin",
        ]

        // Include newest nvm node bin directory so `#!/usr/bin/env node` works from launchd.
        let nvmDir = URL(fileURLWithPath: "\(home)/.nvm/versions/node", isDirectory: true)
        if let versions = try? fileManager.contentsOfDirectory(atPath: nvmDir.path) {
            let sorted = versions.sorted { $0.compare($1, options: .numeric) == .orderedDescending }
            for version in sorted.prefix(2) {
                let binPath = nvmDir.appendingPathComponent(version).appendingPathComponent("bin").path
                if fileManager.fileExists(atPath: binPath) {
                    parts.append(binPath)
                }
            }
        }

        if let existingPath, !existingPath.isEmpty {
            parts.append(contentsOf: existingPath.split(separator: ":").map(String.init))
        } else {
            parts.append(contentsOf: ["/usr/bin", "/bin", "/usr/sbin", "/sbin"])
        }

        var seen = Set<String>()
        return parts.filter { !$0.isEmpty && seen.insert($0).inserted }.joined(separator: ":")
    }

    public static func parseRateLimitsResponse(_ data: Data, fetchedAt: Date = Date()) throws -> QuotaSnapshot {
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw CodexRunnerError.invalidResponse("JSON object expected")
        }

        if let errorObj = root["error"] as? [String: Any] {
            let msg = (errorObj["message"] as? String) ?? "JSON-RPC error"
            if UsageFailureClassifier.isAuthenticationError(msg) {
                throw CodexRunnerError.authenticationRequired(detail: msg)
            }
            throw CodexRunnerError.invalidResponse(msg)
        }

        guard let result = root["result"] as? [String: Any] else {
            throw CodexRunnerError.invalidResponse("Missing result object")
        }

        let byLimitId = result["rateLimitsByLimitId"] as? [String: Any]
        guard let rateLimits = (result["rateLimits"] as? [String: Any])
            ?? (byLimitId?["codex"] as? [String: Any])
        else {
            throw CodexRunnerError.invalidResponse("Missing rateLimits payload")
        }

        var entries: [QuotaEntry] = []
        if let primary = rateLimits["primary"] as? [String: Any],
           let entry = makeEntry(from: primary)
        {
            entries.append(entry)
        }
        if let secondary = rateLimits["secondary"] as? [String: Any],
           let entry = makeEntry(from: secondary)
        {
            entries.append(entry)
        }

        guard !entries.isEmpty else {
            throw CodexRunnerError.invalidResponse("No rate limit windows present")
        }

        let sorted = entries.sorted { lhs, rhs in
            if lhs.windowType.sortOrder != rhs.windowType.sortOrder {
                return lhs.windowType.sortOrder < rhs.windowType.sortOrder
            }
            return lhs.limitLabel < rhs.limitLabel
        }

        let group = QuotaGroup(name: "Codex", shortCode: "X", entries: sorted)
        let rawText = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return QuotaSnapshot(fetchedAt: fetchedAt, groups: [group], rawOutput: rawText)
    }

    private static func makeEntry(from window: [String: Any]) -> QuotaEntry? {
        guard let usedRaw = numericDouble(window["usedPercent"]) else {
            return nil
        }
        let usedPercent = Int(usedRaw.rounded())
        let remainingPercent = min(max(100 - usedPercent, 0), 100)

        let mins = numericInt(window["windowDurationMins"]) ?? 0
        let windowType: QuotaWindowType
        let limitLabel: String
        if mins > 0 && mins <= 360 {
            windowType = .fiveHour
            limitLabel = "Five Hour Limit Remaining"
        } else if mins >= 10_000 {
            windowType = .weekly
            limitLabel = "Weekly Limit Remaining"
        } else {
            windowType = .other
            limitLabel = mins > 0 ? "\(mins)m Limit" : "Limit"
        }

        let resetDate: Date?
        let resetRaw: String?
        if let epochSeconds = numericDouble(window["resetsAt"]) {
            let date = Date(timeIntervalSince1970: epochSeconds)
            resetDate = date
            let iso = ISO8601DateFormatter()
            iso.formatOptions = [.withInternetDateTime]
            resetRaw = iso.string(from: date)
        } else {
            resetDate = nil
            resetRaw = nil
        }

        return QuotaEntry(
            groupName: "Codex",
            limitLabel: limitLabel,
            windowType: windowType,
            remainingPercent: remainingPercent,
            resetAtRaw: resetRaw,
            resetAtDate: resetDate
        )
    }

    private static func numericDouble(_ value: Any?) -> Double? {
        if let d = value as? Double { return d }
        if let i = value as? Int { return Double(i) }
        if let n = value as? NSNumber { return n.doubleValue }
        return nil
    }

    private static func numericInt(_ value: Any?) -> Int? {
        if let i = value as? Int { return i }
        if let d = value as? Double { return Int(d) }
        if let n = value as? NSNumber { return n.intValue }
        return nil
    }

    public func fetchUsage(timeout: TimeInterval = 20) async throws -> QuotaSnapshot {
        guard let executableURL = Self.resolveExecutablePath(override: executableOverride) else {
            throw CodexRunnerError.binaryNotFound
        }

        let process = Process()
        process.executableURL = executableURL
        process.arguments = ["app-server", "--listen", "stdio://"]
        process.currentDirectoryURL = FileManager.default.temporaryDirectory

        var env = ProcessInfo.processInfo.environment
        env["PATH"] = Self.enrichedPath(existingPath: env["PATH"])
        process.environment = env

        let stdinPipe = Pipe()
        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()
        process.standardInput = stdinPipe
        process.standardOutput = stdoutPipe
        process.standardError = stderrPipe

        let state = CodexRunnerState(process: process, stdinPipe: stdinPipe, stdoutPipe: stdoutPipe)

        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                state.setContinuation(continuation)

                let stderrGroup = DispatchGroup()
                let stderrBox = CodexDataBox()
                stderrGroup.enter()
                DispatchQueue.global(qos: .userInitiated).async {
                    stderrBox.set(stderrPipe.fileHandleForReading.readDataToEndOfFile())
                    stderrGroup.leave()
                }

                stdoutPipe.fileHandleForReading.readabilityHandler = { handle in
                    let chunk = handle.availableData
                    if chunk.isEmpty {
                        handle.readabilityHandler = nil
                        return
                    }
                    if let responseLine = state.appendStdoutChunkAndFindResponse(chunk) {
                        handle.readabilityHandler = nil
                        state.recordResponseAndTerminate(responseLine)
                    }
                }

                process.terminationHandler = { terminated in
                    stdoutPipe.fileHandleForReading.readabilityHandler = nil
                    stderrGroup.notify(queue: DispatchQueue.global(qos: .userInitiated)) {
                        if state.consumeTimedOut() {
                            state.resumeOnce(with: .failure(CodexRunnerError.timedOut(seconds: Int(timeout.rounded()))))
                            return
                        }

                        if let responseData = state.consumeResponseData() {
                            do {
                                let snapshot = try Self.parseRateLimitsResponse(responseData, fetchedAt: Date())
                                state.resumeOnce(with: .success(snapshot))
                            } catch {
                                state.resumeOnce(with: .failure(error))
                            }
                            return
                        }

                        let stderrText = String(data: stderrBox.get(), encoding: .utf8) ?? ""
                        let cleanedStderr = UsageParser.stripANSI(stderrText).trimmingCharacters(in: .whitespacesAndNewlines)
                        if UsageFailureClassifier.isAuthenticationError(cleanedStderr) {
                            let detail = String(cleanedStderr.prefix(400))
                            state.resumeOnce(with: .failure(CodexRunnerError.authenticationRequired(detail: detail)))
                            return
                        }

                        let snippet = String(cleanedStderr.prefix(240))
                        if terminated.terminationStatus != 0 {
                            state.resumeOnce(
                                with: .failure(CodexRunnerError.nonZeroExit(code: terminated.terminationStatus, stderr: snippet))
                            )
                        } else {
                            state.resumeOnce(
                                with: .failure(CodexRunnerError.invalidResponse("Missing account/rateLimits/read response"))
                            )
                        }
                    }
                }

                do {
                    try process.run()
                } catch {
                    stdoutPipe.fileHandleForReading.readabilityHandler = nil
                    try? stdinPipe.fileHandleForWriting.close()
                    try? stdoutPipe.fileHandleForWriting.close()
                    try? stderrPipe.fileHandleForWriting.close()
                    state.resumeOnce(with: .failure(CodexRunnerError.launchFailed(error.localizedDescription)))
                    return
                }

                let requests = [
                    #"{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"clientInfo":{"name":"agy-usage","version":"0.2.0"}}}"#,
                    #"{"jsonrpc":"2.0","method":"initialized","params":{}}"#,
                    #"{"jsonrpc":"2.0","id":2,"method":"account/rateLimits/read","params":{}}"#,
                ].joined(separator: "\n") + "\n"

                if let payload = requests.data(using: .utf8) {
                    do {
                        try stdinPipe.fileHandleForWriting.write(contentsOf: payload)
                    } catch {
                        state.terminateWithError(.launchFailed(error.localizedDescription))
                        return
                    }
                }

                let workItem = DispatchWorkItem {
                    state.markTimedOutAndTerminate()
                }
                state.setTimeoutItem(workItem)
                DispatchQueue.global(qos: .userInitiated).asyncAfter(
                    deadline: .now() + timeout,
                    execute: workItem
                )
            }
        } onCancel: {
            state.terminateIfRunning()
        }
    }
}

private final class CodexDataBox: @unchecked Sendable {
    private let lock = NSLock()
    private var value = Data()

    func set(_ data: Data) {
        lock.lock()
        value = data
        lock.unlock()
    }

    func get() -> Data {
        lock.lock()
        let copy = value
        lock.unlock()
        return copy
    }
}

private final class CodexRunnerState: @unchecked Sendable {
    private let lock = NSLock()
    private let process: Process
    private let stdinPipe: Pipe
    private let stdoutPipe: Pipe
    private var continuation: CheckedContinuation<QuotaSnapshot, Error>?
    private var timeoutItem: DispatchWorkItem?
    private var stdoutBuffer = Data()
    private var responseData: Data?
    private var didFinish = false
    private var timedOut = false

    init(process: Process, stdinPipe: Pipe, stdoutPipe: Pipe) {
        self.process = process
        self.stdinPipe = stdinPipe
        self.stdoutPipe = stdoutPipe
    }

    func setContinuation(_ continuation: CheckedContinuation<QuotaSnapshot, Error>) {
        lock.lock()
        self.continuation = continuation
        lock.unlock()
    }

    func setTimeoutItem(_ item: DispatchWorkItem) {
        lock.lock()
        self.timeoutItem = item
        lock.unlock()
    }

    func appendStdoutChunkAndFindResponse(_ chunk: Data) -> Data? {
        lock.lock()
        defer { lock.unlock() }
        guard !didFinish && responseData == nil else { return nil }

        stdoutBuffer.append(chunk)
        while let newlineIndex = stdoutBuffer.firstIndex(of: 0x0A) {
            let lineData = Data(stdoutBuffer[..<newlineIndex])
            stdoutBuffer.removeSubrange(...newlineIndex)

            let trimmed = lineData.filter { $0 != 0x0D }
            guard !trimmed.isEmpty,
                  let json = try? JSONSerialization.jsonObject(with: trimmed) as? [String: Any]
            else {
                continue
            }
            let idMatch = (json["id"] as? Int) == 2 || (json["id"] as? NSNumber)?.intValue == 2
            if idMatch {
                return trimmed
            }
        }
        return nil
    }

    func recordResponseAndTerminate(_ data: Data) {
        lock.lock()
        guard !didFinish && responseData == nil else {
            lock.unlock()
            return
        }
        responseData = data
        let running = process.isRunning
        lock.unlock()

        try? stdinPipe.fileHandleForWriting.close()
        if running {
            process.terminate()
        }
    }

    func consumeResponseData() -> Data? {
        lock.lock()
        let copy = responseData
        lock.unlock()
        return copy
    }

    func markTimedOutAndTerminate() {
        lock.lock()
        guard !didFinish else {
            lock.unlock()
            return
        }
        timedOut = true
        let running = process.isRunning
        lock.unlock()

        try? stdinPipe.fileHandleForWriting.close()
        if running {
            process.terminate()
        }
    }

    func terminateWithError(_ error: CodexRunnerError) {
        stdoutPipe.fileHandleForReading.readabilityHandler = nil
        try? stdinPipe.fileHandleForWriting.close()
        if process.isRunning {
            process.terminate()
        }
        resumeOnce(with: .failure(error))
    }

    func terminateIfRunning() {
        stdoutPipe.fileHandleForReading.readabilityHandler = nil
        try? stdinPipe.fileHandleForWriting.close()
        lock.lock()
        let running = !didFinish && process.isRunning
        lock.unlock()
        if running {
            process.terminate()
        }
    }

    func consumeTimedOut() -> Bool {
        lock.lock()
        let result = timedOut
        lock.unlock()
        return result
    }

    func resumeOnce(with result: Result<QuotaSnapshot, Error>) {
        lock.lock()
        guard !didFinish else {
            lock.unlock()
            return
        }
        didFinish = true
        timeoutItem?.cancel()
        timeoutItem = nil
        let cont = continuation
        continuation = nil
        lock.unlock()

        cont?.resume(with: result)
    }
}
