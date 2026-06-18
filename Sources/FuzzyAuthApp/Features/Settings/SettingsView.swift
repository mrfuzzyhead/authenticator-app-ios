import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("reauthenticationTimeout") private var timeout = 60
    let lockAction: () -> Void
    @State private var showingFolderManagement = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Security") {
                    Label("Face ID enabled", systemImage: "faceid")
                    Stepper("Timeout: \(timeout) seconds", value: $timeout, in: 15...300, step: 15)
                    Button(role: .destructive) {
                        dismiss()
                        lockAction()
                    } label: {
                        Label("Lock Now", systemImage: "lock")
                    }
                    .accessibilityIdentifier("settings.lockNow")
                }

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
