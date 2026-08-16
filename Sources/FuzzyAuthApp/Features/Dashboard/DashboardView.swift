#if !XCODE_APP_TARGET
import FuzzyAuthCore
#endif
import SwiftData
import SwiftUI
#if os(iOS)
import UIKit
#endif

struct DashboardView: View {
    @Environment(BackupCoordinator.self) private var backup
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \AuthFolder.sortOrder) private var folders: [AuthFolder]
    @Query private var items: [AuthItem]
    @State private var navigationPath: [FolderSelection] = []
    @State private var showingAddFolder = false
    @State private var showingScanner = false
    @State private var editingFolder: AuthFolder?
    @State private var deletingFolder: AuthFolder?
    @State private var editingItem: AuthItem?
    @State private var deletingItem: AuthItem?
    @State private var tick = Date()
    @State private var copied = false
    @State private var copiedFlash: DashboardCopiedFlash?
    @State private var importMessage: String?
    @State private var seededDemoData = false
    @State private var searchText = ""
    @State private var showingSettings = false
    @State private var showingBackupPrompt = false
    @AppStorage("hasShownBackupSetupPrompt") private var hasShownBackupSetupPrompt = false
    private let parser = OTPAUTHParser()
    private let migrationDecoder = GoogleMigrationDecoder()
    private let secretStore = KeychainService()
    private let otpService = OTPService()

    var body: some View {
        NavigationStack(path: $navigationPath) {
            List {
                if trimmedSearchText.isEmpty {
                    ForEach(dashboardRows) { row in
                        dashboardRowView(row)
                    }
                } else if searchResults.isEmpty {
                    SearchEmptyRow()
                        .dashboardListRow(top: 24, bottom: 24)
                } else {
                    ForEach(searchResults) { item in
                        searchResultRow(item)
                    }
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .scrollIndicators(.hidden)
            .background(Color.authBackground.ignoresSafeArea())
            .navigationDestination(for: FolderSelection.self) { selection in
                ItemListView(selection: selection)
            }
            .navigationTitle("Authenticator")
            #if os(iOS)
            .searchable(
                text: $searchText,
                placement: .navigationBarDrawer(displayMode: .always),
                prompt: "Search codes"
            )
            #else
            .searchable(text: $searchText, placement: .automatic, prompt: "Search codes")
            #endif
            #if os(iOS)
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    settingsToolbarButton
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    addFolderToolbarButton
                    addToolbarButton
                }
            }
            #else
            .toolbar {
                ToolbarItem {
                    settingsToolbarButton
                }
                ToolbarItemGroup {
                    addFolderToolbarButton
                    addToolbarButton
                }
            }
            #endif
        }
        .sheet(isPresented: $showingSettings) {
            SettingsView()
        }
        .sheet(isPresented: $showingAddFolder) {
            FolderEditorSheet(title: "Add folder", name: "") { name in
                addFolder(named: name)
            }
        }
        .sheet(item: $editingFolder) { folder in
            FolderEditorSheet(title: "Edit folder", name: folder.name) { name in
                folder.name = name
            }
        }
        .sheet(item: $deletingFolder) { folder in
            DeleteConfirmSheet(title: "Delete folder", message: "Codes in \(folder.name) will be moved out of the folder.") {
                delete(folder)
            }
        }
        .sheet(item: $editingItem) { item in
            OTPItemEditorSheet(item: item)
        }
        .sheet(item: $deletingItem) { item in
            DeleteConfirmSheet(title: "Delete OTP", message: "Delete \(item.displayName)?") {
                modelContext.delete(item)
            }
        }
        .scannerPresentation(isPresented: $showingScanner) {
            QRScannerScreen { payload in
                showingScanner = false
                Task { await importPayload(payload) }
            } closeAction: {
                showingScanner = false
            }
        }
        .alert("QR Code", isPresented: Binding(
            get: { importMessage != nil },
            set: { if !$0 { importMessage = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(importMessage ?? "")
        }
        .alert("Protect Your Codes", isPresented: $showingBackupPrompt) {
            Button("Set Up iCloud Backup") {
                showingSettings = true
            }
            Button("Not Now", role: .cancel) {}
        } message: {
            Text("Create an encrypted automatic backup so your authenticator codes can be recovered if this device is lost or replaced.")
        }
        .sensoryFeedback(.success, trigger: copied)
        .task {
            await backup.refresh()
            backup.scheduleAutomaticBackup()
            promptForBackupIfNeeded()
            await seedScreenshotDemoIfNeeded()
            while !Task.isCancelled {
                tick = .now
                try? await Task.sleep(for: .seconds(1))
            }
        }
        .task(id: backupDataFingerprint) {
            backup.scheduleAutomaticBackup()
        }
        .onChange(of: items.count) { oldCount, newCount in
            if oldCount == 0, newCount > 0 {
                promptForBackupIfNeeded()
            }
        }
    }

    private var pinnedItems: [AuthItem] {
        FolderSorter().sortedItems(items.filter(\.isPinned))
    }

    private var trimmedSearchText: String {
        searchText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var searchResults: [AuthItem] {
        guard !trimmedSearchText.isEmpty else { return [] }
        return FolderSorter().sortedItems(items.filter {
            $0.issuer.localizedCaseInsensitiveContains(trimmedSearchText)
                || $0.accountName.localizedCaseInsensitiveContains(trimmedSearchText)
        })
    }

    private var dashboardRows: [DashboardRow] {
        var rows = pinnedItems.map(DashboardRow.pinned)
        rows.append(contentsOf: FolderSorter().sortedFolders(folders).map(DashboardRow.folder))
        rows.append(.unfiled(hasItems: hasUnfiledItems))
        rows.append(.spacer)
        return rows
    }

    @ViewBuilder
    private func dashboardRowView(_ row: DashboardRow) -> some View {
        switch row {
        case .pinned(let item):
            LiveMinimalAuthItemRow(
                item: item,
                tick: tick,
                isCopied: copiedFlash?.itemID == item.id,
                copyAction: { copy(item) }
            )
                .dashboardListRow()
                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                    Button {
                        deletingItem = item
                    } label: {
                        Label("Delete", systemImage: "trash")
                    }
                    .tint(.red)

                    Button {
                        editingItem = item
                    } label: {
                        Label("Edit", systemImage: "pencil")
                    }
                    .tint(.blue)

                    Button {
                        unpin(item)
                    } label: {
                        Label("Unpin", systemImage: "pin.slash")
                    }
                    .tint(.yellow)
                }

        case .folder(let folder):
            NavigationLink(value: FolderSelection.folder(folder.id, folder.name)) {
                FolderRow(name: folder.name)
            }
            .buttonStyle(.plain)
            .dashboardListRow()
            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                    Button {
                        deletingFolder = folder
                    } label: {
                        Label("Delete", systemImage: "trash")
                    }
                    .tint(.red)

                Button {
                    editingFolder = folder
                } label: {
                    Label("Edit", systemImage: "pencil")
                }
                .tint(.blue)
            }

        case .unfiled(let hasItems):
            NavigationLink(value: FolderSelection.system(.unfiled)) {
                FolderRow(name: SystemFolder.unfiled.title)
            }
            .buttonStyle(.plain)
            .dashboardListRow()
            .disabled(!hasItems)
            .opacity(hasItems ? 1 : 0)

        case .spacer:
            Color.clear
                .frame(height: 80)
                .dashboardListRow(top: 0, bottom: 0)
        }
    }

    private func addFolder(named name: String) {
        modelContext.insert(AuthFolder(name: name, sortOrder: folders.count + 1))
    }

    private func togglePin(_ item: AuthItem) {
        item.isPinned.toggle()
        item.updatedAt = .now
    }

    private func delete(_ folder: AuthFolder) {
        let folderID = folder.id
        do {
            let descriptor = FetchDescriptor<AuthItem>(predicate: #Predicate { $0.folderID == folderID })
            let folderItems = try modelContext.fetch(descriptor)
            for item in folderItems {
                item.folderID = nil
            }
        } catch {
            assertionFailure("Unable to unfile folder items: \(error)")
        }
        modelContext.delete(folder)
    }

    private func copy(_ item: AuthItem) {
        Task {
            guard let code = try? await generatedCode(for: item) else { return }
            #if os(iOS)
            let flashToken = await MainActor.run {
                UIPasteboard.general.string = code.value
                let flashToken = flashCopiedItem(item.id)
                copied.toggle()
                return flashToken
            }
            try? await Task.sleep(for: .milliseconds(120))
            await MainActor.run {
                fadeCopiedItem(item.id, token: flashToken)
            }
            try? await Task.sleep(for: .seconds(15))
            await MainActor.run {
                if UIPasteboard.general.string == code.value {
                    UIPasteboard.general.string = ""
                }
            }
            #endif
        }
    }

    private func unpin(_ item: AuthItem) {
        item.isPinned = false
        item.updatedAt = .now
    }

    private func generatedCode(for item: AuthItem) async throws -> OTPCode {
        let secret = try await secretStore.loadSecret(id: item.secretKeyID)
        return try otpService.code(secret: secret, at: tick, digits: item.digits, period: item.period, algorithm: item.algorithm)
    }

    @MainActor
    private func flashCopiedItem(_ itemID: UUID) -> UUID {
        let token = UUID()
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            copiedFlash = DashboardCopiedFlash(itemID: itemID, token: token)
        }
        return token
    }

    @MainActor
    private func fadeCopiedItem(_ itemID: UUID, token: UUID) {
        guard copiedFlash?.itemID == itemID, copiedFlash?.token == token else { return }
        withAnimation(.easeOut(duration: 2)) {
            copiedFlash = nil
        }
    }

    @MainActor
    private func importPayload(_ payload: String) async {
        do {
            let drafts = try drafts(from: payload)
            let result = DuplicateDetector().uniqueImports(drafts, existing: items)
            var imported = 0
            for draft in result.accepted {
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
                imported += 1
            }
            try modelContext.save()
            if imported > 0 {
                navigationPath = [.system(.unfiled)]
            }
            importMessage = "Imported \(imported), skipped \(result.skipped.count)."
        } catch {
            importMessage = "This QR code could not be imported."
        }
    }

    private func drafts(from payload: String) throws -> [AuthItemDraft] {
        if payload.hasPrefix("otpauth-migration://") {
            return try migrationDecoder.decode(payload)
        }
        return [try parser.parse(payload)]
    }

    private var hasUnfiledItems: Bool {
        items.contains { $0.folderID == nil }
    }

    private func seedScreenshotDemoIfNeeded() async {
        guard AppRuntime.isScreenshotDemo, !seededDemoData, items.isEmpty else { return }
        seededDemoData = true

        let personal = AuthFolder(name: "Personal", sortOrder: 1)
        modelContext.insert(personal)

        let demos: [(String, String, UUID?, Bool)] = [
            ("Fuzzyhead", "brad@fuzzyhead.net", personal.id, true),
            ("GitHub", "bradley", nil, false),
            ("Stripe", "fuzzyhead", nil, false)
        ]

        for demo in demos {
            do {
                let keyID = UUID().uuidString
                try await secretStore.save(secret: Base32.decode("JBSWY3DPEHPK3PXP"), id: keyID)
                modelContext.insert(AuthItem(
                    issuer: demo.0,
                    accountName: demo.1,
                    secretKeyID: keyID,
                    folderID: demo.2,
                    isPinned: demo.3
                ))
            } catch {
                assertionFailure("Unable to seed screenshot demo account: \(error)")
            }
        }
    }

    private var addToolbarButton: some View {
        Button {
            showingScanner = true
        } label: {
            Image(systemName: "plus")
        }
        .accessibilityLabel("Add QR Code")
        .accessibilityIdentifier("toolbar.add")
    }

    private var addFolderToolbarButton: some View {
        Button {
            showingAddFolder = true
        } label: {
            Image(systemName: "folder.badge.plus")
        }
        .accessibilityLabel("Add Folder")
        .accessibilityIdentifier("dashboard.newFolder")
    }

    private var settingsToolbarButton: some View {
        Button {
            showingSettings = true
        } label: {
            Image(systemName: "gearshape")
        }
        .accessibilityLabel("Settings")
        .accessibilityIdentifier("toolbar.settings")
    }

    private var backupDataFingerprint: String {
        let folderState = folders
            .map { "\($0.id.uuidString)|\($0.name)|\($0.sortOrder)" }
            .sorted()
            .joined(separator: ";")
        let itemState = items
            .map {
                "\($0.id.uuidString)|\($0.issuer)|\($0.accountName)|\($0.secretKeyID)|\($0.folderID?.uuidString ?? "")|\($0.isPinned)|\($0.sortOrder)|\($0.digits)|\($0.period)|\($0.algorithmRawValue)|\($0.updatedAt.timeIntervalSince1970)"
            }
            .sorted()
            .joined(separator: ";")
        return folderState + "#" + itemState
    }

    private func promptForBackupIfNeeded() {
        guard
            !AppRuntime.isUITesting,
            !backup.isConfigured,
            !items.isEmpty,
            !hasShownBackupSetupPrompt
        else { return }
        hasShownBackupSetupPrompt = true
        showingBackupPrompt = true
    }

    private func searchResultRow(_ item: AuthItem) -> some View {
        LiveMinimalAuthItemRow(
            item: item,
            tick: tick,
            isCopied: copiedFlash?.itemID == item.id,
            copyAction: { copy(item) }
        )
        .dashboardListRow()
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button {
                deletingItem = item
            } label: {
                Label("Delete", systemImage: "trash")
            }
            .tint(.red)

            Button {
                editingItem = item
            } label: {
                Label("Edit", systemImage: "pencil")
            }
            .tint(.blue)

            Button {
                togglePin(item)
            } label: {
                Label(item.isPinned ? "Unpin" : "Pin", systemImage: item.isPinned ? "pin.slash" : "pin")
            }
            .tint(.yellow)
        }
    }
}

private struct DashboardCopiedFlash {
    let itemID: UUID
    let token: UUID
}

private extension View {
    func dashboardListRow(top: CGFloat = 13, bottom: CGFloat = 13) -> some View {
        self
            .listRowInsets(EdgeInsets(top: top, leading: 16, bottom: bottom, trailing: 16))
            .listRowSeparator(.hidden)
            .listRowBackground(Color.authBackground)
    }
}

enum FolderSelection: Hashable {
    case system(SystemFolder)
    case folder(UUID, String)

    var title: String {
        switch self {
        case .system(let folder): folder.title
        case .folder(_, let name): name
        }
    }
}

struct AppHeader: View {
    let addAction: () -> Void

    var body: some View {
        HStack(alignment: .top) {
            Text("Authenticator")
                .font(.system(size: 58, weight: .black))
                .lineLimit(2)
                .minimumScaleFactor(0.72)
            Spacer()
            Button(action: addAction) {
                Image(systemName: "plus")
                    .font(.system(size: 38, weight: .regular))
                    .foregroundStyle(.primary)
                    .frame(width: 56, height: 56)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("toolbar.add")
        }
    }
}

private enum DashboardRow: Identifiable {
    case pinned(AuthItem)
    case folder(AuthFolder)
    case unfiled(hasItems: Bool)
    case spacer

    var id: String {
        switch self {
        case .pinned(let item): "pinned-\(item.id.uuidString)"
        case .folder(let folder): "folder-\(folder.id.uuidString)"
        case .unfiled: "system-unfiled"
        case .spacer: "dashboard-spacer"
        }
    }
}

private struct FolderRow: View {
    let name: String

    var body: some View {
        HStack(spacing: 18) {
            Text(name)
                .font(.system(size: 24, weight: .bold))
                .lineLimit(1)
                .minimumScaleFactor(0.78)
            Spacer(minLength: 0)
        }
        .contentShape(Rectangle())
    }
}

private struct SearchEmptyRow: View {
    var body: some View {
        Text("No matching codes")
            .font(.system(size: 28, weight: .light))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, minHeight: 160, alignment: .topLeading)
            .accessibilityIdentifier("search.empty")
    }
}
