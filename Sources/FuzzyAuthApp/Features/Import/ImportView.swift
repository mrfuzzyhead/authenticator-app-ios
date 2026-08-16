#if !XCODE_APP_TARGET
import FuzzyAuthCore
#endif
import SwiftData
import SwiftUI

struct ImportView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Query private var existingItems: [AuthItem]
    @State private var payload = ""
    @State private var drafts: [AuthItemDraft] = []
    @State private var summary = ""
    @State private var showingScanner = false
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

}
