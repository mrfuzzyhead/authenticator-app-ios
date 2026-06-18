#if !XCODE_APP_TARGET
import FuzzyAuthCore
#endif
import SwiftUI

struct AuthItemRow: View {
    let item: AuthItem
    let code: OTPCode?
    let copyAction: () -> Void
    let pinAction: () -> Void
    let moveAction: () -> Void

    var body: some View {
        Button(action: copyAction) {
            HStack(spacing: AppTheme.standardSpacing) {
                Image(systemName: item.isPinned ? "pin.fill" : "lock.shield")
                    .foregroundStyle(item.isPinned ? .yellow : .secondary)
                    .frame(width: 28)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 3) {
                    Text(item.appName)
                        .font(.headline)
                    if !item.accountDisplayName.isEmpty {
                        Text(item.accountDisplayName)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }

                Spacer(minLength: 8)

                if let code {
                    CodeCountdownView(code: code.value, remainingSeconds: code.remainingSeconds, period: code.period)
                } else {
                    Image(systemName: "exclamationmark.triangle")
                        .foregroundStyle(.authCritical)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("authItem.\(item.id.uuidString)")
        .contextMenu {
            Button(action: pinAction) {
                Label(item.isPinned ? "Unpin" : "Pin", systemImage: item.isPinned ? "pin.slash" : "pin")
            }
            Button(action: copyAction) {
                Label("Copy Code", systemImage: "doc.on.doc")
            }
            Button(action: moveAction) {
                Label("Move to Folder", systemImage: "folder")
            }
        }
        .swipeActions(edge: .leading) {
            Button(action: pinAction) {
                Label(item.isPinned ? "Unpin" : "Pin", systemImage: "pin")
            }
            .tint(.yellow)
        }
        .swipeActions(edge: .trailing) {
            Button(action: copyAction) {
                Label("Copy", systemImage: "doc.on.doc")
            }
        }
    }
}
