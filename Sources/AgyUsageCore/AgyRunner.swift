import Foundation

public enum AgyRunnerError: LocalizedError, Sendable, Equatable {
    case binaryNotFound
    case timedOut(seconds: Int)
    case authenticationRequired(detail: String)
    case unrecognizedOutput(output: String)
    case nonZeroExit(code: Int32, stderr: String)
    case emptyOutput
    case launchFailed(String)

    public var failureKind: UsageFailureKind {
        switch self {
        case .authenticationRequired:
            return .authenticationRequired
        case .binaryNotFound:
            return .cliNotFound
        case .timedOut:
            return .timedOut
        case .unrecognizedOutput:
            return .unrecognizedOutput
        case .nonZeroExit, .emptyOutput, .launchFailed:
            return .commandFailed
        }
    }

    public var technicalDetail: String? {
        switch self {
        case .authenticationRequired(let detail), .unrecognizedOutput(let detail):
            return detail.isEmpty ? nil : detail
        case .nonZeroExit(let code, let stderr):
            return stderr.isEmpty ? "exit code \(code)" : stderr
        case .launchFailed(let message):
            return message.isEmpty ? nil : message
        case .binaryNotFound, .timedOut, .emptyOutput:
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
                return "agy CLI를 찾을 수 없습니다 (~/.local/bin/agy 확인 필요)"
            case .timedOut(let seconds):
                return "agy /usage 응답이 \(seconds)초 내에 완료되지 않았습니다"
            case .authenticationRequired(let detail):
                return detail.isEmpty
                    ? "agy 로그인이 필요합니다 (터미널에서 agy 실행 후 로그인)"
                    : "agy 로그인이 필요합니다: \(detail)"
            case .unrecognizedOutput(let output):
                return output.isEmpty
                    ? "agy /usage 응답 형식을 해석하지 못했습니다"
                    : "agy /usage 응답 형식을 해석하지 못했습니다: \(output)"
            case .nonZeroExit(let code, let stderr):
                let detail = stderr.isEmpty ? "" : ": \(stderr)"
                return "agy /usage 호출 실패 (종료 코드 \(code)\(detail))"
            case .emptyOutput:
                return "agy /usage 출력이 비어 있습니다"
            case .launchFailed(let message):
                return "agy 실행 실패: \(message)"
            }
        case .english:
            switch self {
            case .binaryNotFound:
                return "agy CLI not found (check ~/.local/bin/agy)"
            case .timedOut(let seconds):
                return "agy /usage timed out after \(seconds)s"
            case .authenticationRequired(let detail):
                return detail.isEmpty
                    ? "agy authentication required (run agy in Terminal to sign in)"
                    : "agy authentication required: \(detail)"
            case .unrecognizedOutput(let output):
                return output.isEmpty
                    ? "Could not parse agy /usage output format"
                    : "Could not parse agy /usage output format: \(output)"
            case .nonZeroExit(let code, let stderr):
                let detail = stderr.isEmpty ? "" : ": \(stderr)"
                return "agy /usage failed (exit code \(code)\(detail))"
            case .emptyOutput:
                return "agy /usage returned empty output"
            case .launchFailed(let message):
                return "Failed to launch agy: \(message)"
            }
        }
    }
}

public struct AgyRunner: Sendable {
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
            "\(home)/.local/bin/agy",
            "\(home)/.gemini/antigravity-cli/bin/agy",
            "/opt/homebrew/bin/agy",
            "/usr/local/bin/agy",
        ]
        candidates.append(contentsOf: fixedPaths.map { URL(fileURLWithPath: $0) })

        if let pathEnv = environment["PATH"] {
            for dir in pathEnv.split(separator: ":").map(String.init) where !dir.isEmpty {
                candidates.append(URL(fileURLWithPath: dir).appendingPathComponent("agy"))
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

    public func fetchUsage(timeout: TimeInterval = 30) async throws -> QuotaSnapshot {
        guard let executableURL = Self.resolveExecutablePath(override: executableOverride) else {
            throw AgyRunnerError.binaryNotFound
        }

        let process = Process()
        process.executableURL = executableURL
        process.arguments = ["-p", "/usage", "--print-timeout", "25s"]
        process.currentDirectoryURL = FileManager.default.temporaryDirectory

        var env = ProcessInfo.processInfo.environment
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let extraPath = [
            "\(home)/.local/bin",
            "\(home)/.gemini/antigravity-cli/bin",
            "/opt/homebrew/bin",
            "/usr/local/bin",
        ].joined(separator: ":")
        let existingPath = env["PATH"] ?? "/usr/bin:/bin"
        env["PATH"] = "\(extraPath):\(existingPath)"
        process.environment = env

        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()
        process.standardOutput = stdoutPipe
        process.standardError = stderrPipe
        process.standardInput = FileHandle.nullDevice

        let state = RunnerState(process: process)

        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                state.setContinuation(continuation)

                let readGroup = DispatchGroup()
                let stdoutBox = DataBox()
                let stderrBox = DataBox()

                readGroup.enter()
                DispatchQueue.global(qos: .userInitiated).async {
                    stdoutBox.set(stdoutPipe.fileHandleForReading.readDataToEndOfFile())
                    readGroup.leave()
                }

                readGroup.enter()
                DispatchQueue.global(qos: .userInitiated).async {
                    stderrBox.set(stderrPipe.fileHandleForReading.readDataToEndOfFile())
                    readGroup.leave()
                }

                process.terminationHandler = { terminated in
                    readGroup.notify(queue: DispatchQueue.global(qos: .userInitiated)) {
                        let stdoutText = String(data: stdoutBox.get(), encoding: .utf8) ?? ""
                        let stderrText = String(data: stderrBox.get(), encoding: .utf8) ?? ""

                        if state.consumeTimedOut() {
                            state.resumeOnce(with: .failure(AgyRunnerError.timedOut(seconds: Int(timeout.rounded()))))
                            return
                        }

                        if terminated.terminationStatus != 0 {
                            let cleanedErr = UsageParser.stripANSI(stderrText).trimmingCharacters(in: .whitespacesAndNewlines)
                            let cleanedOut = UsageParser.stripANSI(stdoutText).trimmingCharacters(in: .whitespacesAndNewlines)
                            let combined = [cleanedErr, cleanedOut].filter { !$0.isEmpty }.joined(separator: "\n")
                            let snippetSource = cleanedErr.isEmpty ? cleanedOut : cleanedErr

                            if UsageFailureClassifier.isAuthenticationError(combined) {
                                let detail = String(snippetSource.prefix(400))
                                state.resumeOnce(with: .failure(AgyRunnerError.authenticationRequired(detail: detail)))
                            } else {
                                let snippet = String(snippetSource.prefix(240))
                                state.resumeOnce(with: .failure(AgyRunnerError.nonZeroExit(code: terminated.terminationStatus, stderr: snippet)))
                            }
                            return
                        }

                        let cleanedOut = UsageParser.stripANSI(stdoutText).trimmingCharacters(in: .whitespacesAndNewlines)
                        if cleanedOut.isEmpty {
                            state.resumeOnce(with: .failure(AgyRunnerError.emptyOutput))
                            return
                        }

                        let snapshot = UsageParser.parse(stdoutText, fetchedAt: Date())
                        if snapshot.groups.isEmpty {
                            let detail = String(cleanedOut.prefix(400))
                            if UsageFailureClassifier.isAuthenticationError(cleanedOut) {
                                state.resumeOnce(with: .failure(AgyRunnerError.authenticationRequired(detail: detail)))
                            } else {
                                state.resumeOnce(with: .failure(AgyRunnerError.unrecognizedOutput(output: detail)))
                            }
                            return
                        }
                        state.resumeOnce(with: .success(snapshot))
                    }
                }

                do {
                    try process.run()
                } catch {
                    try? stdoutPipe.fileHandleForWriting.close()
                    try? stderrPipe.fileHandleForWriting.close()
                    state.resumeOnce(with: .failure(AgyRunnerError.launchFailed(error.localizedDescription)))
                    return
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

private final class DataBox: @unchecked Sendable {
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

private final class RunnerState: @unchecked Sendable {
    private let lock = NSLock()
    private let process: Process
    private var continuation: CheckedContinuation<QuotaSnapshot, Error>?
    private var timeoutItem: DispatchWorkItem?
    private var didFinish = false
    private var timedOut = false

    init(process: Process) {
        self.process = process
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

    func markTimedOutAndTerminate() {
        lock.lock()
        guard !didFinish else {
            lock.unlock()
            return
        }
        timedOut = true
        let running = process.isRunning
        lock.unlock()

        if running {
            process.terminate()
        }
    }

    func terminateIfRunning() {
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
