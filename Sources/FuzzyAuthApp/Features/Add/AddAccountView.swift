#if !XCODE_APP_TARGET
import FuzzyAuthCore
#endif
import SwiftData
import SwiftUI

struct AddAccountView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Query private var folders: [AuthFolder]
    @State private var issuer = ""
    @State private var accountName = ""
    @State private var secret = ""
    @State private var folderID: UUID?
    @State private var digits = 6
    @State private var period = 30
    @State private var algorithm = OTPAlgorithm.sha1
    @State private var errorMessage: String?
    private let secretStore = KeychainService()

    var body: some View {
        NavigationStack {
            Form {
                Section("Code") {
                    TextField("App", text: $issuer)
                        .accessibilityIdentifier("add.issuer")
                    TextField("Account", text: $accountName)
                        .accessibilityIdentifier("add.accountName")
                    TextField("Secret", text: $secret)
                        .privacySensitive()
                        .accessibilityIdentifier("add.secret")
                }

                Section("Options") {
                    Picker("Folder", selection: $folderID) {
                        Text("Unfiled").tag(UUID?.none)
                        ForEach(FolderSorter().sortedFolders(folders)) { folder in
                            Text(folder.name).tag(Optional(folder.id))
                        }
                    }
                    .accessibilityIdentifier("add.folder")
                    Picker("Algorithm", selection: $algorithm) {
                        ForEach(OTPAlgorithm.allCases) { value in
                            Text(value.rawValue).tag(value)
                        }
                    }
                    .accessibilityIdentifier("add.algorithm")
                    Stepper("Digits: \(digits)", value: $digits, in: 6...8)
                    Stepper("Period: \(period)s", value: $period, in: 15...90, step: 15)
                }

                if let errorMessage {
                    Section {
                        Text(errorMessage)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle("Add Account")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        Task { await save() }
                    }
                    .accessibilityIdentifier("add.save")
                }
            }
        }
    }

    private func save() async {
        do {
            let secretData = try Base32.decode(secret)
            let keyID = UUID().uuidString
            try await secretStore.save(secret: secretData, id: keyID)
            let item = AuthItem(
                issuer: issuer.trimmingCharacters(in: .whitespacesAndNewlines),
                accountName: accountName.trimmingCharacters(in: .whitespacesAndNewlines),
                secretKeyID: keyID,
                folderID: folderID,
                digits: digits,
                period: period,
                algorithm: algorithm
            )
            modelContext.insert(item)
            dismiss()
        } catch {
            errorMessage = "Check the secret and try again."
        }
    }
}
