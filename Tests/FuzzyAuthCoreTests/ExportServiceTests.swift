import Foundation
import Testing
@testable import FuzzyAuthCore

@Suite("Backup cipher")
struct ExportServiceTests {
    @Test("Encrypted backup round trips with stored key material and recovery password")
    func roundTrip() throws {
        let document = sampleDocument
        let cipher = BackupCipher(kdfIterations: 2)
        let password = "correct horse battery staple"
        let material = try cipher.makeKeyMaterial(password: password)
        let encrypted = try cipher.encrypt(document, using: material)
        let recovered = try cipher.recover(encrypted, password: password)

        #expect(try cipher.decrypt(encrypted, using: material) == document)
        #expect(try cipher.decrypt(encrypted, password: password) == document)
        #expect(recovered.document == document)
        #expect(recovered.keyMaterial == material)

        let envelope = try JSONDecoder.backup.decode(EncryptedBackup.self, from: encrypted)
        let plaintext = try JSONEncoder.backup.encode(document)
        #expect(envelope.version == 2)
        #expect(envelope.ciphertext != plaintext)
    }

    @Test("Rejects weak recovery passwords")
    func weakPassword() {
        #expect(throws: BackupCryptoError.weakPassword) {
            _ = try BackupCipher(kdfIterations: 2).makeKeyMaterial(password: "short")
        }
    }

    @Test("Rejects an incorrect recovery password")
    func incorrectPassword() throws {
        let cipher = BackupCipher(kdfIterations: 2)
        let material = try cipher.makeKeyMaterial(password: "correct horse battery staple")
        let encrypted = try cipher.encrypt(sampleDocument, using: material)

        #expect(throws: BackupCryptoError.invalidBackup) {
            _ = try cipher.decrypt(encrypted, password: "different horse battery staple")
        }
    }

    private var sampleDocument: BackupDocument {
        let folderID = UUID(uuidString: "11111111-1111-1111-1111-111111111111")!
        return BackupDocument(
            createdAt: Date(timeIntervalSince1970: 1_700_000_000),
            installationID: UUID(uuidString: "22222222-2222-2222-2222-222222222222")!,
            deviceName: "Test iPhone",
            folders: [
                BackupFolder(
                    id: folderID,
                    name: "Work",
                    createdAt: Date(timeIntervalSince1970: 1_699_999_000),
                    sortOrder: 1
                )
            ],
            items: [
                BackupItem(
                    id: UUID(uuidString: "33333333-3333-3333-3333-333333333333")!,
                    issuer: "Example",
                    accountName: "person@example.com",
                    secret: Data([1, 2, 3, 4]),
                    folderID: folderID,
                    isPinned: true,
                    sortOrder: 2,
                    digits: 6,
                    period: 30,
                    algorithm: .sha1,
                    createdAt: Date(timeIntervalSince1970: 1_700_000_100),
                    updatedAt: Date(timeIntervalSince1970: 1_700_000_200)
                )
            ]
        )
    }
}
