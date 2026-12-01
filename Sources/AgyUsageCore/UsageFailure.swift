import Foundation

public enum UsageFailureKind: String, Sendable, Equatable {
    case authenticationRequired
    case cliNotFound
    case timedOut
    case unrecognizedOutput
    case commandFailed
}

public enum UsageFailureClassifier {
    private static let authPatterns: [String] = [
        "authentication required",
        "not logged in",
        "not authenticated",
        "unauthenticated",
        "unauthorized",
        "login required",
        "sign in required",
        "sign-in required",
        "please sign in",
        "please log in",
        "please login",
        "token expired",
        "session expired",
        "invalid_grant",
        "re-authenticate",
        "reauthenticate",
        "status 401",
        "http 401",
        "401 unauthorized",
        "codex login",
        "로그인 필요",
        "로그인이 필요",
        "다시 로그인",
        "인증이 필요",
        "인증 만료",
    ]

    public static func isAuthenticationError(_ text: String) -> Bool {
        let lower = text.lowercased()
        guard !lower.isEmpty else { return false }
        return authPatterns.contains { lower.contains($0) }
    }
}
