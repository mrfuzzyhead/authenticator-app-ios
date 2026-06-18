import Foundation

public enum OTPAlgorithm: String, Codable, CaseIterable, Sendable, Identifiable {
    case sha1 = "SHA1"
    case sha256 = "SHA256"
    case sha512 = "SHA512"

    public var id: String { rawValue }
}
