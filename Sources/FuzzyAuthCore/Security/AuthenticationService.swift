import Foundation
import LocalAuthentication

public enum AuthenticationReason: Sendable {
    case firstLaunch
    case coldLaunch
    case lockNow
    case export
    case timeout

    public var prompt: String {
        switch self {
        case .firstLaunch: "Enable Face ID to protect your authenticator codes."
        case .coldLaunch: "Unlock Authenticator."
        case .lockNow: "Re-authenticate to unlock Authenticator."
        case .export: "Authenticate before exporting secrets."
        case .timeout: "Unlock Authenticator."
        }
    }
}

public enum AuthenticationError: Error, Equatable {
    case biometricsUnavailable
    case failed
}

public protocol Authenticating: Sendable {
    func authenticate(reason: AuthenticationReason) async throws
}

public struct AuthenticationService: Authenticating {
    public init() {}

    public func authenticate(reason: AuthenticationReason) async throws {
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error),
              context.biometryType == .faceID else {
            throw AuthenticationError.biometricsUnavailable
        }

        let success = try await context.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: reason.prompt)
        guard success else { throw AuthenticationError.failed }
    }
}
