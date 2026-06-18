import SwiftUI

enum AppTheme {
    static let cornerRadius: CGFloat = 8
    static let compactSpacing: CGFloat = 8
    static let standardSpacing: CGFloat = 16

    static var codeFont: Font {
        .system(.title2, design: .monospaced, weight: .semibold)
    }
}

extension ShapeStyle where Self == Color {
    static var authWarning: Color { .orange }
    static var authCritical: Color { .red }
}

extension View {
    @ViewBuilder
    func appInlineNavigationTitle() -> some View {
        #if os(iOS)
        navigationBarTitleDisplayMode(.inline)
        #else
        self
        #endif
    }
}
