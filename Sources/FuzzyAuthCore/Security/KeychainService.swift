import Foundation
import Security

public enum KeychainError: Error, Equatable {
    case notFound
    case invalidData
    case status(OSStatus)
}

public protocol SecretStore: Sendable {
    func save(secret: Data, id: String) async throws
    func loadSecret(id: String) async throws -> Data
    func deleteSecret(id: String) async throws
}

public actor InMemorySecretStore: SecretStore {
    private var storage: [String: Data] = [:]

    public init() {}

    public func save(secret: Data, id: String) async throws {
        storage[id] = secret
    }

    public func loadSecret(id: String) async throws -> Data {
        guard let data = storage[id] else { throw KeychainError.notFound }
        return data
    }

    public func deleteSecret(id: String) async throws {
        storage.removeValue(forKey: id)
    }
}

public actor KeychainService: SecretStore {
    private let service: String

    public init(service: String = "net.fuzzyhead.authenticator.secrets") {
        self.service = service
    }

    public func save(secret: Data, id: String) async throws {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: id
        ]

        SecItemDelete(query as CFDictionary)

        let attributes: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: id,
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
            kSecValueData as String: secret
        ]

        let status = SecItemAdd(attributes as CFDictionary, nil)
        guard status == errSecSuccess else { throw KeychainError.status(status) }
    }

    public func loadSecret(id: String) async throws -> Data {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: id,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]

        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status != errSecItemNotFound else { throw KeychainError.notFound }
        guard status == errSecSuccess else { throw KeychainError.status(status) }
        guard let data = result as? Data else { throw KeychainError.invalidData }
        return data
    }

    public func deleteSecret(id: String) async throws {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: id
        ]
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw KeychainError.status(status) }
    }
}
