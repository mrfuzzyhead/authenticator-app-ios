import Foundation
import Testing
@testable import FuzzyAuthCore

@Suite("Organization")
struct OrganizationTests {
    @Test("Pinned items sort first")
    func pinnedItemsSortFirst() {
        let items = [
            AuthItem(issuer: "Beta", accountName: "b", secretKeyID: "2", isPinned: false),
            AuthItem(issuer: "Alpha", accountName: "a", secretKeyID: "1", isPinned: true),
            AuthItem(issuer: "Acme", accountName: "c", secretKeyID: "3", isPinned: false)
        ]

        let sorted = FolderSorter().sortedItems(items)

        #expect(sorted.map(\.issuer) == ["Alpha", "Acme", "Beta"])
    }

    @Test("Manual code order takes precedence")
    func manualCodeOrderTakesPrecedence() {
        let items = [
            AuthItem(issuer: "Alpha", accountName: "a", secretKeyID: "1", sortOrder: 2),
            AuthItem(issuer: "Beta", accountName: "b", secretKeyID: "2", sortOrder: 1)
        ]

        let sorted = FolderSorter().sortedItems(items)

        #expect(sorted.map(\.issuer) == ["Beta", "Alpha"])
    }

    @Test("Folders sort alphabetically")
    func foldersSortAlphabetically() {
        let folders = [
            AuthFolder(name: "Zulu", sortOrder: 1),
            AuthFolder(name: "Alpha", sortOrder: 2)
        ]

        let sorted = FolderSorter().sortedFolders(folders)

        #expect(sorted.map(\.name) == ["Alpha", "Zulu"])
    }

    @Test("Duplicate detector skips existing and repeated imports")
    func duplicateDetectorSkipsDuplicates() {
        let existing = [AuthItem(issuer: "Example", accountName: "me@example.com", secretKeyID: "1")]
        let drafts = [
            AuthItemDraft(issuer: "Example", accountName: "me@example.com", secret: "JBSWY3DPEHPK3PXP"),
            AuthItemDraft(issuer: "Other", accountName: "me@example.com", secret: "JBSWY3DPEHPK3PXP"),
            AuthItemDraft(issuer: "Other", accountName: "me@example.com", secret: "JBSWY3DPEHPK3PXP")
        ]

        let result = DuplicateDetector().uniqueImports(drafts, existing: existing)

        #expect(result.accepted.count == 1)
        #expect(result.skipped.count == 2)
    }

    @Test("Duplicate detector normalizes existing item keys")
    func duplicateDetectorNormalizesExistingItemKeys() {
        let existing = [AuthItem(issuer: " Example ", accountName: " ME@example.com ", secretKeyID: "1")]
        let drafts = [
            AuthItemDraft(issuer: "example", accountName: "me@example.com", secret: "JBSWY3DPEHPK3PXP")
        ]

        let result = DuplicateDetector().uniqueImports(drafts, existing: existing)

        #expect(result.accepted.isEmpty)
        #expect(result.skipped.count == 1)
    }
}
