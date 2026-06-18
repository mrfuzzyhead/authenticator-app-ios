import Foundation
import Testing
@testable import FuzzyAuthCore

@Suite("Import parsing")
struct ImportParsingTests {
    @Test("Parses otpauth TOTP URL")
    func parsesOTPAuthURL() throws {
        let draft = try OTPAUTHParser().parse("otpauth://totp/Example:me@example.com?secret=JBSWY3DPEHPK3PXP&issuer=Example&algorithm=SHA1&digits=6&period=30")

        #expect(draft.issuer == "Example")
        #expect(draft.accountName == "me@example.com")
        #expect(draft.secret == "JBSWY3DPEHPK3PXP")
        #expect(draft.digits == 6)
        #expect(draft.period == 30)
        #expect(draft.algorithm == .sha1)
    }

    @Test("Decodes Google Authenticator migration payload")
    func decodesGoogleMigrationPayload() throws {
        let secret = Data("Hello!".utf8)
        let otp = message([
            field(1, bytes: secret),
            field(2, string: "me@example.com"),
            field(3, string: "Example"),
            field(4, varint: 1),
            field(5, varint: 1),
            field(6, varint: 2)
        ])
        let payload = message([field(1, bytes: otp)])
        let url = "otpauth-migration://offline?data=\(payload.base64EncodedString())"

        let drafts = try GoogleMigrationDecoder().decode(url)

        #expect(drafts.count == 1)
        #expect(drafts[0].issuer == "Example")
        #expect(drafts[0].accountName == "me@example.com")
        #expect(drafts[0].secret == Base32.encode(secret))
    }

    @Test("Decodes Google migration label issuer when issuer field is missing")
    func decodesGoogleMigrationLabelIssuer() throws {
        let secret = Data("Hello!".utf8)
        let otp = message([
            field(1, bytes: secret),
            field(2, string: "Example:me@example.com"),
            field(4, varint: 1),
            field(5, varint: 1),
            field(6, varint: 2)
        ])
        let payload = message([field(1, bytes: otp)])
        let url = "otpauth-migration://offline?data=\(payload.base64EncodedString())"

        let drafts = try GoogleMigrationDecoder().decode(url)

        #expect(drafts.count == 1)
        #expect(drafts[0].issuer == "Example")
        #expect(drafts[0].accountName == "me@example.com")
    }
}

private func message(_ fields: [Data]) -> Data {
    fields.reduce(into: Data()) { $0.append($1) }
}

private func field(_ number: UInt64, varint value: UInt64) -> Data {
    var data = encodeVarint((number << 3) | 0)
    data.append(encodeVarint(value))
    return data
}

private func field(_ number: UInt64, bytes value: Data) -> Data {
    var data = encodeVarint((number << 3) | 2)
    data.append(encodeVarint(UInt64(value.count)))
    data.append(value)
    return data
}

private func field(_ number: UInt64, string value: String) -> Data {
    field(number, bytes: Data(value.utf8))
}

private func encodeVarint(_ value: UInt64) -> Data {
    var value = value
    var data = Data()
    while value >= 0x80 {
        data.append(UInt8(value & 0x7f) | 0x80)
        value >>= 7
    }
    data.append(UInt8(value))
    return data
}
