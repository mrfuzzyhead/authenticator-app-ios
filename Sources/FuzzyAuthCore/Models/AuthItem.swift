import Foundation
import SwiftData

@Model
public final class AuthItem {
    @Attribute(.unique) public var id: UUID
    public var issuer: String
    public var accountName: String
    public var secretKeyID: String
    public var folderID: UUID?
    public var isPinned: Bool
    public var sortOrder: Int = 0
    public var digits: Int
    public var period: Int
    public var algorithmRawValue: String
    public var createdAt: Date
    public var updatedAt: Date

    public init(
        id: UUID = UUID(),
        issuer: String,
        accountName: String,
        secretKeyID: String,
        folderID: UUID? = nil,
        isPinned: Bool = false,
        sortOrder: Int = 0,
        digits: Int = 6,
        period: Int = 30,
        algorithm: OTPAlgorithm = .sha1,
        createdAt: Date = .now,
        updatedAt: Date = .now
    ) {
        self.id = id
        self.issuer = issuer
        self.accountName = accountName
        self.secretKeyID = secretKeyID
        self.folderID = folderID
        self.isPinned = isPinned
        self.sortOrder = sortOrder
        self.digits = digits
        self.period = period
        self.algorithmRawValue = algorithm.rawValue
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    public var algorithm: OTPAlgorithm {
        get { OTPAlgorithm(rawValue: algorithmRawValue) ?? .sha1 }
        set { algorithmRawValue = newValue.rawValue }
    }
}

public struct AuthItemDraft: Codable, Equatable, Sendable, Identifiable {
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
        id: UUID = UUID(),
        issuer: String,
        accountName: String,
        secret: String,
        folderID: UUID? = nil,
        isPinned: Bool = false,
        digits: Int = 6,
        period: Int = 30,
        algorithm: OTPAlgorithm = .sha1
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

    public var duplicateKey: String {
        "\(issuer.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())|\(accountName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())"
    }
}
