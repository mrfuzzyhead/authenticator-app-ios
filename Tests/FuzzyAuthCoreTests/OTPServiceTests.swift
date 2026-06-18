import Foundation
import Testing
@testable import FuzzyAuthCore

@Suite("OTP service")
struct OTPServiceTests {
    @Test("Generates RFC 6238 SHA1 TOTP")
    func generatesRFC6238SHA1Code() throws {
        let service = OTPService()
        let secret = Data("12345678901234567890".utf8)
        let date = Date(timeIntervalSince1970: 59)

        let code = try service.code(secret: secret, at: date, digits: 8, period: 30, algorithm: .sha1)

        #expect(code.value == "94287082")
        #expect(code.remainingSeconds == 1)
    }

    @Test("Maps countdown tone")
    func mapsCountdownTone() {
        let service = OTPService()

        #expect(service.countdownTone(remainingSeconds: 11) == .normal)
        #expect(service.countdownTone(remainingSeconds: 8) == .warning)
        #expect(service.countdownTone(remainingSeconds: 3) == .critical)
    }
}
