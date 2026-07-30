import Foundation

public struct FolderSorter: Sendable {
    public init() {}

    public func sortedFolders(_ folders: [AuthFolder]) -> [AuthFolder] {
        folders.sorted {
            $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
    }

    public func sortedItems(_ items: [AuthItem]) -> [AuthItem] {
        items.sorted {
            if $0.sortOrder != $1.sortOrder { return $0.sortOrder < $1.sortOrder }
            if $0.isPinned != $1.isPinned { return $0.isPinned && !$1.isPinned }
            let issuerCompare = $0.issuer.localizedStandardCompare($1.issuer)
            if issuerCompare != .orderedSame { return issuerCompare == .orderedAscending }
            return $0.accountName.localizedStandardCompare($1.accountName) == .orderedAscending
        }
    }
}
