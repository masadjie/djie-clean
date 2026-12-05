import SwiftUI

/// Lets AppKit callbacks open the SwiftUI main window.
@MainActor
enum WindowOpener {
    static var open: (() -> Void)?
    static func isMain(_ w: NSWindow) -> Bool {
        w.canBecomeMain && !w.className.contains("StatusBar") && !w.className.contains("MenuBarExtra")
    }
    static var hasMainWindow: Bool { NSApp.windows.contains { $0.isVisible && isMain($0) } }
}

/// Djie Clean lives in the menu bar like a background service: closing the window (or ⌘Q) only hides it,
/// the Dock icon goes away, and the menu bar icon keeps monitoring. "Quit Djie Clean" in the menu bar quits for real.
@MainActor
enum AppLife {
    static var quitting = false

    /// Really quit (menu bar button, relaunch after an update or a language change).
    static func quit() {
        quitting = true
        NSApp.terminate(nil)
    }

    /// Show the Dock icon while a window is open, hide it when only the menu bar icon is left.
    static func syncDockIcon() {
        let want: NSApplication.ActivationPolicy = WindowOpener.hasMainWindow ? .regular : .accessory
        guard NSApp.activationPolicy() != want else { return }
        NSApp.setActivationPolicy(want)
        if want == .regular { NSApp.activate(ignoringOtherApps: true) }
    }

    /// Close every main window and keep running in the menu bar.
    static func moveToMenuBar() {
        NSApp.windows.filter { $0.isVisible && WindowOpener.isMain($0) }.forEach { $0.close() }
        syncDockIcon()
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    /// Started by "Open at Login": stay quietly in the menu bar instead of popping the window up.
    private var launchedAtLogin = false

    func applicationWillFinishLaunching(_ notification: Notification) {
        if let event = NSAppleEventManager.shared().currentAppleEvent,
           event.eventID == AEEventID(kAEOpenApplication),
           event.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem {
            launchedAtLogin = true
        }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        LoginItem.setupOnFirstLaunch()
        if HealthAlerts.shared.enabled { HealthAlerts.shared.requestPermission(); SystemMonitor.shared.startBackground() }
        let center = NotificationCenter.default
        for name in [NSWindow.willCloseNotification, NSWindow.didBecomeKeyNotification] {
            center.addObserver(forName: name, object: nil, queue: .main) { note in
                guard let w = note.object as? NSWindow, WindowOpener.isMain(w) else { return }
                // After close, the window is still listed as visible for a moment.
                DispatchQueue.main.async { MainActor.assumeIsolated { AppLife.syncDockIcon() } }
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
            if self.launchedAtLogin {
                AppLife.moveToMenuBar()
            } else if !WindowOpener.hasMainWindow {
                // macOS may restore the app with no windows (e.g. the window was closed last time). Show it.
                WindowOpener.open?()
            }
        }
    }

    /// Dock icon clicked / app opened again (Finder, Spotlight) while running in the background.
    /// SwiftUI may open a window itself, so only open one if it did not.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        NSApp.setActivationPolicy(.regular)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            if WindowOpener.hasMainWindow { NSApp.activate(ignoringOtherApps: true) } else { WindowOpener.open?() }
        }
        return true
    }

    /// Closing the window keeps Djie Clean in the menu bar.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    /// ⌘Q / Quit in the Dock hides the window and keeps the menu bar icon running.
    /// Log out, restart and shut down, and the menu bar's "Quit Djie Clean", quit for real.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        let reason = NSAppleEventManager.shared().currentAppleEvent?.attributeDescriptor(forKeyword: kAEQuitReason)
        if AppLife.quitting || reason != nil { return .terminateNow }
        AppLife.moveToMenuBar()
        return .terminateCancel
    }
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
        Image(nsImage: MenuBarIcon.image)
            .onAppear {
                WindowOpener.open = {
                    NSApp.setActivationPolicy(.regular)
                    openWindow(id: "main")
                    NSApp.activate(ignoringOtherApps: true)
                }
            }
    }
}

/// The Djie Clean mark for the menu bar: a rounded "D" with two sparkles, drawn as a template image
/// so macOS tints it for light/dark menu bars and the highlighted state.
enum MenuBarIcon {
    static let image: NSImage = {
        let img = NSImage(size: NSSize(width: 20, height: 16), flipped: false) { _ in
            NSColor.black.setFill()
            // "D": a stem with a half-round bowl and a hollow counter.
            let d = NSBezierPath()
            d.move(to: NSPoint(x: 1.5, y: 1.5))
            d.line(to: NSPoint(x: 6.8, y: 1.5))
            d.appendArc(withCenter: NSPoint(x: 6.8, y: 7.5), radius: 6, startAngle: 270, endAngle: 90)
            d.line(to: NSPoint(x: 1.5, y: 13.5))
            d.close()
            let counter = NSBezierPath()
            counter.move(to: NSPoint(x: 4.6, y: 4.4))
            counter.line(to: NSPoint(x: 6.8, y: 4.4))
            counter.appendArc(withCenter: NSPoint(x: 6.8, y: 7.5), radius: 3.1, startAngle: 270, endAngle: 90)
            counter.line(to: NSPoint(x: 4.6, y: 10.6))
            counter.close()
            d.append(counter.reversed)
            d.windingRule = .evenOdd
            d.fill()
            sparkle(NSPoint(x: 16.2, y: 11.6), 3.6).fill()
            sparkle(NSPoint(x: 17.4, y: 4.2), 2.1).fill()
            return true
        }
        img.isTemplate = true
        img.accessibilityDescription = "Djie Clean"
        return img
    }()

    /// Four-pointed star with concave sides.
    private static func sparkle(_ c: NSPoint, _ r: CGFloat) -> NSBezierPath {
        let p = NSBezierPath()
        let k = r * 0.22
        p.move(to: NSPoint(x: c.x, y: c.y + r))
        p.curve(to: NSPoint(x: c.x + r, y: c.y), controlPoint1: NSPoint(x: c.x + k, y: c.y + k), controlPoint2: NSPoint(x: c.x + k, y: c.y + k))
        p.curve(to: NSPoint(x: c.x, y: c.y - r), controlPoint1: NSPoint(x: c.x + k, y: c.y - k), controlPoint2: NSPoint(x: c.x + k, y: c.y - k))
        p.curve(to: NSPoint(x: c.x - r, y: c.y), controlPoint1: NSPoint(x: c.x - k, y: c.y - k), controlPoint2: NSPoint(x: c.x - k, y: c.y - k))
        p.curve(to: NSPoint(x: c.x, y: c.y + r), controlPoint1: NSPoint(x: c.x - k, y: c.y + k), controlPoint2: NSPoint(x: c.x - k, y: c.y + k))
        p.close()
        return p
    }
}
