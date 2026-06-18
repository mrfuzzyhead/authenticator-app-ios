import CryptoKit
import Foundation

public struct OTPCode: Equatable, Sendable {
    public let value: String
    public let period: Int
    public let remainingSeconds: Int
    public let generatedAt: Date
}

public enum CountdownTone: Equatable, Sendable {
    case normal
    case warning
    case critical
}

public enum OTPError: Error, Equatable {
    case unsupportedDigits
    case invalidPeriod
}

public struct OTPService: Sendable {
    public init() {}

    public func code(
        secret: Data,
        at date: Date = .now,
        digits: Int = 6,
        period: Int = 30,
        algorithm: OTPAlgorithm = .sha1
    ) throws -> OTPCode {
        guard (6...8).contains(digits) else { throw OTPError.unsupportedDigits }
        guard period > 0 else { throw OTPError.invalidPeriod }

        let seconds = Int(date.timeIntervalSince1970)
        let counter = UInt64(seconds / period)
        let remaining = period - (seconds % period)
        let value = try hotp(secret: secret, counter: counter, digits: digits, algorithm: algorithm)
        return OTPCode(value: value, period: period, remainingSeconds: remaining, generatedAt: date)
    }

    public func countdownTone(remainingSeconds: Int) -> CountdownTone {
        switch remainingSeconds {
        case 1...5: .critical
        case 6...10: .warning
        default: .normal
        }
    }

    public func hotp(secret: Data, counter: UInt64, digits: Int = 6, algorithm: OTPAlgorithm = .sha1) throws -> String {
        guard (6...8).contains(digits) else { throw OTPError.unsupportedDigits }

        var bigEndianCounter = counter.bigEndian
        let counterData = Data(bytes: &bigEndianCounter, count: MemoryLayout<UInt64>.size)
        let key = SymmetricKey(data: secret)
        let hash: Data

        switch algorithm {
        case .sha1:
            hash = Data(HMAC<Insecure.SHA1>.authenticationCode(for: counterData, using: key))
        case .sha256:
            hash = Data(HMAC<SHA256>.authenticationCode(for: counterData, using: key))
        case .sha512:
            hash = Data(HMAC<SHA512>.authenticationCode(for: counterData, using: key))
        }

        let offset = Int(hash.last! & 0x0f)
        let binary = (UInt32(hash[offset] & 0x7f) << 24)
            | (UInt32(hash[offset + 1]) << 16)
            | (UInt32(hash[offset + 2]) << 8)
            | UInt32(hash[offset + 3])
        let divisor = UInt32(pow(10.0, Double(digits)))
        return String(format: "%0*u", digits, binary % divisor)
    }
}
