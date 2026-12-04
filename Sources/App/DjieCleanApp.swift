import SwiftUI

/// Lets AppKit callbacks open the SwiftUI main window.
@MainActor
enum WindowOpener {
    static var open: (() -> Void)?
    static var hasMainWindow: Bool {
        NSApp.windows.contains { $0.isVisible && $0.canBecomeMain && !$0.className.contains("StatusBar") && !$0.className.contains("MenuBarExtra") }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        LoginItem.setupOnFirstLaunch()
        if HealthAlerts.shared.enabled { HealthAlerts.shared.requestPermission(); SystemMonitor.shared.startBackground() }
        // macOS may restore the app with no windows (e.g. the window was closed last time). Always show it.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
            if !WindowOpener.hasMainWindow { WindowOpener.open?() }
        }
    }

    /// Dock icon clicked / app opened again while running.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !WindowOpener.hasMainWindow { WindowOpener.open?() }
        return true
    }

    /// Closing the window keeps Djie Clean in the menu bar.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}

@main
struct DjieCleanApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var state = AppState()

    var body: some Scene {
        WindowGroup(L("Djie Clean"), id: "main") {
            ContentView()
                .environmentObject(state)
                .frame(minWidth: 1020, minHeight: 660)
                .task {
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
            MenuBarLabel()
        }
        .menuBarExtraStyle(.window)
    }
}

/// The menu bar icon. It is created at launch, so it also hands `openWindow` to AppKit callbacks.
private struct MenuBarLabel: View {
    @Environment(\.openWindow) private var openWindow
    var body: some View {
        Image(systemName: "sparkles")
            .onAppear {
                WindowOpener.open = {
                    openWindow(id: "main")
                    NSApp.activate(ignoringOtherApps: true)
                }
            }
    }
}
