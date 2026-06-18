import Foundation

public struct DuplicateDetector: Sendable {
    public init() {}

    public func uniqueImports(_ drafts: [AuthItemDraft], existing: [AuthItem]) -> (accepted: [AuthItemDraft], skipped: [AuthItemDraft]) {
        var seen = Set(existing.map { duplicateKey(issuer: $0.issuer, accountName: $0.accountName) })
        var accepted: [AuthItemDraft] = []
        var skipped: [AuthItemDraft] = []

        for draft in drafts {
            if seen.contains(draft.duplicateKey) {
                skipped.append(draft)
            } else {
                seen.insert(draft.duplicateKey)
                accepted.append(draft)
            }
        }

        return (accepted, skipped)
    }

    private func duplicateKey(issuer: String, accountName: String) -> String {
        "\(issuer.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())|\(accountName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())"
    }
}
