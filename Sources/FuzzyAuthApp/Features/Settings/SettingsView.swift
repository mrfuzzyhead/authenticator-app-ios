import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var showingFolderManagement = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Data") {
                    Label("Import backup", systemImage: "square.and.arrow.down")
                    Label("Export backup", systemImage: "square.and.arrow.up")
                }

                Section("Organisation") {
                    Button {
                        showingFolderManagement = true
                    } label: {
                        Label("Manage Folders", systemImage: "folder")
                    }
                    .accessibilityIdentifier("settings.manageFolders")
                }

                Section("About") {
                    Text("Fully offline. Secrets are stored only in Keychain.")
                    Text("Version 1.0")
                }
            }
            .navigationTitle("Settings")
            .sheet(isPresented: $showingFolderManagement) {
                ManageFoldersView()
            }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}
