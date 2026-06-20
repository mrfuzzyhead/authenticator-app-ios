#if !XCODE_APP_TARGET
import FuzzyAuthCore
#endif
import SwiftUI

struct RootView: View {
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("faceIDEnabled") private var faceIDEnabled = false
    @AppStorage("reauthenticationTimeout") private var timeout = 60
    @State private var isUnlocked = false
    @State private var backgroundedAt: Date?

    var body: some View {
        Group {
            if !faceIDEnabled {
                FaceIDSetupView { faceIDEnabled = true; isUnlocked = true }
            } else if !isUnlocked {
                LockedView { isUnlocked = true }
            } else {
                DashboardView(lockAction: { isUnlocked = false })
            }
        }
        .onAppear {
            if AppRuntime.shouldResetState {
                faceIDEnabled = false
                isUnlocked = false
                backgroundedAt = nil
            }
        }
        .onChange(of: scenePhase) { _, newPhase in
            switch newPhase {
            case .background:
                backgroundedAt = .now
            case .active:
                if let backgroundedAt,
                   Date().timeIntervalSince(backgroundedAt) >= Double(timeout) {
                    isUnlocked = false
                }
                backgroundedAt = nil
            default:
                break
            }
        }
    }
}

private struct LockedView: View {
    let unlock: () -> Void
    var authenticateOnAppear = true
    @State private var errorMessage: String?
    private let auth = AuthenticationService()

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            AppIconMark()
                .padding(.top, 54)
                .padding(.bottom, 18)

            Text("Fuzzy\nAuthenticator")
                .font(.system(size: 58, weight: .black))
                .lineLimit(2)
                .minimumScaleFactor(0.72)

            Spacer()

            if let errorMessage {
                Text(errorMessage)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.bottom, 16)
            }

            Button {
                Task { await authenticate() }
            } label: {
                VStack(alignment: .leading, spacing: 18) {
                    Image(systemName: "faceid")
                        .font(.system(size: 54, weight: .light))
                        .foregroundStyle(.primary)
                        .accessibilityHidden(true)

                    HStack(alignment: .lastTextBaseline, spacing: 14) {
                        Text("Unlock with\nFace ID")
                            .font(.system(size: 38, weight: .light))
                            .lineSpacing(8)
                            .multilineTextAlignment(.leading)

                        Image(systemName: "arrow.right")
                            .font(.system(size: 30, weight: .light))
                            .accessibilityHidden(true)
                    }
                }
                .foregroundStyle(.primary)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("lock.unlock")
            .padding(.bottom, 34)
        }
        .padding(.horizontal, 28)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(Color.authBackground.ignoresSafeArea())
        .task {
            guard authenticateOnAppear else { return }
            await authenticate()
        }
    }

    private func authenticate() async {
        do {
            if AppRuntime.isUITesting {
                unlock()
                return
            }
            try await auth.authenticate(reason: .coldLaunch)
            unlock()
        } catch {
            errorMessage = "Face ID is required before codes can be shown."
        }
    }
}

private struct AppIconMark: View {
    var body: some View {
        Image("FuzzyAuthIcon")
            .resizable()
            .scaledToFit()
            .frame(width: 78, height: 78)
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .accessibilityHidden(true)
    }
}

#Preview("Locked Auth") {
    LockedView(unlock: {}, authenticateOnAppear: false)
}
