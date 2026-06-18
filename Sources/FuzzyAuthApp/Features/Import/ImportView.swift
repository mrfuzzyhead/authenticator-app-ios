#if !XCODE_APP_TARGET
import FuzzyAuthCore
#endif
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

struct ImportView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Query private var existingItems: [AuthItem]
    @Query private var folders: [AuthFolder]
    @State private var payload = ""
    @State private var backupPassword = ""
    @State private var drafts: [AuthItemDraft] = []
    @State private var summary = ""
    @State private var showingScanner = false
    @State private var showingBackupImporter = false
    @FocusState private var isPayloadFocused: Bool
    private let parser = OTPAUTHParser()
    private let migrationDecoder = GoogleMigrationDecoder()
    private let secretStore = KeychainService()

    var body: some View {
        NavigationStack {
            Form {
                Section("QR Payload") {
                    Button {
                        showingScanner = true
                    } label: {
                        Label("Scan QR Code", systemImage: "qrcode.viewfinder")
                    }
                    .accessibilityIdentifier("import.scanQR")
                    TextEditor(text: $payload)
                        .frame(minHeight: 120)
                        .focused($isPayloadFocused)
                        .accessibilityIdentifier("import.payload")
                    Button {
                        isPayloadFocused = false
                        parse()
                    } label: {
                        Label("Preview", systemImage: "eye")
                    }
                    .accessibilityIdentifier("import.preview")
                }

                Section("Encrypted Backup") {
                    SecureField("Backup password", text: $backupPassword)
                    Button {
                        showingBackupImporter = true
                    } label: {
                        Label("Import Backup File", systemImage: "lock.doc")
                    }
                    .disabled(backupPassword.count < 12)
                    .accessibilityIdentifier("import.backupFile")
                }

                Section("Preview") {
                    ForEach(drafts) { draft in
                        VStack(alignment: .leading) {
                            Text(draft.issuer)
                            Text(draft.accountName)
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                if !summary.isEmpty {
                    Section("Summary") {
                        Text(summary)
                            .accessibilityIdentifier("import.summary")
                    }
                }
            }
            .navigationTitle("Import")
            .fileImporter(isPresented: $showingBackupImporter, allowedContentTypes: [.json, .data]) { result in
                Task { await importBackup(result) }
            }
            .sheet(isPresented: $showingScanner) {
                NavigationStack {
                    QRScannerView { value in
                        payload = value
                        showingScanner = false
                        parse()
                    }
                    .navigationTitle("Scan QR")
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Cancel") { showingScanner = false }
                        }
                    }
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Import") {
                        isPayloadFocused = false
                        Task { await importDrafts() }
                    }
                    .disabled(drafts.isEmpty)
                    .accessibilityIdentifier("import.confirm")
                }
            }
        }
    }

    private func parse() {
        do {
            if payload.hasPrefix("otpauth-migration://") {
                drafts = try migrationDecoder.decode(payload)
            } else {
                drafts = [try parser.parse(payload)]
            }
            summary = "\(drafts.count) account\(drafts.count == 1 ? "" : "s") ready"
        } catch {
            drafts = []
            summary = "Failed to parse payload"
        }
    }

    private func importDrafts() async {
        let result = DuplicateDetector().uniqueImports(drafts, existing: existingItems)
        var failed = 0

        for draft in result.accepted {
            do {
                let secretData = try Base32.decode(draft.secret)
                let keyID = UUID().uuidString
                try await secretStore.save(secret: secretData, id: keyID)
                modelContext.insert(AuthItem(
                    issuer: draft.issuer,
                    accountName: draft.accountName,
                    secretKeyID: keyID,
                    folderID: draft.folderID,
                    isPinned: draft.isPinned,
                    digits: draft.digits,
                    period: draft.period,
                    algorithm: draft.algorithm
                ))
            } catch {
                failed += 1
            }
        }

        summary = "Imported \(result.accepted.count - failed), skipped \(result.skipped.count), failed \(failed)"
    }

    private func importBackup(_ result: Result<URL, Error>) async {
        do {
            let url = try result.get()
            let canAccess = url.startAccessingSecurityScopedResource()
            defer {
                if canAccess {
                    url.stopAccessingSecurityScopedResource()
                }
            }

            let data = try Data(contentsOf: url)
            let document = try ExportService().decrypt(data, password: backupPassword)
            try await restore(document)
        } catch {
            summary = "Backup import failed"
        }
    }

    private func restore(_ document: BackupDocument) async throws {
        let existingFolderIDs = Set(folders.map(\.id))
        for backupFolder in document.folders where !existingFolderIDs.contains(backupFolder.id) {
            modelContext.insert(AuthFolder(id: backupFolder.id, name: backupFolder.name, sortOrder: backupFolder.sortOrder))
        }

        let backupDrafts = document.items.map {
            AuthItemDraft(
                id: $0.id,
                issuer: $0.issuer,
                accountName: $0.accountName,
                secret: $0.secret,
                folderID: $0.folderID,
                isPinned: $0.isPinned,
                digits: $0.digits,
                period: $0.period,
                algorithm: $0.algorithm
            )
        }
        drafts = backupDrafts
        await importDrafts()
    }
}
