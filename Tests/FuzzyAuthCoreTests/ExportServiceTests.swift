import Foundation
import Testing
@testable import FuzzyAuthCore

@Suite("Export service")
struct ExportServiceTests {
    @Test("Encrypted backup round trips")
    func encryptedBackupRoundTrips() throws {
        let folderID = UUID()
        let document = BackupDocument(
            version: 1,
            createdAt: Date(timeIntervalSince1970: 1_800_000_000),
            folders: [BackupFolder(id: folderID, name: "Personal", sortOrder: 1)],
            items: [
                BackupItem(
                    id: UUID(),
                    issuer: "Example",
                    accountName: "me@example.com",
                    secret: "JBSWY3DPEHPK3PXP",
                    folderID: folderID,
                    isPinned: true,
                    digits: 6,
                    period: 30,
                    algorithm: .sha1
                )
            ]
        )

        let service = ExportService(kdfIterations: 2)
        let encrypted = try service.encrypt(document, password: "correct horse battery staple")
        let decrypted = try service.decrypt(encrypted, password: "correct horse battery staple")
        let envelope = try JSONDecoder.backup.decode(EncryptedBackup.self, from: encrypted)

        #expect(decrypted == document)
        #expect(envelope.kdf == "PBKDF2-HMAC-SHA256")
        #expect(envelope.iterations == 2)
    }

    @Test("Rejects weak backup passwords")
    func rejectsWeakPasswords() throws {
        let document = BackupDocument(version: 1, createdAt: .now, folders: [], items: [])

        #expect(throws: ExportError.weakPassword) {
            _ = try ExportService().encrypt(document, password: "short")
        }
    }
}
