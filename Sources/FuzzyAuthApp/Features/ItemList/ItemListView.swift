#if !XCODE_APP_TARGET
import FuzzyAuthCore
#endif
import SwiftData
import SwiftUI
#if os(iOS)
import UIKit
#endif

struct ItemListView: View {
    @Environment(\.modelContext) private var modelContext
    @Query private var items: [AuthItem]
    let selection: FolderSelection
    @State private var tick = Date()
    @State private var copied = false
    @State private var copiedFlash: CopiedFlash?
    @State private var editingItem: AuthItem?
    @State private var deletingItem: AuthItem?
    @State private var reorderError: String?
    private let secretStore = KeychainService()
    private let otpService = OTPService()

    var body: some View {
        List {
            if scopedItems.isEmpty {
                EmptyFolderMessage(message: emptyMessage)
                    .itemListRow(top: 24, bottom: 24)
            }

            ForEach(scopedItems) { item in
                LiveMinimalAuthItemRow(
                    item: item,
                    tick: tick,
                    isCopied: copiedFlash?.itemID == item.id,
                    copyAction: { copy(item) }
                )
                .itemListRow(top: 16, bottom: 16)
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
            .onMove(perform: moveItems)

            Color.clear
                .frame(height: 80)
                .itemListRow(top: 0, bottom: 0)
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .scrollIndicators(.hidden)
        .background(Color.authBackground.ignoresSafeArea())
        .navigationTitle(selection.title)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.large)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                EditButton()
                    .disabled(scopedItems.count < 2)
            }
        }
        #endif
        .sheet(item: $editingItem) { item in
            OTPItemEditorSheet(item: item)
        }
        .sheet(item: $deletingItem) { item in
            DeleteConfirmSheet(title: "Delete OTP", message: "Delete \(item.displayName)?") {
                modelContext.delete(item)
            }
        }
        .alert("Unable to Save Order", isPresented: Binding(
            get: { reorderError != nil },
            set: { if !$0 { reorderError = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(reorderError ?? "The new order could not be saved.")
        }
        .sensoryFeedback(.success, trigger: copied)
        .task {
            while !Task.isCancelled {
                tick = .now
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    private var scopedItems: [AuthItem] {
        let scoped = items.filter { item in
            switch selection {
            case .system(.allItems): true
            case .system(.pinned): item.isPinned
            case .system(.unfiled): item.folderID == nil
            case .folder(let id, _): item.folderID == id
            }
        }
        return FolderSorter().sortedItems(scoped)
    }

    private var emptyMessage: String {
        switch selection {
        case .system(.allItems):
            "No items yet."
        case .system(.pinned):
            "No pinned items yet."
        case .system(.unfiled):
            "No unfiled items yet."
        case .folder:
            "No items in this folder yet."
        }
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

    private func togglePin(_ item: AuthItem) {
        item.isPinned.toggle()
        item.updatedAt = .now
    }

    private func moveItems(fromOffsets source: IndexSet, toOffset destination: Int) {
        var reorderedItems = scopedItems
        reorderedItems.move(fromOffsets: source, toOffset: destination)

        for (index, item) in reorderedItems.enumerated() {
            item.sortOrder = index + 1
            item.updatedAt = .now
        }

        do {
            try modelContext.save()
        } catch {
            reorderError = error.localizedDescription
        }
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
            copiedFlash = CopiedFlash(itemID: itemID, token: token)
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
}

private struct CopiedFlash {
    let itemID: UUID
    let token: UUID
}

private struct EmptyFolderMessage: View {
    let message: String

    var body: some View {
        Text(message)
            .font(.system(size: 38, weight: .light))
            .foregroundStyle(.primary)
            .lineSpacing(8)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, minHeight: 260, alignment: .topLeading)
            .padding(.top, 0)
            .accessibilityIdentifier("itemList.empty")
    }
}

private extension View {
    func itemListRow(top: CGFloat = 13, bottom: CGFloat = 13) -> some View {
        self
            .listRowInsets(EdgeInsets(top: top, leading: 16, bottom: bottom, trailing: 16))
            .listRowSeparator(.hidden)
            .listRowBackground(Color.authBackground)
    }
}
