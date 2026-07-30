#if !XCODE_APP_TARGET
import FuzzyAuthCore
#endif
import SwiftUI

struct CodeCountdownView: View {
    let code: String
    let remainingSeconds: Int
    let period: Int

    @State private var isCodeFlashed = false

    private var tone: CountdownTone {
        OTPService().countdownTone(remainingSeconds: remainingSeconds)
    }

    private var shouldFlashCode: Bool {
        tone == .critical
    }

    private var flashTaskID: String {
        shouldFlashCode ? code : "idle"
    }

    var body: some View {
        HStack(spacing: 10) {
            Text(code)
                .font(AppTheme.codeFont)
                .minimumScaleFactor(0.75)
                .monospacedDigit()
                .foregroundStyle(isCodeFlashed ? Color.gray : Color.primary)
                .contentTransition(.opacity)
                .animation(.easeInOut(duration: 0.3), value: code)
                .accessibilityLabel("Current code \(code)")

            ProgressView(value: Double(remainingSeconds), total: Double(period))
                .progressViewStyle(.circular)
                .tint(tint)
                .frame(width: 26, height: 26)
                .accessibilityLabel("Code expires in \(remainingSeconds) seconds")
        }
        .task(id: flashTaskID, runCodeFlash)
    }

    private var tint: Color {
        switch tone {
        case .normal: .accentColor
        case .warning: .authWarning
        case .critical: .authCritical
        }
    }

    @MainActor
    private func runCodeFlash() async {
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
