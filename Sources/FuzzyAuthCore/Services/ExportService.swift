import CryptoKit
import Foundation

public struct BackupFolder: Codable, Equatable, Sendable, Identifiable {
    public var id: UUID
    public var name: String
    public var createdAt: Date
    public var sortOrder: Int

    public init(id: UUID, name: String, createdAt: Date, sortOrder: Int) {
        self.id = id
        self.name = name
        self.createdAt = createdAt
        self.sortOrder = sortOrder
    }
}

public struct BackupItem: Codable, Equatable, Sendable, Identifiable {
    public var id: UUID
    public var issuer: String
    public var accountName: String
    public var secret: Data
    public var folderID: UUID?
    public var isPinned: Bool
    public var sortOrder: Int
    public var digits: Int
    public var period: Int
    public var algorithm: OTPAlgorithm
    public var createdAt: Date
    public var updatedAt: Date

    public init(
        id: UUID,
        issuer: String,
        accountName: String,
        secret: Data,
        folderID: UUID?,
        isPinned: Bool,
        sortOrder: Int,
        digits: Int,
        period: Int,
        algorithm: OTPAlgorithm,
        createdAt: Date,
        updatedAt: Date
    ) {
        self.id = id
        self.issuer = issuer
        self.accountName = accountName
        self.secret = secret
        self.folderID = folderID
        self.isPinned = isPinned
        self.sortOrder = sortOrder
        self.digits = digits
        self.period = period
        self.algorithm = algorithm
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    public var identityKey: String {
        "\(issuer.normalizedBackupIdentity)|\(accountName.normalizedBackupIdentity)"
    }

    public var contentFingerprint: Data {
        var input = secret
        input.append(Data("|\(digits)|\(period)|\(algorithm.rawValue)".utf8))
        return Data(SHA256.hash(data: input))
    }
}

public struct BackupDocument: Codable, Equatable, Sendable {
    public var version: Int
    public var createdAt: Date
    public var installationID: UUID
    public var deviceName: String
    public var folders: [BackupFolder]
    public var items: [BackupItem]

    public init(
        version: Int = 2,
        createdAt: Date,
        installationID: UUID,
        deviceName: String,
        folders: [BackupFolder],
        items: [BackupItem]
    ) {
        self.version = version
        self.createdAt = createdAt
        self.installationID = installationID
        self.deviceName = deviceName
        self.folders = folders
        self.items = items
    }
}

public struct BackupKeyMaterial: Codable, Equatable, Sendable {
    public var salt: Data
    public var key: Data
    public var iterations: Int

    public init(salt: Data, key: Data, iterations: Int) {
        self.salt = salt
        self.key = key
        self.iterations = iterations
    }
}

public struct EncryptedBackup: Codable, Equatable, Sendable {
    public var version: Int
    public var kdf: String
    public var iterations: Int
    public var salt: Data
    public var nonce: Data
    public var ciphertext: Data
    public var tag: Data

    public init(version: Int, kdf: String, iterations: Int, salt: Data, nonce: Data, ciphertext: Data, tag: Data) {
        self.version = version
        self.kdf = kdf
        self.iterations = iterations
        self.salt = salt
        self.nonce = nonce
        self.ciphertext = ciphertext
        self.tag = tag
    }
}

public enum BackupCryptoError: Error, Equatable {
    case weakPassword
    case invalidBackup
    case unsupportedVersion(Int)
    case unsupportedKDF(String)
}

public struct BackupCipher: Sendable {
    public let kdfIterations: Int

    public init(kdfIterations: Int = 600_000) {
        self.kdfIterations = kdfIterations
    }

    public func makeKeyMaterial(password: String) throws -> BackupKeyMaterial {
        guard password.count >= 12 else { throw BackupCryptoError.weakPassword }
        let salt = SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) }
        return BackupKeyMaterial(
            salt: salt,
            key: deriveKey(password: password, salt: salt, iterations: kdfIterations),
            iterations: kdfIterations
        )
    }

    public func encrypt(_ document: BackupDocument, using material: BackupKeyMaterial) throws -> Data {
        let encoded = try JSONEncoder.backup.encode(document)
        let sealed = try AES.GCM.seal(encoded, using: SymmetricKey(data: material.key))
        let envelope = EncryptedBackup(
            version: 2,
            kdf: "PBKDF2-HMAC-SHA256",
            iterations: material.iterations,
            salt: material.salt,
            nonce: Data(sealed.nonce),
            ciphertext: sealed.ciphertext,
            tag: sealed.tag
        )
        return try JSONEncoder.backup.encode(envelope)
    }

    public func decrypt(_ data: Data, password: String) throws -> BackupDocument {
        try recover(data, password: password).document
    }

    public func recover(_ data: Data, password: String) throws -> (document: BackupDocument, keyMaterial: BackupKeyMaterial) {
        guard password.count >= 12 else { throw BackupCryptoError.weakPassword }
        let envelope = try JSONDecoder.backup.decode(EncryptedBackup.self, from: data)
        guard envelope.version == 2 else { throw BackupCryptoError.unsupportedVersion(envelope.version) }
        guard envelope.kdf == "PBKDF2-HMAC-SHA256" else {
            throw BackupCryptoError.unsupportedKDF(envelope.kdf)
        }
        let key = deriveKey(password: password, salt: envelope.salt, iterations: envelope.iterations)
        let document = try open(envelope, key: key)
        return (
            document,
            BackupKeyMaterial(salt: envelope.salt, key: key, iterations: envelope.iterations)
        )
    }

    public func decrypt(_ data: Data, using material: BackupKeyMaterial) throws -> BackupDocument {
        let envelope = try JSONDecoder.backup.decode(EncryptedBackup.self, from: data)
        guard envelope.version == 2 else { throw BackupCryptoError.unsupportedVersion(envelope.version) }
        guard envelope.salt == material.salt else { throw BackupCryptoError.invalidBackup }
        return try open(envelope, key: material.key)
    }

    private func open(_ envelope: EncryptedBackup, key: Data) throws -> BackupDocument {
        do {
            let box = try AES.GCM.SealedBox(
                nonce: AES.GCM.Nonce(data: envelope.nonce),
                ciphertext: envelope.ciphertext,
                tag: envelope.tag
            )
            let plaintext = try AES.GCM.open(box, using: SymmetricKey(data: key))
            return try JSONDecoder.backup.decode(BackupDocument.self, from: plaintext)
        } catch {
            throw BackupCryptoError.invalidBackup
        }
    }

    private func deriveKey(password: String, salt: Data, iterations: Int) -> Data {
        PBKDF2.deriveKey(
            password: Data(password.utf8),
            salt: salt,
            iterations: max(iterations, 1),
            outputByteCount: 32
        )
    }
}

private enum PBKDF2 {
    static func deriveKey(password: Data, salt: Data, iterations: Int, outputByteCount: Int) -> Data {
        let hashByteCount = SHA256.byteCount
        let blockCount = Int(ceil(Double(outputByteCount) / Double(hashByteCount)))
        var derived = Data()
        derived.reserveCapacity(blockCount * hashByteCount)

        for blockIndex in 1...blockCount {
            var saltBlock = salt
            var index = UInt32(blockIndex).bigEndian
            saltBlock.append(Data(bytes: &index, count: MemoryLayout<UInt32>.size))
            var previous = hmacSHA256(key: password, data: saltBlock)
            var output = previous
            if iterations > 1 {
                for _ in 2...iterations {
                    previous = hmacSHA256(key: password, data: previous)
                    xor(previous, into: &output)
                }
            }
            derived.append(output)
        }
        return derived.prefix(outputByteCount)
    }

    private static func hmacSHA256(key: Data, data: Data) -> Data {
        let key = SymmetricKey(data: key)
        return Data(HMAC<SHA256>.authenticationCode(for: data, using: key))
    }

    private static func xor(_ value: Data, into target: inout Data) {
        for index in target.indices {
            target[index] ^= value[index]
        }
    }
}

public extension JSONEncoder {
    static var backup: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        return encoder
    }
}

public extension JSONDecoder {
    static var backup: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}

private extension String {
    var normalizedBackupIdentity: String {
        trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }
}
