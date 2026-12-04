import SwiftUI

@main
struct DjieCleanApp: App {
    @StateObject private var state = AppState()

    var body: some Scene {
        WindowGroup("Djie Clean", id: "main") {
            ContentView()
                .environmentObject(state)
                .frame(minWidth: 1020, minHeight: 660)
                .task {
                    LoginItem.setupOnFirstLaunch()
                    state.checkPermissions(presentIfMissing: true)
                    await state.refreshStats()
                }
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                    state.checkPermissions()
                }
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1160, height: 740)

        // Click the Djie Clean icon in the menu bar → live dashboard.
        MenuBarExtra {
            MenuBarDashboard().environmentObject(state)
        } label: {
            Image(systemName: "sparkles")
        }
        .menuBarExtraStyle(.window)
    }
}
