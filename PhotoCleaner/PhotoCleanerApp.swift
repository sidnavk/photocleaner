import SwiftUI

@main
struct PhotoCleanerApp: App {
    @StateObject private var orchestrator = ScanOrchestrator()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(orchestrator)
        }
    }
}
