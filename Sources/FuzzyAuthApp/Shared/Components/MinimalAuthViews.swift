#if !XCODE_APP_TARGET
import FuzzyAuthCore
#endif
import SwiftData
import SwiftUI

struct AuthListSurface<Content: View, BottomContent: View>: View {
    let content: Content
    let bottomContent: BottomContent

    init(@ViewBuilder content: () -> Content, @ViewBuilder bottomContent: () -> BottomContent) {
        self.content = content()
        self.bottomContent = bottomContent()
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                content
            }
            .padding(.horizontal, 28)
            .padding(.top, 54)
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(minHeight: 780, alignment: .topLeading)
        }
        .scrollIndicators(.hidden)
        .background(Color.authBackground.ignoresSafeArea())
        .safeAreaInset(edge: .bottom) {
            HStack {
                bottomContent
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 28)
            .padding(.bottom, 32)
            .padding(.top, 16)
            .background(Color.authBackground)
        }
    }
}

struct LiveMinimalAuthItemRow: View {
    let item: AuthItem
    let tick: Date
    var isCopied = false
    var copyAction: () -> Void = {}
    @State private var code: OTPCode?
    @State private var isCodeFlashed = false
    private let secretStore = KeychainService()
    private let otpService = OTPService()

    var body: some View {
        Button(action: copyAction) {
            VStack(alignment: .leading, spacing: 8) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(item.appName)
                        .font(.system(size: 23, weight: .bold))
                        .foregroundColor(isCopied ? .gray : .primary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.78)

                    if !item.accountDisplayName.isEmpty {
                        Text(item.accountDisplayName)
                            .font(.system(size: 15, weight: .regular))
                            .foregroundColor(isCopied ? .gray : .secondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.82)
                    }
                }

                Text(formattedCode)
                    .font(.system(size: 48, weight: .light, design: .default))
                    .foregroundColor(isCopied || isCodeFlashed ? .gray : .primary)
                    .tracking(9)
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
                    .contentTransition(.opacity)
                    .animation(.easeInOut(duration: 0.3), value: formattedCode)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("authItem.\(item.id.uuidString)")
        .task(id: Int(tick.timeIntervalSince1970)) {
            await refresh()
        }
        .task(id: codeFlashTaskID) {
            await flashCodeIfNeeded()
        }
    }

    private var formattedCode: String {
        guard let value = code?.value else { return "--- ---" }
        let midpoint = value.index(value.startIndex, offsetBy: min(3, value.count))
        return "\(value[..<midpoint]) \(value[midpoint...])"
    }

    private var shouldFlashCode: Bool {
        guard let code else { return false }
        return otpService.countdownTone(remainingSeconds: code.remainingSeconds) == .critical
    }

    private var codeFlashTaskID: String {
        guard shouldFlashCode, let value = code?.value else { return "idle" }
        return value
    }

    private func refresh() async {
        do {
            let secret = try await secretStore.loadSecret(id: item.secretKeyID)
            code = try otpService.code(
                secret: secret,
                at: tick,
                digits: item.digits,
                period: item.period,
                algorithm: item.algorithm
            )
        } catch {
            code = nil
        }
    }

    @MainActor
    private func flashCodeIfNeeded() async {
        guard shouldFlashCode else {
            isCodeFlashed = false
            return
        }

        isCodeFlashed = false

        while !Task.isCancelled {
            withAnimation(.easeInOut(duration: 0.35)) {
                isCodeFlashed.toggle()
            }
            try? await Task.sleep(for: .milliseconds(450))
        }
    }
}

struct FolderEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    @State private var name: String
    let save: (String) -> Void
    @FocusState private var isFocused: Bool

    init(title: String, name: String, save: @escaping (String) -> Void) {
        self.title = title
        self._name = State(initialValue: name)
        self.save = save
    }

    var body: some View {
        BottomSheetShell(title: title) {
            TextField("Folder name", text: $name)
                .font(.system(size: 25, weight: .regular))
                .textFieldStyle(.plain)
                .submitLabel(.done)
                .focused($isFocused)
                .padding(.horizontal, 32)
                .frame(height: 74)
                .background(
                    RoundedRectangle(cornerRadius: 32, style: .continuous)
                        .stroke(.primary, lineWidth: 1.2)
                )
                .onSubmit(performSave)
        } closeAction: {
            dismiss()
        } confirmAction: {
            performSave()
        }
        .presentationDetents([.height(250), .medium])
        .presentationDragIndicator(.hidden)
        .onAppear { isFocused = true }
    }

    private func performSave() {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        save(trimmed)
        dismiss()
    }
}

struct OTPItemEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \AuthFolder.sortOrder) private var folders: [AuthFolder]
    let item: AuthItem
    @State private var issuer: String
    @State private var accountName: String
    @State private var folderID: UUID?

    init(item: AuthItem) {
        self.item = item
        self._issuer = State(initialValue: item.issuer)
        self._accountName = State(initialValue: item.accountName)
        self._folderID = State(initialValue: item.folderID)
    }

    var body: some View {
        BottomSheetShell(title: "Edit Account") {
            VStack(spacing: 16) {
                SheetTextField(title: "App", text: $issuer)
                SheetTextField(title: "Account", text: $accountName)
                FolderPickerField(folders: folders, selection: $folderID)
            }
        } closeAction: {
            dismiss()
        } confirmAction: {
            saveAndDismiss()
        }
        .presentationDetents([.height(370), .medium])
        .presentationDragIndicator(.hidden)
    }

    @MainActor
    private func saveAndDismiss() {
        let nextIssuer = issuer.trimmingCharacters(in: .whitespacesAndNewlines)
        let nextAccountName = accountName.trimmingCharacters(in: .whitespacesAndNewlines)
        let nextFolderID = folderID

        dismiss()

        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(250))
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                item.issuer = nextIssuer
                item.accountName = nextAccountName
                item.folderID = nextFolderID
                item.updatedAt = .now
            }
        }
    }
}

struct DeleteConfirmSheet: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    let message: String
    let deleteAction: () -> Void

    var body: some View {
        BottomSheetShell(title: title, content: {
            Text(message)
                .font(.system(size: 21, weight: .regular))
                .lineLimit(nil)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.bottom, 12)
            Button(role: .destructive) {
                deleteAction()
                dismiss()
            } label: {
                Text("Delete")
                    .font(.system(size: 24, weight: .bold))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(SheetPrimaryButtonStyle())
        }, closeAction: {
            dismiss()
        }, confirmAction: nil)
        .presentationDetents([.height(280), .medium])
        .presentationDragIndicator(.hidden)
    }
}

struct QRScannerScreen: View {
    let completion: (String) -> Void
    let closeAction: () -> Void

    var body: some View {
        ZStack(alignment: .topTrailing) {
            QRScannerView(completion: completion)
                .ignoresSafeArea()

            Button(action: closeAction) {
                Image(systemName: "xmark")
                    .font(.system(size: 32, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 72, height: 72)
                    .background(.black.opacity(0.22), in: Circle())
            }
            .buttonStyle(.plain)
            .padding(.top, 12)
            .padding(.trailing, 16)
            .accessibilityIdentifier("scanner.close")
        }
        .background(Color.gray.ignoresSafeArea())
    }
}

private struct BottomSheetShell<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content
    let closeAction: () -> Void
    let confirmAction: (() -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 28) {
            HStack(alignment: .center) {
                Text(title)
                    .font(.largeTitle.bold())
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
                Spacer()
                Button(action: closeAction) {
                    Image(systemName: "xmark")
                        .font(.system(size: 30, weight: .bold))
                        .foregroundStyle(.primary)
                        .frame(width: 52, height: 52)
                }
                .buttonStyle(.plain)
            }

            content

            if let confirmAction {
                Button(action: confirmAction) {
                    Text("Save")
                        .font(.system(size: 22, weight: .bold))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(SheetPrimaryButtonStyle())
            }
        }
        .padding(.horizontal, 36)
        .padding(.top, 42)
        .padding(.bottom, 22)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color.authBackground)
    }
}

private struct SheetPrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(.white)
            .padding(.horizontal, 24)
            .frame(height: 58)
            .background(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(.black.opacity(configuration.isPressed ? 0.78 : 1))
            )
    }
}

private struct SheetTextField: View {
    let title: String
    @Binding var text: String

    var body: some View {
        TextField(title, text: $text)
            .font(.system(size: 21, weight: .regular))
            .textFieldStyle(.plain)
            .padding(.horizontal, 24)
            .frame(height: 58)
            .background(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .stroke(.primary, lineWidth: 1.1)
            )
    }
}

private struct FolderPickerField: View {
    let folders: [AuthFolder]
    @Binding var selection: UUID?

    var body: some View {
        Menu {
            Button("No folder") {
                selection = nil
            }
            ForEach(FolderSorter().sortedFolders(folders)) { folder in
                Button(folder.name) {
                    selection = folder.id
                }
            }
        } label: {
            HStack(spacing: 12) {
                Text(selectedName)
                    .font(.system(size: 21, weight: .regular))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.78)

                Spacer(minLength: 16)

                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(.primary)
            }
            .padding(.horizontal, 24)
            .frame(height: 58)
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .stroke(.primary, lineWidth: 1.1)
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Folder")
        .accessibilityValue(selectedName)
    }

    private var selectedName: String {
        guard let selection else { return "No folder" }
        return folders.first { $0.id == selection }?.name ?? "No folder"
    }
}

extension AuthItem {
    var displayName: String {
        appName
    }

    var appName: String {
        issuer.isEmpty ? accountName : issuer
    }

    var accountDisplayName: String {
        issuer.isEmpty ? "" : accountName
    }
}

extension ShapeStyle where Self == Color {
    static var authBackground: Color {
        #if os(iOS)
        Color(uiColor: .systemBackground)
        #elseif os(macOS)
        Color(nsColor: .windowBackgroundColor)
        #else
        Color(.background)
        #endif
    }
}

extension View {
    @ViewBuilder
    func scannerPresentation<Content: View>(
        isPresented: Binding<Bool>,
        @ViewBuilder content: @escaping () -> Content
    ) -> some View {
        #if os(iOS)
        fullScreenCover(isPresented: isPresented, content: content)
        #else
        sheet(isPresented: isPresented, content: content)
        #endif
    }
}
