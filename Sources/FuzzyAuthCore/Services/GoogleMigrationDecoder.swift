import Foundation

public enum GoogleMigrationError: Error, Equatable {
    case invalidURL
    case missingData
    case invalidPayload
}

public struct GoogleMigrationDecoder: Sendable {
    public init() {}

    public func decode(_ rawValue: String) throws -> [AuthItemDraft] {
        guard let components = URLComponents(string: rawValue),
              components.scheme == "otpauth-migration",
              components.host == "offline" else {
            throw GoogleMigrationError.invalidURL
        }
        guard let encoded = components.queryItems?.first(where: { $0.name == "data" })?.value,
              let data = Data(base64Encoded: encoded.replacingOccurrences(of: " ", with: "+")) else {
            throw GoogleMigrationError.missingData
        }

        let reader = ProtobufReader(data: data)
        let topFields = try reader.fields()
        let parameters = topFields.filter { $0.number == 1 && $0.wireType == .lengthDelimited }

        return try parameters.compactMap { field in
            guard case let .bytes(payload) = field.value else { return nil }
            return try decodeOTPParameters(payload)
        }
    }

    private func decodeOTPParameters(_ data: Data) throws -> AuthItemDraft {
        let fields = try ProtobufReader(data: data).fields()
        var secret = Data()
        var name = ""
        var issuer = ""
        var algorithm = OTPAlgorithm.sha1
        var digits = 6

        for field in fields {
            switch (field.number, field.value) {
            case (1, .bytes(let value)):
                secret = value
            case (2, .bytes(let value)):
                name = String(data: value, encoding: .utf8) ?? ""
            case (3, .bytes(let value)):
                issuer = String(data: value, encoding: .utf8) ?? ""
            case (4, .varint(let value)):
                algorithm = Self.algorithm(Int(value))
            case (5, .varint(let value)):
                digits = value == 2 ? 8 : 6
            default:
                continue
            }
        }

        guard !secret.isEmpty else { throw GoogleMigrationError.invalidPayload }
        let label = Self.normalizedLabel(name: name, issuer: issuer)
        return AuthItemDraft(
            issuer: label.issuer,
            accountName: label.accountName,
            secret: Base32.encode(secret),
            digits: digits,
            period: 30,
            algorithm: algorithm
        )
    }

    private static func algorithm(_ value: Int) -> OTPAlgorithm {
        switch value {
        case 2: .sha256
        case 3: .sha512
            default: .sha1
        }
    }

    private static func normalizedLabel(name: String, issuer: String) -> (issuer: String, accountName: String) {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedIssuer = issuer.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmedIssuer.isEmpty else {
            return (trimmedIssuer, trimmedName)
        }

        let labelParts = trimmedName.split(separator: ":", maxSplits: 1).map { part in
            String(part).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        guard labelParts.count == 2 else {
            return (trimmedIssuer, trimmedName)
        }

        return (labelParts[0], labelParts[1])
    }
}

enum ProtobufWireType: Int {
    case varint = 0
    case fixed64 = 1
    case lengthDelimited = 2
    case fixed32 = 5
}

enum ProtobufValue: Equatable {
    case varint(UInt64)
    case bytes(Data)
    case skipped
}

struct ProtobufField: Equatable {
    let number: Int
    let wireType: ProtobufWireType
    let value: ProtobufValue
}

struct ProtobufReader {
    let data: Data

    func fields() throws -> [ProtobufField] {
        var index = data.startIndex
        var output: [ProtobufField] = []

        while index < data.endIndex {
            let tag = try readVarint(index: &index)
            guard let wireType = ProtobufWireType(rawValue: Int(tag & 0x7)) else {
                throw GoogleMigrationError.invalidPayload
            }
            let number = Int(tag >> 3)
            let value: ProtobufValue

            switch wireType {
            case .varint:
                value = .varint(try readVarint(index: &index))
            case .lengthDelimited:
                let length = Int(try readVarint(index: &index))
                guard index + length <= data.endIndex else { throw GoogleMigrationError.invalidPayload }
                let bytes = data[index..<index + length]
                index += length
                value = .bytes(Data(bytes))
            case .fixed64:
                guard index + 8 <= data.endIndex else { throw GoogleMigrationError.invalidPayload }
                index += 8
                value = .skipped
            case .fixed32:
                guard index + 4 <= data.endIndex else { throw GoogleMigrationError.invalidPayload }
                index += 4
                value = .skipped
            }

            output.append(ProtobufField(number: number, wireType: wireType, value: value))
        }

        return output
    }

    private func readVarint(index: inout Data.Index) throws -> UInt64 {
        var shift: UInt64 = 0
        var result: UInt64 = 0

        while index < data.endIndex {
            let byte = data[index]
            index += 1
            result |= UInt64(byte & 0x7f) << shift
            if byte & 0x80 == 0 {
                return result
            }
            shift += 7
            if shift >= 64 { throw GoogleMigrationError.invalidPayload }
        }

        throw GoogleMigrationError.invalidPayload
    }
}
