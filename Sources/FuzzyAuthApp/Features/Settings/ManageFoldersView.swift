#if !XCODE_APP_TARGET
import FuzzyAuthCore
#endif
import SwiftData
import SwiftUI

struct ManageFoldersView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \AuthFolder.sortOrder) private var folders: [AuthFolder]
    @State private var newFolderName = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("Create Folder") {
                    HStack {
                        TextField("Folder name", text: $newFolderName)
                        Button {
                            createFolder()
                        } label: {
                            Label("Add", systemImage: "plus.circle.fill")
                        }
                        .disabled(newFolderName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }

                Section("Folders") {
                    ForEach(FolderSorter().sortedFolders(folders)) { folder in
                        FolderEditorRow(folder: folder, deleteAction: { delete(folder) })
                    }
                }
            }
            .navigationTitle("Manage Folders")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private func createFolder() {
        let name = newFolderName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        modelContext.insert(AuthFolder(name: name, sortOrder: folders.count + 1))
        newFolderName = ""
    }

    private func delete(_ folder: AuthFolder) {
        let folderID = folder.id
        do {
            let descriptor = FetchDescriptor<AuthItem>(predicate: #Predicate { $0.folderID == folderID })
            let items = try modelContext.fetch(descriptor)
            for item in items {
                item.folderID = nil
            }
            modelContext.delete(folder)
        } catch {
            assertionFailure("Unable to delete folder: \(error)")
        }
    }
}

private struct FolderEditorRow: View {
    let folder: AuthFolder
    let deleteAction: () -> Void
    @State private var name: String = ""
    @State private var confirmingDelete = false

    var body: some View {
        HStack {
            TextField("Folder", text: $name)
                .onAppear { name = folder.name }
                .onChange(of: name) { _, newValue in
                    let trimmed = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !trimmed.isEmpty {
                        folder.name = trimmed
                    }
                }

            Button(role: .destructive) {
                confirmingDelete = true
            } label: {
                Label("Delete", systemImage: "trash")
                    .labelStyle(.iconOnly)
            }
            .confirmationDialog("Delete Folder?", isPresented: $confirmingDelete) {
                Button("Move Accounts to Unfiled", role: .destructive, action: deleteAction)
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Accounts in this folder will stay in the app and move to Unfiled.")
            }
        }
    }
}
