#if !XCODE_APP_TARGET
import FuzzyAuthCore
#endif
import SwiftUI

struct FaceIDSetupView: View {
    let completion: () -> Void
    @State private var errorMessage: String?
    private let auth = AuthenticationService()

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Image("FuzzyAuthIcon")
                .resizable()
                .scaledToFit()
                .frame(width: 78, height: 78)
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .accessibilityHidden(true)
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
                    .padding(.bottom, 16)
            }

            Button {
                Task { await enable() }
            } label: {
                HStack(alignment: .lastTextBaseline, spacing: 14) {
                    Text("Enable Face ID to\nstart using the app")
                        .font(.system(size: 38, weight: .light))
                        .lineSpacing(8)
                        .multilineTextAlignment(.leading)
                    Image(systemName: "arrow.right")
                        .font(.system(size: 30, weight: .light))
                }
                .foregroundStyle(.primary)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("faceid.enable")
            .padding(.bottom, 34)
        }
        .padding(.horizontal, 28)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(setupBackground.ignoresSafeArea())
    }

    private func enable() async {
        do {
            if AppRuntime.isUITesting {
                completion()
                return
            }
            try await auth.authenticate(reason: .firstLaunch)
            completion()
        } catch {
            errorMessage = "Face ID must be available and enabled to use this authenticator."
        }
    }

    private var setupBackground: Color {
        #if os(iOS)
        Color(uiColor: .systemBackground)
        #elseif os(macOS)
        Color(nsColor: .windowBackgroundColor)
        #else
        Color(.background)
        #endif
    }
}
