import CryptoKit
import Foundation

public struct BackupFolder: Codable, Equatable, Sendable, Identifiable {
    public var id: UUID
    public var name: String
    public var sortOrder: Int

    public init(id: UUID, name: String, sortOrder: Int) {
        self.id = id
        self.name = name
        self.sortOrder = sortOrder
    }
}

public struct BackupItem: Codable, Equatable, Sendable, Identifiable {
    public var id: UUID
    public var issuer: String
    public var accountName: String
    public var secret: String
    public var folderID: UUID?
    public var isPinned: Bool
    public var digits: Int
    public var period: Int
    public var algorithm: OTPAlgorithm

    public init(
        id: UUID,
        issuer: String,
        accountName: String,
        secret: String,
        folderID: UUID?,
        isPinned: Bool,
        digits: Int,
        period: Int,
        algorithm: OTPAlgorithm
    ) {
        self.id = id
        self.issuer = issuer
        self.accountName = accountName
        self.secret = secret
        self.folderID = folderID
        self.isPinned = isPinned
        self.digits = digits
        self.period = period
        self.algorithm = algorithm
    }
}

public struct BackupDocument: Codable, Equatable, Sendable {
    public var version: Int
    public var createdAt: Date
    public var folders: [BackupFolder]
    public var items: [BackupItem]

    public init(version: Int, createdAt: Date, folders: [BackupFolder], items: [BackupItem]) {
        self.version = version
        self.createdAt = createdAt
        self.folders = folders
        self.items = items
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

public enum ExportError: Error, Equatable {
    case weakPassword
    case invalidBackup
    case unsupportedKDF(String)
}

public struct ExportService: Sendable {
    public let kdfIterations: Int

    public init(kdfIterations: Int = 210_000) {
        self.kdfIterations = kdfIterations
    }

    public func encrypt(_ document: BackupDocument, password: String) throws -> Data {
        guard password.count >= 12 else { throw ExportError.weakPassword }
        let salt = SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) }
        let key = deriveKey(password: password, salt: salt, iterations: kdfIterations)
        let encoded = try JSONEncoder.backup.encode(document)
        let sealed = try AES.GCM.seal(encoded, using: key)
        let tag = sealed.tag
        let nonce = Data(sealed.nonce)

        let envelope = EncryptedBackup(
            version: 1,
            kdf: "PBKDF2-HMAC-SHA256",
            iterations: kdfIterations,
            salt: salt,
            nonce: nonce,
            ciphertext: sealed.ciphertext,
            tag: tag
        )
        return try JSONEncoder.backup.encode(envelope)
    }

    public func decrypt(_ data: Data, password: String) throws -> BackupDocument {
        let envelope = try JSONDecoder.backup.decode(EncryptedBackup.self, from: data)
        guard envelope.kdf == "PBKDF2-HMAC-SHA256" else {
            throw ExportError.unsupportedKDF(envelope.kdf)
        }
        let key = deriveKey(password: password, salt: envelope.salt, iterations: envelope.iterations)
        let box = try AES.GCM.SealedBox(nonce: AES.GCM.Nonce(data: envelope.nonce), ciphertext: envelope.ciphertext, tag: envelope.tag)
        let plaintext = try AES.GCM.open(box, using: key)
        return try JSONDecoder.backup.decode(BackupDocument.self, from: plaintext)
    }

    private func deriveKey(password: String, salt: Data, iterations: Int) -> SymmetricKey {
        let bytes = PBKDF2.deriveKey(
            password: Data(password.utf8),
            salt: salt,
            iterations: max(iterations, 1),
            outputByteCount: 32
        )
        return SymmetricKey(data: bytes)
    }
}

enum PBKDF2 {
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

extension JSONEncoder {
    static var backup: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }
}

extension JSONDecoder {
    static var backup: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}
