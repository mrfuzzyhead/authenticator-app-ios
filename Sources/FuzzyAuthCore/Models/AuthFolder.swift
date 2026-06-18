import Foundation
import SwiftData

@Model
public final class AuthFolder {
    @Attribute(.unique) public var id: UUID
    public var name: String
    public var createdAt: Date
    public var sortOrder: Int

    public init(id: UUID = UUID(), name: String, createdAt: Date = .now, sortOrder: Int = 0) {
        self.id = id
        self.name = name
        self.createdAt = createdAt
        self.sortOrder = sortOrder
    }
}

public enum SystemFolder: String, CaseIterable, Identifiable, Sendable {
    case allItems
    case pinned
    case unfiled

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .allItems: "All Items"
        case .pinned: "Pinned"
        case .unfiled: "Other"
        }
    }
}
