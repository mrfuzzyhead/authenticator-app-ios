#if !XCODE_APP_TARGET
import FuzzyAuthCore
#endif
import SwiftData
import SwiftUI

@main
struct FuzzyAuthApp: App {
    private let container: ModelContainer
    @State private var backupCoordinator: BackupCoordinator

    init() {
        do {
            let configuration = ModelConfiguration(
                isStoredInMemoryOnly: AppRuntime.isUITesting,
                cloudKitDatabase: .none
            )
            let container = try ModelContainer(for: AuthFolder.self, AuthItem.self, configurations: configuration)
            self.container = container
            _backupCoordinator = State(initialValue: BackupCoordinator(container: container))
        } catch {
            fatalError("Unable to create SwiftData container: \(error)")
        }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .modelContainer(container)
                .environment(backupCoordinator)
        }
    }
}
