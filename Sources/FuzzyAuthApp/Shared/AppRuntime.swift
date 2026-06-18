import Foundation

enum AppRuntime {
    static var isUITesting: Bool {
        #if DEBUG
        ProcessInfo.processInfo.arguments.contains("--ui-testing")
        #else
        false
        #endif
    }

    static var shouldResetState: Bool {
        #if DEBUG
        ProcessInfo.processInfo.arguments.contains("--reset-state")
        #else
        false
        #endif
    }

    static var isScreenshotDemo: Bool {
        #if DEBUG
        ProcessInfo.processInfo.arguments.contains("--screenshot-demo")
        #else
        false
        #endif
    }
}
