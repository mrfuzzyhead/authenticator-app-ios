#if !XCODE_APP_TARGET
import FuzzyAuthCore
#endif
import SwiftData
import SwiftUI

struct ExportView: View {
    @Environment(\.dismiss) private var dismiss
    @Query private var folders: [AuthFolder]
    @Query private var items: [AuthItem]
    @State private var password = ""
    @State private var status = ""
    @State private var exportData: Data?
    @State private var scope = ExportScope.all
    @State private var selectedFolderID: UUID?
    private let auth = AuthenticationService()
    private let secretStore = KeychainService()

    var body: some View {
        NavigationStack {
            Form {
                Section("Scope") {
                    Picker("Export", selection: $scope) {
                        ForEach(ExportScope.allCases) { scope in
                            Label(scope.title, systemImage: scope.systemImage).tag(scope)
                        }
                    }
                    .accessibilityIdentifier("export.scope")
                    if scope == .folder {
                        Picker("Folder", selection: $selectedFolderID) {
                            Text("Choose Folder").tag(UUID?.none)
                            ForEach(sortedFolders) { folder in
                                Text(folder.name).tag(Optional(folder.id))
                            }
                        }
                        .accessibilityIdentifier("export.folder")
                    }
                }

                Section("Encrypted Backup") {
                    SecureField("Backup password", text: $password)
                        .accessibilityIdentifier("export.password")
                    Button {
                        Task { await exportAll() }
                    } label: {
                        Label("Create Backup", systemImage: "lock.doc")
                    }
                    .disabled(!canExport)
                    .accessibilityIdentifier("export.create")
                }

                if let exportData {
                    Section {
                        ShareLink(item: exportData, preview: SharePreview("fuzzy-auth-backup.json"))
                    }
                }

                if !status.isEmpty {
                    Section {
                        Text(status)
                    }
                }
            }
            .navigationTitle("Export")
            .onAppear {
                selectedFolderID = selectedFolderID ?? sortedFolders.first?.id
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private func exportAll() async {
        do {
            if !AppRuntime.isUITesting {
                try await auth.authenticate(reason: .export)
            }
            var backupItems: [BackupItem] = []
            let scopedItems = scopedItems()
            backupItems.reserveCapacity(scopedItems.count)

            for item in scopedItems {
                let id = item.id
                let issuer = item.issuer
                let accountName = item.accountName
                let secretKeyID = item.secretKeyID
                let folderID = item.folderID
                let isPinned = item.isPinned
                let digits = item.digits
                let period = item.period
                let algorithm = item.algorithm
                let secret = try await secretStore.loadSecret(id: secretKeyID)
                backupItems.append(BackupItem(
                    id: id,
                    issuer: issuer,
                    accountName: accountName,
                    secret: Base32.encode(secret),
                    folderID: folderID,
                    isPinned: isPinned,
                    digits: digits,
                    period: period,
                    algorithm: algorithm
                ))
            }
            let document = BackupDocument(
                version: 1,
                createdAt: .now,
                folders: folders.map { BackupFolder(id: $0.id, name: $0.name, sortOrder: $0.sortOrder) },
                items: backupItems
            )
            exportData = try ExportService().encrypt(document, password: password)
            status = "Encrypted backup ready with \(backupItems.count) item\(backupItems.count == 1 ? "" : "s")"
        } catch {
            status = "Export failed"
        }
    }

    private var canExport: Bool {
        password.count >= 12 && (scope != .folder || selectedFolderID != nil)
    }

    private var sortedFolders: [AuthFolder] {
        FolderSorter().sortedFolders(folders)
    }

    private func scopedItems() -> [AuthItem] {
        switch scope {
        case .all:
            items
        case .folder:
            items.filter { $0.folderID == selectedFolderID }
        case .pinned:
            items.filter(\.isPinned)
        }
    }
}

private enum ExportScope: String, CaseIterable, Identifiable {
    case all
    case folder
    case pinned

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: "All Accounts"
        case .folder: "Folder"
        case .pinned: "Pinned Accounts"
        }
    }

    var systemImage: String {
        switch self {
        case .all: "square.grid.2x2"
        case .folder: "folder"
        case .pinned: "pin.fill"
        }
    }
}
