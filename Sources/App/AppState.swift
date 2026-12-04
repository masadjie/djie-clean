import Foundation
import SwiftUI

@MainActor
final class AppState: ObservableObject {
    @Published var stats = SystemStats()
    @Published var hasFullDiskAccess = Permissions.hasFullDiskAccess()

    @Published var junk: [CleanItem] = []
    @Published var junkSelection: Set<String> = []
    @Published var junkScanning = false
    @Published var junkScanned = false

    @Published var largeFiles: [LargeFile] = []
    @Published var largeSelection: Set<String> = []
    @Published var largeScanning = false
    @Published var largeScanned = false
    @Published var largeMinMB = 100

    @Published var deep: [DeepItem] = []
    @Published var deepSelection: Set<String> = []
    @Published var deepScanning = false
    @Published var deepScanned = false

    @Published var apps: [AppInfo] = []
    @Published var appsScanning = false

    @Published var startup: [StartupItem] = []
    @Published var trash: (bytes: Int64, count: Int)?

    @Published var toast: String?
    @Published var freedThisSession: Int64 = 0 {
        didSet {
            let d = freedThisSession - oldValue
            if d > 0 { UserDefaults.standard.set(Self.totalFreed + d, forKey: "totalFreed") }
        }
    }
    /// Everything Djie Clean has freed on this Mac, across launches.
    static var totalFreed: Int64 { Int64(UserDefaults.standard.integer(forKey: "totalFreed")) }
    @Published var showPermissions = false
    @Published var requestedModule: Module?
    @Published var trashEmptying = false
    @Published var trashProgress: (done: Int, total: Int) = (0, 0)
    @Published var trashFailures: [TrashBin.Failure] = []
    @Published var celebrate = 0

    // Smart Care (dashboard) flow
    @Published var carePhase: CarePhase = .idle
    @Published var careActive: CareTask?
    @Published var careSelected: Set<CareTask> = [.junk]
    @Published var careFinished: Set<CareTask> = []
    @Published var careFreed: [CareTask: Int64] = [:]
    @Published var permissionAlert: PermissionKind?
    @Published var smartScanning = false
    @Published var smartScanned = false

    var junkSelectedItems: [CleanItem] { junk.filter { junkSelection.contains($0.id) } }
    var junkSelectedSize: Int64 { junkSelectedItems.reduce(0) { $0 + $1.size } }
    var junkTotal: Int64 { junk.reduce(0) { $0 + $1.size } }
    var suspiciousApps: [AppInfo] { apps.filter { $0.sign.suspicious } }

    func refreshStats() async {
        stats = await Task.detached { SystemStats.read() }.value
        hasFullDiskAccess = Permissions.hasFullDiskAccess()
        trash = await Task.detached { TrashBin.size() }.value
    }

    func scanJunk() async {
        junkScanning = true
        junk = await Task.detached { JunkScanner.scan() }.value
        junkSelection = Set(junk.map(\.id))
        junkScanning = false; junkScanned = true
    }

    func scanLarge() async {
        largeScanning = true
        let min = Int64(largeMinMB) * 1_000_000
        largeFiles = await Task.detached { LargeFileScanner.scan(minBytes: min) }.value
        largeSelection = []
        largeScanning = false; largeScanned = true
    }

    func scanApps() async {
        appsScanning = true
        apps = await Task.detached { AppScanner.scan() }.value
        appsScanning = false
    }

    func scanStartup() async {
        startup = await Task.detached { StartupScanner.scan() }.value
    }

    /// Smart Scan: everything at once.
    func smartScan() async {
        smartScanning = true
        defer { smartScanning = false; smartScanned = true }
        async let a: Void = scanJunk()
        async let b: Void = scanApps()
        async let c: Void = scanStartup()
        async let d: Void = refreshStats()
        _ = await (a, b, c, d)
    }

    func runCareScan() async {
        withAnimation(.spring(response: 0.5, dampingFraction: 0.8)) { carePhase = .scanning; careFinished = []; careFreed = [:] }
        for task in CareTask.allCases {
            withAnimation(.spring(response: 0.55, dampingFraction: 0.78)) { careActive = task }
            let start = Date()
            switch task {
            case .junk: await scanJunk()
            case .security: await scanStartup(); await scanApps()
            case .trash: await refreshStats()
            case .apps: if apps.isEmpty { await scanApps() }
            case .large: await scanLarge()
            }
            let elapsed = Date().timeIntervalSince(start)
            if elapsed < 1.6 { try? await Task.sleep(for: .seconds(1.6 - elapsed)) }
            withAnimation(.spring) { _ = careFinished.insert(task) }
        }
        withAnimation(.spring(response: 0.6, dampingFraction: 0.8)) {
            careActive = nil
            carePhase = .results
            careSelected = junkTotal > 0 ? [.junk] : []
        }
    }

    func runCareTasks() async {
        withAnimation(.spring) { carePhase = .running; careFinished = [] }
        for task in CareTask.allCases where careSelected.contains(task) {
            withAnimation(.spring(response: 0.55, dampingFraction: 0.78)) { careActive = task }
            switch task {
            case .junk:
                let before = junkSelectedSize
                await cleanJunk()
                careFreed[.junk] = before
            case .trash:
                let before = trash?.bytes ?? 0
                await emptyTrash()
                careFreed[.trash] = max(0, before - (trash?.bytes ?? 0))
            default: break
            }
            try? await Task.sleep(for: .seconds(0.9))
            withAnimation(.spring) { _ = careFinished.insert(task) }
        }
        withAnimation(.spring(response: 0.6, dampingFraction: 0.8)) { careActive = nil; carePhase = .done }
    }

    var deepSelectedItems: [DeepItem] { deep.filter { deepSelection.contains($0.id) } }
    var deepSelectedSize: Int64 { deepSelectedItems.reduce(0) { $0 + $1.size } }
    var deepTotal: Int64 { deep.reduce(0) { $0 + $1.size } }

    func scanDeep() async {
        deepScanning = true
        let items = await Task.detached { DeepScanner.scan() }.value
        withAnimation(.spring) {
            deep = items
            deepSelection = Set(items.filter(\.safe).map(\.id))
            deepScanning = false; deepScanned = true
        }
    }

    func cleanDeep() async {
        let items = deepSelectedItems.map(\.asCleanItem)
        let r = await Task.detached { Cleaner.trash(items) }.value
        report(r)
        await scanDeep()
        await refreshStats()
    }

    func cleanJunk() async {
        let items = junkSelectedItems
        let r = await Task.detached { Cleaner.trash(items) }.value
        report(r)
        await scanJunk()
        await refreshStats()
    }

    func trashLarge() async {
        let items = largeFiles.filter { largeSelection.contains($0.id) }
            .map { CleanItem(name: $0.url.lastPathComponent, urls: [$0.url], size: $0.size, kind: nil) }
        let r = await Task.detached { Cleaner.trash(items) }.value
        report(r)
        largeFiles.removeAll { largeSelection.contains($0.id) && !r.failed.contains(FS.pretty($0.url)) }
        largeSelection = []
        await refreshStats()
    }

    func uninstall(_ app: AppInfo, leftovers: [CleanItem]) async {
        let appItem = CleanItem(name: app.name, urls: [app.url], size: app.size, kind: nil)
        let items = [appItem] + leftovers.filter { !$0.needsAdmin }
        let r = await Task.detached { Cleaner.trash(items) }.value
        report(r)
        await scanApps()
        await refreshStats()
    }

    /// Uninstall several apps at once. Admin-owned leftovers are removed in one go behind
    /// macOS's own password prompt.
    func uninstallMany(_ apps: [AppInfo]) async -> (done: Int, failed: [String]) {
        var items: [CleanItem] = []
        var admin: [URL] = []
        for app in apps {
            let a = app
            let left = await Task.detached { AppScanner.leftovers(for: a) }.value
            items.append(CleanItem(name: app.name, urls: [app.url], size: app.size, kind: nil))
            items += left.filter { !$0.needsAdmin }
            admin += left.filter(\.needsAdmin).map { $0.urls[0] }
        }
        // quit running apps first so their files can move
        for app in apps { if let b = app.bundleID { NSRunningApplication.runningApplications(withBundleIdentifier: b).forEach { $0.terminate() } } }
        try? await Task.sleep(for: .milliseconds(800))
        let list = items
        let r = await Task.detached { Cleaner.trash(list) }.value
        if !admin.isEmpty {
            let q = { (u: URL) in "'" + u.path.replacingOccurrences(of: "'", with: "'\\''") + "'" }
            let unload = admin.filter { $0.path.hasPrefix("/Library/LaunchDaemons/") }.map { "launchctl bootout system \(q($0)) 2>/dev/null" }
            let cmd = (unload + ["rm -rf " + admin.map(q).joined(separator: " ")]).joined(separator: "; ")
            _ = await Task.detached { Shell.run(cmd, admin: true) }.value
        }
        report(r)
        await scanApps()
        await refreshStats()
        let failedApps = apps.filter { FS.exists($0.url) }.map(\.name)
        return (apps.count - failedApps.count, failedApps)
    }

    func emptyTrash() async {
        guard let items = await Task.detached(operation: { TrashBin.items() }).value, !items.isEmpty else { return }
        let before = trash?.bytes ?? 0
        trashEmptying = true
        trashProgress = (0, items.count)
        var failures: [TrashBin.Failure] = []
        for (i, u) in items.enumerated() {
            if let f = await Task.detached(operation: { TrashBin.remove(u) }).value { failures.append(f) }
            withAnimation(.easeOut(duration: 0.2)) { trashProgress = (i + 1, items.count) }
        }
        if !failures.isEmpty {
            // Hand the stubborn ones to Finder, which can ask for an admin password.
            let finderError = await Task.detached { TrashBin.emptyWithFinder() }.value
            let left = Set((await Task.detached { TrashBin.items() }.value ?? []).map(\.lastPathComponent))
            failures = failures.filter { left.contains($0.name) }
            if let finderError, !failures.isEmpty {
                failures.append(TrashBin.Failure(name: L("Finder"), reason: finderError))
            }
        }
        trashEmptying = false
        await refreshStats()
        let freed = max(0, before - (trash?.bytes ?? 0))
        freedThisSession += freed
        trashFailures = failures
        if failures.isEmpty {
            toast = L("Tempat Sampah kosong. {} dilegakan.", freed.bytes)
            celebrate += 1
        } else {
            toast = L("{} dilegakan. {} item belum bisa dihapus.", freed.bytes, failures.count)
        }
    }

    /// Re-checks permissions; opens the onboarding sheet on first launch if something required is missing.
    func checkPermissions(presentIfMissing: Bool = false) {
        hasFullDiskAccess = Permissions.hasFullDiskAccess()
        if presentIfMissing && !hasFullDiskAccess { showPermissions = true }
    }

    private func report(_ r: Cleaner.Result) {
        if r.freed > 0 && r.failed.isEmpty { celebrate += 1 }
        if r.deniedApp { permissionAlert = .appManagement }
        else if r.denied && !hasFullDiskAccess { permissionAlert = .fullDisk }
        freedThisSession += r.freed
        toast = r.failed.isEmpty
            ? L("{} dipindahkan ke Trash.", r.freed.bytes)
            : L("{} dipindahkan ke Trash. {} item gagal (butuh izin).", r.freed.bytes, r.failed.count)
    }
}
