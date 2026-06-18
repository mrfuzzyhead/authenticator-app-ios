import Foundation

public enum OTPAUTHParserError: Error, Equatable {
    case invalidURL
    case unsupportedScheme
    case unsupportedType
    case missingSecret
}

public struct OTPAUTHParser: Sendable {
    public init() {}

    public func parse(_ rawValue: String) throws -> AuthItemDraft {
        guard let components = URLComponents(string: rawValue) else {
            throw OTPAUTHParserError.invalidURL
        }
        guard components.scheme == "otpauth" else {
            throw OTPAUTHParserError.unsupportedScheme
        }
        guard components.host?.lowercased() == "totp" else {
            throw OTPAUTHParserError.unsupportedType
        }

        let params = Dictionary(uniqueKeysWithValues: (components.queryItems ?? []).map { ($0.name.lowercased(), $0.value ?? "") })
        guard let secret = params["secret"], !secret.isEmpty else {
            throw OTPAUTHParserError.missingSecret
        }

        let rawLabel = components.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let label = rawLabel.removingPercentEncoding ?? rawLabel
        let labelParts = label.split(separator: ":", maxSplits: 1).map(String.init)
        let issuer = params["issuer"] ?? labelParts.first ?? ""
        let accountName = labelParts.count > 1 ? labelParts[1] : label
        let digits = Int(params["digits"] ?? "") ?? 6
        let period = Int(params["period"] ?? "") ?? 30
        let algorithm = OTPAlgorithm(rawValue: (params["algorithm"] ?? "SHA1").uppercased()) ?? .sha1

        return AuthItemDraft(
            issuer: issuer,
            accountName: accountName,
            secret: secret,
            digits: digits,
            period: period,
            algorithm: algorithm
        )
    }
}
