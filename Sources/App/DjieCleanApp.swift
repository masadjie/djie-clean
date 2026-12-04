import SwiftUI

@main
struct DjieCleanApp: App {
    @StateObject private var state = AppState()

    var body: some Scene {
        WindowGroup("Djie Clean") {
            ContentView()
                .environmentObject(state)
                .frame(minWidth: 960, minHeight: 620)
                .task {
                    state.checkPermissions(presentIfMissing: true)
                    await state.refreshStats()
                }
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                    state.checkPermissions()
                }
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1100, height: 700)
    }
}
