import SwiftUI
import AppKit

// MARK: - Engine

struct PrivacyItem: Identifiable, Hashable, Sendable {
    var id: String { "\(owner)|\(title)" }
    let owner: String          // "Safari", "Chrome · Default", "macOS"
    let ownerBundle: String?   // app that must be closed first
    let title: String          // "Riwayat penelusuran"
    let detail: String
    let icon: String
    let urls: [URL]
    let size: Int64
    var defaultOn = true
    var adminCommand: String? = nil
}

enum PrivacyScanner {
    static func scan() -> [PrivacyItem] {
        var out: [PrivacyItem] = []
        let lib = FS.library, home = FS.home

        func add(_ owner: String, _ bundle: String?, _ title: String, _ detail: String, _ icon: String, _ paths: [URL], on: Bool = true) {
            let urls = paths.filter { FS.exists($0) }
            guard !urls.isEmpty else { return }
            out.append(PrivacyItem(owner: owner, ownerBundle: bundle, title: title, detail: detail, icon: icon, urls: urls,
                                   size: urls.reduce(0) { $0 + FS.size(of: $1) }, defaultOn: on))
        }
        func withJournals(_ u: URL) -> [URL] { [u, URL(fileURLWithPath: u.path + "-journal"), URL(fileURLWithPath: u.path + "-wal"), URL(fileURLWithPath: u.path + "-shm")] }

        // Safari
        let saf = lib.appendingPathComponent("Safari")
        add("Safari", "com.apple.Safari", L("Riwayat penelusuran"), L("Situs yang pernah dibuka"), "clock.arrow.circlepath",
            withJournals(saf.appendingPathComponent("History.db")) + [saf.appendingPathComponent("LastSession.plist")])
        add("Safari", "com.apple.Safari", L("Riwayat unduhan"), L("Daftar file yang pernah diunduh"), "arrow.down.circle",
            [saf.appendingPathComponent("Downloads.plist")])
        add("Safari", "com.apple.Safari", L("Cookie"), L("Kamu akan keluar (logout) dari semua situs"), "circle.hexagongrid.fill",
            [lib.appendingPathComponent("Containers/com.apple.Safari/Data/Library/Cookies/Cookies.binarycookies"),
             lib.appendingPathComponent("Cookies/Cookies.binarycookies")], on: false)

        // Chromium browsers, per profile
        let chromium: [(String, String, String)] = [
            (L("Chrome"), "com.google.Chrome", "Application Support/Google/Chrome"),
            (L("Edge"), "com.microsoft.edgemac", "Application Support/Microsoft Edge"),
            ("Brave", "com.brave.Browser", "Application Support/BraveSoftware/Brave-Browser"),
            ("Arc", "company.thebrowser.Browser", "Application Support/Arc/User Data"),
            ("Opera", "com.operasoftware.Opera", "Application Support/com.operasoftware.Opera"),
        ]
        for (name, bundle, root) in chromium {
            for p in FS.children(lib.appendingPathComponent(root)) where p.lastPathComponent == "Default" || p.lastPathComponent.hasPrefix("Profile ") {
                let owner = "\(name) · \(p.lastPathComponent)"
                add(owner, bundle, L("Riwayat penelusuran & unduhan"), L("Situs yang dibuka dan daftar unduhan"), "clock.arrow.circlepath",
                    withJournals(p.appendingPathComponent("History")) + [p.appendingPathComponent("Visited Links"), p.appendingPathComponent("Top Sites"),
                                                                         p.appendingPathComponent("Top Sites-journal"), p.appendingPathComponent("Shortcuts")])
                add(owner, bundle, L("Cookie"), L("Kamu akan keluar (logout) dari semua situs"), "circle.hexagongrid.fill",
                    withJournals(p.appendingPathComponent("Cookies")) + withJournals(p.appendingPathComponent("Network/Cookies")), on: false)
                add(owner, bundle, L("Sesi & tab terakhir"), L("Tab yang terbuka saat browser ditutup"), "rectangle.stack",
                    [p.appendingPathComponent("Sessions"), p.appendingPathComponent("Current Session"), p.appendingPathComponent("Last Session"),
                     p.appendingPathComponent("Current Tabs"), p.appendingPathComponent("Last Tabs")], on: false)
            }
        }

        // Firefox (bookmarks live with history in places.sqlite, so only cookies & form history)
        for p in FS.children(lib.appendingPathComponent("Application Support/Firefox/Profiles")) {
            let owner = L("Firefox · {}", p.lastPathComponent.components(separatedBy: ".").last ?? "")
            add(owner, "org.mozilla.firefox", L("Cookie"), L("Kamu akan keluar (logout) dari semua situs"), "circle.hexagongrid.fill",
                withJournals(p.appendingPathComponent("cookies.sqlite")), on: false)
            add(owner, "org.mozilla.firefox", L("Isian formulir"), L("Teks yang pernah diketik di kolom formulir"), "character.cursor.ibeam",
                withJournals(p.appendingPathComponent("formhistory.sqlite")))
        }

        // macOS
        let sfl = lib.appendingPathComponent("Application Support/com.apple.sharedfilelist")
        let recents = FS.children(sfl).filter { $0.lastPathComponent.contains("Recent") }
            + FS.children(sfl.appendingPathComponent("com.apple.LSSharedFileList.ApplicationRecentDocuments"))
        add("macOS", nil, L("Item terbaru"), L("Daftar dokumen, app & server yang baru dibuka (menu Apple › Item Terbaru)"), "clock", recents)
        add("macOS", nil, L("Riwayat Terminal"), L("Perintah yang pernah diketik di Terminal"), "terminal",
            [home.appendingPathComponent(".zsh_history"), home.appendingPathComponent(".bash_history"), home.appendingPathComponent(".zsh_sessions")], on: false)
        add("macOS", nil, L("Riwayat Quick Look"), L("Pratinjau file yang tersimpan"), "eye",
            [lib.appendingPathComponent("Application Support/Quick Look")])

        // Saved Wi-Fi networks (other than the current one)
        let current = WiFi.currentSSID()
        let dev = WiFi.device()
        for ssid in WiFi.savedNetworks() where ssid != current {
            out.append(PrivacyItem(owner: L("Jaringan Wi-Fi tersimpan"), ownerBundle: nil, title: ssid,
                                   detail: L("Mac tidak akan tersambung otomatis lagi ke jaringan ini"), icon: "wifi",
                                   urls: [], size: 0, defaultOn: false,
                                   adminCommand: "/usr/sbin/networksetup -removepreferredwirelessnetwork \(dev) '\(ssid.replacingOccurrences(of: "'", with: "'\\''"))'"))
        }
        return out
    }

    static func running(_ bundle: String?) -> Bool {
        guard let bundle else { return false }
        return !NSRunningApplication.runningApplications(withBundleIdentifier: bundle).isEmpty
    }

    /// Permanently deletes privacy data (it is not useful to keep it in the Trash).
    static func clean(_ items: [PrivacyItem]) -> (done: Int, failed: [String]) {
        var done = 0, failed: [String] = []
        for i in items where i.adminCommand == nil {
            var ok = true
            for u in i.urls where FS.exists(u) {
                if (try? FS.fm.removeItem(at: u)) == nil { ok = false }
            }
            if ok { done += 1 } else { failed.append("\(i.owner): \(i.title)") }
        }
        let admin = items.compactMap(\.adminCommand)
        if !admin.isEmpty {
            let r = Shell.run(admin.joined(separator: "; "), admin: true)
            if r.ok { done += admin.count } else { failed.append("Wi-Fi: \(r.output)") }
        }
        return (done, failed)
    }
}

// MARK: - View

@MainActor
final class PrivacyModel: ObservableObject {
    static let shared = PrivacyModel()
    @Published var items: [PrivacyItem] = []
    @Published var selection: Set<String> = []
    @Published var scanning = false
    @Published var scanned = false
    @Published var runningApps: Set<String> = []

    func scan() async {
        scanning = true
        let r = await Task.detached { PrivacyScanner.scan() }.value
        withAnimation(.spring) {
            items = r
            selection = Set(r.filter(\.defaultOn).map(\.id))
            scanning = false; scanned = true
        }
        refreshRunning()
    }
    func refreshRunning() {
        runningApps = Set(items.compactMap(\.ownerBundle).filter { PrivacyScanner.running($0) })
    }
    var groups: [(owner: String, items: [PrivacyItem])] {
        var order: [String] = []
        var map: [String: [PrivacyItem]] = [:]
        for i in items { if map[i.owner] == nil { order.append(i.owner) }; map[i.owner, default: []].append(i) }
        return order.map { ($0, map[$0]!) }
    }
    var blocked: [PrivacyItem] { items.filter { selection.contains($0.id) && runningApps.contains($0.ownerBundle ?? "") } }
}

struct PrivacyView: View {
    @EnvironmentObject var state: AppState
    @ObservedObject var m = PrivacyModel.shared
    @State private var confirm = false
    @State private var working = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if !m.scanned || m.scanning {
                Hero(module: .privacy, title: m.scanning ? L("Mencari jejak digital…") : L("Privasi"),
                     subtitle: L("Hapus jejak penelusuran: riwayat & cookie browser, daftar item terbaru, riwayat Terminal, dan jaringan Wi-Fi lama yang tersimpan."),
                     busy: m.scanning)
                HStack { Spacer(); RoundActionButton(title: L("Pindai"), busy: m.scanning) { Task { await m.scan() } }; Spacer() }
            } else {
                ModuleHeader(module: .privacy, subtitle: L("{} jejak di {} tempat", m.items.count, m.groups.count)) {
                    PillButton(title: L("Pindai ulang"), icon: "arrow.clockwise") { Task { await m.scan() } }
                }
                if !m.blocked.isEmpty {
                    let names = Set(m.blocked.compactMap(\.ownerBundle)).compactMap { b in
                        NSRunningApplication.runningApplications(withBundleIdentifier: b).first?.localizedName }
                    HStack(spacing: 10) {
                        Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Theme.amber)
                        Text(L("Tutup dulu: {}. Data browser tidak bisa dihapus selagi browsernya terbuka.", names.joined(separator: ", "))).font(.callout)
                        Spacer()
                        PillButton(title: L("Tutup sekarang"), icon: "xmark.circle") {
                            for b in Set(m.blocked.compactMap(\.ownerBundle)) {
                                NSRunningApplication.runningApplications(withBundleIdentifier: b).forEach { $0.terminate() }
                            }
                            Task { try? await Task.sleep(for: .seconds(2)); m.refreshRunning() }
                        }
                    }
                    .padding(12)
                    .background(Theme.amber.opacity(0.15), in: RoundedRectangle(cornerRadius: 12))
                }
                SelectionBar(total: m.items.count, selected: m.selection.count,
                             all: { m.selection = Set(m.items.map(\.id)) }, none: { m.selection = [] },
                             invert: { m.selection = Set(m.items.map(\.id)).subtracting(m.selection) },
                             quick: [(L("Rekomendasi"), { m.selection = Set(m.items.filter(\.defaultOn).map(\.id)) })])
                ScrollView {
                    VStack(spacing: 10) {
                        ForEach(Array(m.groups.enumerated()), id: \.element.owner) { i, g in group(g.owner, g.items).staggerIn(min(i, 10)) }
                    }
                    .padding(.bottom, 4)
                }
                HStack { Spacer()
                    RoundActionButton(title: L("Hapus"), busy: working, disabled: m.selection.isEmpty || !m.blocked.isEmpty,
                                      caption: L("{} jejak dipilih", m.selection.count)) { confirm = true }
                    Spacer() }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWorkspace.didTerminateApplicationNotification, object: NSWorkspace.shared)) { _ in
            m.refreshRunning()
        }
        .confirmationDialog(L("Hapus {} jejak secara permanen?", m.selection.count), isPresented: $confirm) {
            Button(L("Hapus permanen"), role: .destructive) {
                working = true
                let chosen = m.items.filter { m.selection.contains($0.id) }
                Task {
                    let r = await Task.detached { PrivacyScanner.clean(chosen) }.value
                    state.toast = r.failed.isEmpty ? L("{} jejak dihapus.", r.done) : L("{} dihapus · {} gagal", r.done, r.failed.count)
                    if r.failed.isEmpty { state.celebrate += 1 }
                    working = false
                    await m.scan()
                }
            }
        } message: {
            Text(L("Data privasi dihapus langsung, tidak lewat Trash. Cookie yang dihapus membuatmu keluar dari situs-situs tersebut. Bookmark & password tersimpan tidak disentuh."))
        }
    }

    private func group(_ owner: String, _ items: [PrivacyItem]) -> some View {
        let bundle = items.first?.ownerBundle
        let appURL = bundle.flatMap { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) }
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                if let appURL { Image(nsImage: IconCache.icon(appURL.path)).resizable().frame(width: 28, height: 28) }
                else { Image(systemName: owner.hasPrefix("Jaringan") ? "wifi" : "apple.logo").font(.system(size: 16)).frame(width: 28, height: 28) }
                Text(owner).font(.system(size: 14, weight: .semibold))
                if m.runningApps.contains(bundle ?? "") {
                    Text(L("sedang terbuka")).font(.system(size: 9, weight: .bold)).padding(.horizontal, 6).padding(.vertical, 2)
                        .background(Theme.amber.opacity(0.3), in: Capsule())
                }
                Spacer()
            }
            ForEach(items) { i in
                HStack(spacing: 10) {
                    Toggle("", isOn: Binding(get: { m.selection.contains(i.id) },
                                             set: { on in if on { m.selection.insert(i.id) } else { m.selection.remove(i.id) } }))
                        .toggleStyle(.checkbox).labelsHidden()
                    Image(systemName: i.icon).frame(width: 18).foregroundStyle(Module.privacy.accent)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(i.title).font(.callout)
                        Text(i.detail).font(.caption).foregroundStyle(.white.opacity(0.6))
                    }
                    Spacer()
                    if i.size > 0 { Text(i.size.bytes).font(.caption).monospacedDigit().foregroundStyle(.white.opacity(0.7)) }
                    if i.adminCommand != nil { Image(systemName: "lock.fill").font(.system(size: 9)).foregroundStyle(Theme.amber).help("Butuh password admin") }
                }
                .padding(.leading, 38)
            }
        }
        .padding(12)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.stroke))
    }
}
