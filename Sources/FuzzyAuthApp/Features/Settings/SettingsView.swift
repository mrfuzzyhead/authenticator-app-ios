import SwiftUI

struct SettingsView: View {
    @Environment(BackupCoordinator.self) private var backup
    @Environment(\.dismiss) private var dismiss
    @State private var showingFolderManagement = false
    @State private var showingRestore = false
    @State private var showingDeleteConfirmation = false
    @State private var password = ""
    @State private var passwordConfirmation = ""

    var body: some View {
        NavigationStack {
            Form {
                backupSection
                resetBackupSection

                Section("Organisation") {
                    Button {
                        showingFolderManagement = true
                    } label: {
                        Label("Manage Folders", systemImage: "folder")
                    }
                    .accessibilityIdentifier("settings.manageFolders")
                }

                Section("About") {
                    Text("Authenticator data stays on this device unless encrypted iCloud Backup is enabled.")
                    Text("Version 1.0")
                }
            }
            .navigationTitle("Settings")
            .task { await backup.refresh() }
            .sheet(isPresented: $showingFolderManagement) {
                ManageFoldersView()
            }
            .sheet(isPresented: $showingRestore) {
                BackupRestoreView()
            }
            .confirmationDialog(
                "Delete all iCloud backups?",
                isPresented: $showingDeleteConfirmation,
                titleVisibility: .visible
            ) {
                Button("Delete Backups and Start Over", role: .destructive) {
                    Task { await backup.deleteBackupsAndReset() }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Existing backups cannot be recovered after deletion. Local authenticator codes will not be removed.")
            }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    @ViewBuilder
    private var backupSection: some View {
        if backup.isConfigured {
            Section {
                LabeledContent("Automatic Backup", value: "On")
                if let lastBackupAt = backup.lastBackupAt {
                    LabeledContent("Last Backup") {
                        Text(lastBackupAt, format: .dateTime.day().month().year().hour().minute())
                            .multilineTextAlignment(.trailing)
                    }
                } else {
                    LabeledContent("Last Backup", value: "Not yet completed")
                }

                Button {
                    Task { await backup.backUpNow() }
                } label: {
                    Label("Back Up Now", systemImage: "icloud.and.arrow.up")
                }
                .disabled(backup.activity == .backingUp)
                .accessibilityIdentifier("backup.now")

                Button {
                    showingRestore = true
                } label: {
                    Label("Restore from iCloud", systemImage: "icloud.and.arrow.down")
                }
                .disabled(backup.snapshots.isEmpty)
                .accessibilityIdentifier("backup.restore")

                activityMessage
            } header: {
                Text("iCloud Backup")
            } footer: {
                Text("The three most recent encrypted backups from each device are retained. Your recovery password is required on a new device.")
            }
        } else {
            Section {
                Label("Set a recovery password before backing up your authenticator codes.", systemImage: "lock.icloud")

                SecureField("Recovery password", text: $password)
                    .textContentType(.newPassword)
                    .accessibilityIdentifier("backup.password")
                SecureField("Confirm recovery password", text: $passwordConfirmation)
                    .textContentType(.newPassword)
                    .accessibilityIdentifier("backup.passwordConfirmation")

                if !passwordConfirmation.isEmpty, password != passwordConfirmation {
                    Text("Passwords do not match.")
                        .foregroundStyle(.red)
                }

                Button {
                    Task {
                        await backup.setUp(password: password)
                        if backup.isConfigured {
                            password = ""
                            passwordConfirmation = ""
                        }
                    }
                } label: {
                    Label("Set Recovery Password", systemImage: "key")
                }
                .disabled(password.count < 12 || password != passwordConfirmation || !backup.isCloudAvailable)
                .accessibilityIdentifier("backup.enable")

                if !backup.snapshots.isEmpty {
                    Button {
                        showingRestore = true
                    } label: {
                        Label("Restore Existing Backup", systemImage: "icloud.and.arrow.down")
                    }
                    .accessibilityIdentifier("backup.restore")
                }

                activityMessage
            } header: {
                Text("iCloud Backup")
            } footer: {
                Text("Use at least 12 characters and store this password safely. If it is forgotten, old backups must be deleted and setup started again.")
            }
        }
    }

    @ViewBuilder
    private var resetBackupSection: some View {
        if backup.isConfigured || !backup.snapshots.isEmpty {
            Section {
                Button("Delete Backups and Start Over", role: .destructive) {
                    showingDeleteConfirmation = true
                }
            } header: {
                Text("Reset iCloud Backup")
            } footer: {
                Text("This will remove all encrypted backups from iCloud. Local authenticator codes will not be removed.")
            }
        }
    }

    @ViewBuilder
    private var activityMessage: some View {
        if let message = backup.activity.message {
            Text(message)
                .foregroundStyle(backup.activity.isFailure ? Color.red : Color.secondary)
                .accessibilityIdentifier("backup.status")
        }
    }
}

private struct BackupRestoreView: View {
    @Environment(BackupCoordinator.self) private var backup
    @Environment(\.dismiss) private var dismiss
    @State private var selectedSnapshotID: String?
    @State private var password = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("Backup") {
                    Picker("Snapshot", selection: $selectedSnapshotID) {
                        Text("Choose a backup").tag(String?.none)
                        ForEach(backup.snapshots) { snapshot in
                            Text("\(snapshot.deviceName) — \(snapshot.itemCount) codes — \(snapshot.createdAt.formatted(date: .abbreviated, time: .shortened))")
                                .tag(Optional(snapshot.id))
                        }
                    }
                    SecureField("Recovery password", text: $password)
                        .textContentType(.password)
                }

                Section {
                    Button {
                        guard let snapshot = selectedSnapshot else { return }
                        Task {
                            if await backup.restore(snapshot, password: password) != nil {
                                dismiss()
                            }
                        }
                    } label: {
                        Label("Merge Backup", systemImage: "arrow.triangle.merge")
                    }
                    .disabled(selectedSnapshot == nil || password.count < 12 || backup.activity == .restoring)

                    if let message = backup.activity.message {
                        Text(message)
                            .foregroundStyle(backup.activity.isFailure ? Color.red : Color.secondary)
                    }
                } footer: {
                    Text("Local codes are preserved. Exact duplicates are skipped, and accounts with different secrets are both retained and reported as conflicts.")
                }
            }
            .navigationTitle("Restore Backup")
            .onAppear { selectedSnapshotID = backup.snapshots.first?.id }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
    }

    private var selectedSnapshot: CloudBackupSnapshot? {
        backup.snapshots.first { $0.id == selectedSnapshotID }
    }
}

private extension BackupActivity {
    var isFailure: Bool {
        if case .failure = self { true } else { false }
    }
}
