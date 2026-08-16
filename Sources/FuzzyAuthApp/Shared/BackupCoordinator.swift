#if !XCODE_APP_TARGET
import FuzzyAuthCore
#endif
@preconcurrency import CloudKit
import Foundation
import Observation
import OSLog
import SwiftData
#if os(iOS)
import UIKit
#endif

struct CloudBackupSnapshot: Identifiable, Equatable, Sendable {
    let id: String
    let createdAt: Date
    let installationID: UUID
    let deviceName: String
    let itemCount: Int
}

struct BackupRestoreResult: Equatable, Sendable {
    let added: Int
    let skipped: Int
    let conflicts: Int

    var summary: String {
        "Added \(added), skipped \(skipped), retained \(conflicts) conflict\(conflicts == 1 ? "" : "s")."
    }
}

enum BackupActivity: Equatable {
    case idle
    case checking
    case backingUp
    case restoring
    case success(String)
    case failure(String)

    var message: String? {
        switch self {
        case .idle: nil
        case .checking: "Checking iCloud…"
        case .backingUp: "Backing up…"
        case .restoring: "Restoring…"
        case .success(let message), .failure(let message): message
        }
    }
}

private struct BackupLocalState: Codable, Sendable {
    let installationID: UUID
    let keyMaterial: BackupKeyMaterial
    let hasCompletedInitialBackup: Bool?

    init(
        installationID: UUID,
        keyMaterial: BackupKeyMaterial,
        hasCompletedInitialBackup: Bool = false
    ) {
        self.installationID = installationID
        self.keyMaterial = keyMaterial
        self.hasCompletedInitialBackup = hasCompletedInitialBackup
    }
}

private actor BackupCredentialStore {
    private let keychain = KeychainService(service: "net.fuzzyhead.authenticator.icloud-backup")
    private let account = "backup-key-v2"

    func load() async throws -> BackupLocalState {
        let data = try await keychain.loadSecret(id: account)
        return try JSONDecoder().decode(BackupLocalState.self, from: data)
    }

    func save(_ state: BackupLocalState) async throws {
        try await keychain.save(secret: JSONEncoder().encode(state), id: account)
    }

    func delete() async throws {
        try await keychain.deleteSecret(id: account)
    }
}

private actor CloudBackupStore {
    private let container: CKContainer
    private let database: CKDatabase
    private let recordType = "EncryptedAuthenticatorBackup"
    private let zoneID = CKRecordZone.ID(
        zoneName: "AuthenticatorBackups",
        ownerName: CKCurrentUserDefaultName
    )
    private var isZoneReady = false

    init(containerIdentifier: String = "iCloud.net.fuzzyhead.authenticator") {
        container = CKContainer(identifier: containerIdentifier)
        database = container.privateCloudDatabase
    }

    func isAvailable() async -> Bool {
        (try? await container.accountStatus()) == .available
    }

    func save(
        payload: Data,
        installationID: UUID,
        deviceName: String,
        itemCount: Int
    ) async throws -> CloudBackupSnapshot {
        try await ensureZone()
        let recordID = CKRecord.ID(recordName: UUID().uuidString, zoneID: zoneID)
        let record = CKRecord(recordType: recordType, recordID: recordID)
        let createdAt = Date()
        record.encryptedValues["payload"] = payload as CKRecordValue
        record["createdAt"] = createdAt as CKRecordValue
        record["installationID"] = installationID.uuidString as CKRecordValue
        record["deviceName"] = deviceName as CKRecordValue
        record["itemCount"] = itemCount as CKRecordValue
        let saved = try await database.save(record)
        guard let snapshot = metadata(from: saved) else { throw BackupCloudError.invalidRecord }
        try await trimBackups(for: installationID, keeping: 3)
        return snapshot
    }

    func list() async throws -> [CloudBackupSnapshot] {
        let records = try await allRecords(desiredKeys: ["createdAt", "installationID", "deviceName", "itemCount"])
        return records.compactMap(metadata).sorted { $0.createdAt > $1.createdAt }
    }

    func payload(recordName: String) async throws -> Data {
        try await ensureZone()
        let recordID = CKRecord.ID(recordName: recordName, zoneID: zoneID)
        let record = try await database.record(for: recordID)
        guard let payload = record.encryptedValues["payload"] as? Data else {
            throw BackupCloudError.invalidRecord
        }
        return payload
    }

    func deleteAll() async throws {
        for record in try await allRecords(desiredKeys: []) {
            try await database.deleteRecord(withID: record.recordID)
        }
    }

    private func trimBackups(for installationID: UUID, keeping count: Int) async throws {
        let matching = try await allRecords(desiredKeys: ["createdAt", "installationID"])
            .filter { ($0["installationID"] as? String) == installationID.uuidString }
            .sorted { ($0["createdAt"] as? Date ?? .distantPast) > ($1["createdAt"] as? Date ?? .distantPast) }
        for record in matching.dropFirst(count) {
            try await database.deleteRecord(withID: record.recordID)
        }
    }

    private func allRecords(desiredKeys: [CKRecord.FieldKey]) async throws -> [CKRecord] {
        try await ensureZone()
        var records: [CKRecord] = []
        var changeToken: CKServerChangeToken?
        var moreComing: Bool
        repeat {
            let page = try await database.recordZoneChanges(
                inZoneWith: zoneID,
                since: changeToken,
                desiredKeys: desiredKeys
            )
            for result in page.modificationResultsByID.values {
                if case .success(let modification) = result,
                   modification.record.recordType == recordType {
                    records.append(modification.record)
                }
            }
            changeToken = page.changeToken
            moreComing = page.moreComing
        } while moreComing
        return records
    }

    private func ensureZone() async throws {
        guard !isZoneReady else { return }
        let zone = CKRecordZone(zoneID: zoneID)
        let result = try await database.modifyRecordZones(
            saving: [zone],
            deleting: []
        )
        guard let saveResult = result.saveResults[zoneID] else {
            throw BackupCloudError.invalidRecord
        }
        _ = try saveResult.get()
        isZoneReady = true
    }

    private func metadata(from record: CKRecord) -> CloudBackupSnapshot? {
        guard
            let createdAt = record["createdAt"] as? Date,
            let installationIDString = record["installationID"] as? String,
            let installationID = UUID(uuidString: installationIDString),
            let deviceName = record["deviceName"] as? String,
            let itemCount = record["itemCount"] as? Int
        else { return nil }
        return CloudBackupSnapshot(
            id: record.recordID.recordName,
            createdAt: createdAt,
            installationID: installationID,
            deviceName: deviceName,
            itemCount: itemCount
        )
    }
}

private enum BackupCloudError: LocalizedError {
    case invalidRecord
    case iCloudUnavailable
    case notConfigured

    var errorDescription: String? {
        switch self {
        case .invalidRecord: "The selected backup is incomplete."
        case .iCloudUnavailable: "Sign in to iCloud and try again."
        case .notConfigured: "Set up iCloud Backup first."
        }
    }
}

@MainActor
@Observable
final class BackupCoordinator {
    private(set) var isConfigured = false
    private(set) var isCloudAvailable = false
    private(set) var activity = BackupActivity.idle
    private(set) var snapshots: [CloudBackupSnapshot] = []
    private(set) var lastBackupAt: Date?
    private(set) var hasCompletedInitialBackup = false

    @ObservationIgnored private let container: ModelContainer
    @ObservationIgnored private let cloudStore: CloudBackupStore?
    @ObservationIgnored private let credentialStore = BackupCredentialStore()
    @ObservationIgnored private let secretStore = KeychainService()
    @ObservationIgnored private let cipher = BackupCipher()
    @ObservationIgnored private var scheduledTask: Task<Void, Never>?
    @ObservationIgnored private let logger = Logger(
        subsystem: "net.fuzzyhead.authenticator",
        category: "iCloudBackup"
    )

    init(container: ModelContainer) {
        self.container = container
        cloudStore = AppRuntime.isUITesting ? nil : CloudBackupStore()
    }

    func refresh() async {
        guard !AppRuntime.isUITesting, let cloudStore else { return }
        activity = .checking
        isCloudAvailable = await cloudStore.isAvailable()
        if let localState = try? await credentialStore.load() {
            isConfigured = true
            hasCompletedInitialBackup = localState.hasCompletedInitialBackup == true
        } else {
            isConfigured = false
            hasCompletedInitialBackup = false
        }
        if isCloudAvailable {
            do {
                snapshots = try await cloudStore.list()
                lastBackupAt = snapshots.first?.createdAt
                activity = .idle
            } catch {
                // A brand-new CloudKit container has no queryable record type until
                // the first backup creates it. Treat that state as an empty history;
                // an explicit backup will surface any real write error to the user.
                snapshots = []
                lastBackupAt = nil
                activity = .idle
                log(error, operation: "list backups")
            }
        } else {
            activity = .failure("iCloud is unavailable.")
        }
    }

    func setUp(password: String) async {
        do {
            guard let cloudStore else { throw BackupCloudError.iCloudUnavailable }
            guard await cloudStore.isAvailable() else { throw BackupCloudError.iCloudUnavailable }
            let cipher = cipher
            let keyMaterial = try await Task.detached(priority: .userInitiated) {
                try cipher.makeKeyMaterial(password: password)
            }.value
            let localState = BackupLocalState(installationID: UUID(), keyMaterial: keyMaterial)
            try await credentialStore.save(localState)
            isConfigured = true
            hasCompletedInitialBackup = false
            isCloudAvailable = true
            activity = .success("Recovery password set. Tap Back Up Now to create your first backup.")
        } catch {
            fail(error, operation: "set recovery password")
        }
    }

    func scheduleAutomaticBackup() {
        guard isConfigured, hasCompletedInitialBackup, !AppRuntime.isUITesting else { return }
        scheduledTask?.cancel()
        scheduledTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled else { return }
            await self?.backUpNow()
        }
    }

    func backUpNow() async {
        do {
            let localState = try await credentialStore.load()
            try await performBackup(using: localState)
            if localState.hasCompletedInitialBackup != true {
                try await credentialStore.save(BackupLocalState(
                    installationID: localState.installationID,
                    keyMaterial: localState.keyMaterial,
                    hasCompletedInitialBackup: true
                ))
            }
            hasCompletedInitialBackup = true
        } catch {
            fail(error, operation: "create backup")
        }
    }

    func restore(_ snapshot: CloudBackupSnapshot, password: String) async -> BackupRestoreResult? {
        activity = .restoring
        do {
            guard let cloudStore else { throw BackupCloudError.iCloudUnavailable }
            let data = try await cloudStore.payload(recordName: snapshot.id)
            let cipher = cipher
            let recovered = try await Task.detached(priority: .userInitiated) {
                try cipher.recover(data, password: password)
            }.value
            let result = try await merge(recovered.document)
            try await credentialStore.save(BackupLocalState(
                installationID: UUID(),
                keyMaterial: recovered.keyMaterial,
                hasCompletedInitialBackup: true
            ))
            isConfigured = true
            hasCompletedInitialBackup = true
            activity = .success(result.summary)
            scheduleAutomaticBackup()
            return result
        } catch {
            fail(error, operation: "restore backup")
            return nil
        }
    }

    func deleteBackupsAndReset() async {
        do {
            guard let cloudStore else { throw BackupCloudError.iCloudUnavailable }
            try await cloudStore.deleteAll()
            try await credentialStore.delete()
            scheduledTask?.cancel()
            snapshots = []
            lastBackupAt = nil
            isConfigured = false
            hasCompletedInitialBackup = false
            activity = .success("iCloud backups deleted.")
        } catch {
            fail(error, operation: "delete backups")
        }
    }

    private func performBackup(using localState: BackupLocalState) async throws {
        guard let cloudStore else { throw BackupCloudError.iCloudUnavailable }
        guard await cloudStore.isAvailable() else { throw BackupCloudError.iCloudUnavailable }
        activity = .backingUp
        let document = try await buildDocument(installationID: localState.installationID)
        let payload = try cipher.encrypt(document, using: localState.keyMaterial)
        _ = try await cloudStore.save(
            payload: payload,
            installationID: document.installationID,
            deviceName: document.deviceName,
            itemCount: document.items.count
        )
        snapshots = try await cloudStore.list()
        lastBackupAt = snapshots.first?.createdAt
        activity = .success("Backup complete.")
    }

    private func buildDocument(installationID: UUID) async throws -> BackupDocument {
        let context = container.mainContext
        if context.hasChanges { try context.save() }
        let folders = try context.fetch(FetchDescriptor<AuthFolder>())
        let items = try context.fetch(FetchDescriptor<AuthItem>())
        var backupItems: [BackupItem] = []
        backupItems.reserveCapacity(items.count)
        for item in items {
            let secret = try await secretStore.loadSecret(id: item.secretKeyID)
            backupItems.append(BackupItem(
                id: item.id,
                issuer: item.issuer,
                accountName: item.accountName,
                secret: secret,
                folderID: item.folderID,
                isPinned: item.isPinned,
                sortOrder: item.sortOrder,
                digits: item.digits,
                period: item.period,
                algorithm: item.algorithm,
                createdAt: item.createdAt,
                updatedAt: item.updatedAt
            ))
        }
        return BackupDocument(
            createdAt: .now,
            installationID: installationID,
            deviceName: Self.deviceName,
            folders: folders.map {
                BackupFolder(id: $0.id, name: $0.name, createdAt: $0.createdAt, sortOrder: $0.sortOrder)
            },
            items: backupItems
        )
    }

    private func merge(_ document: BackupDocument) async throws -> BackupRestoreResult {
        let context = container.mainContext
        let localFolders = try context.fetch(FetchDescriptor<AuthFolder>())
        let localItems = try context.fetch(FetchDescriptor<AuthItem>())
        var folderMap: [UUID: UUID] = [:]
        for folder in document.folders {
            if let exact = localFolders.first(where: { $0.id == folder.id }) {
                folderMap[folder.id] = exact.id
            } else if let named = localFolders.first(where: { $0.name.caseInsensitiveCompare(folder.name) == .orderedSame }) {
                folderMap[folder.id] = named.id
            } else {
                let restored = AuthFolder(id: folder.id, name: folder.name, createdAt: folder.createdAt, sortOrder: folder.sortOrder)
                context.insert(restored)
                folderMap[folder.id] = restored.id
            }
        }

        var localFingerprints: Set<Data> = []
        var localIDs = Set(localItems.map(\.id))
        var localIdentityKeys: Set<String> = []
        for item in localItems {
            if let secret = try? await secretStore.loadSecret(id: item.secretKeyID) {
                let comparable = BackupItem(
                    id: item.id,
                    issuer: item.issuer,
                    accountName: item.accountName,
                    secret: secret,
                    folderID: item.folderID,
                    isPinned: item.isPinned,
                    sortOrder: item.sortOrder,
                    digits: item.digits,
                    period: item.period,
                    algorithm: item.algorithm,
                    createdAt: item.createdAt,
                    updatedAt: item.updatedAt
                )
                localFingerprints.insert(comparable.contentFingerprint)
                localIdentityKeys.insert(comparable.identityKey)
            }
        }

        var added = 0
        var skipped = 0
        var conflicts = 0
        for item in document.items {
            if localFingerprints.contains(item.contentFingerprint) {
                skipped += 1
                continue
            }
            let isConflict = localIDs.contains(item.id) || localIdentityKeys.contains(item.identityKey)
            if isConflict { conflicts += 1 }
            let restoredID = localIDs.contains(item.id) ? UUID() : item.id
            let keyID = UUID().uuidString
            try await secretStore.save(secret: item.secret, id: keyID)
            context.insert(AuthItem(
                id: restoredID,
                issuer: item.issuer,
                accountName: item.accountName,
                secretKeyID: keyID,
                folderID: item.folderID.flatMap { folderMap[$0] },
                isPinned: item.isPinned,
                sortOrder: item.sortOrder,
                digits: item.digits,
                period: item.period,
                algorithm: item.algorithm,
                createdAt: item.createdAt,
                updatedAt: item.updatedAt
            ))
            localIDs.insert(restoredID)
            localFingerprints.insert(item.contentFingerprint)
            localIdentityKeys.insert(item.identityKey)
            added += 1
        }
        try context.save()
        return BackupRestoreResult(added: added, skipped: skipped, conflicts: conflicts)
    }

    private static var deviceName: String {
        #if os(iOS)
        UIDevice.current.name
        #else
        Host.current().localizedName ?? "Apple device"
        #endif
    }

    private func fail(_ error: any Error, operation: String) {
        log(error, operation: operation)
        activity = .failure(error.backupMessage)
    }

    private func log(_ error: any Error, operation: String) {
        let nsError = error as NSError
        let details = nsError.localizedDescription
        let userInfoKeys = nsError.userInfo.keys.map(String.init(describing:)).sorted().joined(separator: ", ")
        logger.error("Cloud backup operation '\(operation, privacy: .public)' failed [\(nsError.domain, privacy: .public):\(nsError.code)]: \(details, privacy: .public); userInfoKeys=\(userInfoKeys, privacy: .public)")
        #if DEBUG
        print("[iCloudBackup] \(operation) failed [\(nsError.domain):\(nsError.code)]: \(details); userInfoKeys=\(userInfoKeys)")
        #endif
    }
}

private extension Error {
    var backupMessage: String {
        if self is BackupCryptoError {
            return "The recovery password is incorrect or the backup is damaged."
        }
        if let cloudError = self as? CKError {
            switch cloudError.code {
            case .notAuthenticated:
                return "Sign in to iCloud to use backups."
            case .networkUnavailable, .networkFailure:
                return "iCloud could not be reached. Check your connection and try again."
            case .serviceUnavailable, .requestRateLimited:
                return "iCloud is temporarily unavailable. Try again shortly."
            case .quotaExceeded:
                return "Your iCloud storage is full. Free some space and try again."
            case .permissionFailure:
                return "iCloud denied access to the backup container. Check the app's iCloud permissions."
            case .badContainer, .missingEntitlement:
                return "The iCloud backup container is not configured for this build."
            case .serverRejectedRequest, .invalidArguments:
                return "iCloud rejected the backup format. Check the CloudKit development schema."
            default:
                return "iCloud backup failed (CloudKit error \(cloudError.code.rawValue)). Try again."
            }
        }
        if let localized = self as? LocalizedError, let description = localized.errorDescription {
            return description
        }
        let nsError = self as NSError
        return "Backup failed (\(nsError.domain), code \(nsError.code)): \(nsError.localizedDescription)"
    }
}
