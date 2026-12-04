import SwiftUI
import AppKit

// MARK: - Engine

struct AppUpdate: Identifiable, Hashable, Sendable {
    enum Source: String, Sendable { case appStore = "App Store", sparkle = "Situs pembuat", brew = "Homebrew" }
    var id: String { app.path }
    let app: URL
    let name: String
    let current: String
    let latest: String
    let source: Source
    var storeURL: URL? = nil
    var brewToken: String? = nil
    var notes: String? = nil
}

enum UpdateChecker {
    /// a < b ?
    static func older(_ a: String, _ b: String) -> Bool {
        let pa = a.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }
        let pb = b.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }
        for i in 0..<max(pa.count, pb.count) {
            let x = i < pa.count ? pa[i] : 0, y = i < pb.count ? pb[i] : 0
            if x != y { return x < y }
        }
        return false
    }

    static func check(progress: @escaping @Sendable (String) -> Void) async -> [AppUpdate] {
        var apps: [URL] = []
        for dir in [URL(fileURLWithPath: "/Applications"), FS.home.appendingPathComponent("Applications")] {
            apps += FS.children(dir).filter { $0.pathExtension == "app" }
        }
        let own = Bundle.main.bundleURL.standardizedFileURL.path
        apps = apps.filter { $0.standardizedFileURL.path != own }

        var out: [AppUpdate] = []
        await withTaskGroup(of: AppUpdate?.self) { g in
            var running = 0
            var it = apps.makeIterator()
            func next() -> Bool {
                guard let a = it.next() else { return false }
                g.addTask { await checkOne(a) }
                return true
            }
            while running < 10, next() { running += 1 }
            var done = 0
            for await r in g {
                done += 1
                if done % 5 == 0 { progress(L("Memeriksa {}/{} aplikasi…", done, apps.count)) }
                if let r { out.append(r) }
                _ = next()
            }
        }
        // Homebrew casks (only those not already found)
        if Shell.exists("brew") {
            progress(L("Memeriksa Homebrew…"))
            let r = Shell.run("brew outdated --cask --greedy --json=v2")
            if let d = r.output.data(using: .utf8), let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
               let casks = j["casks"] as? [[String: Any]] {
                for c in casks {
                    guard let token = c["name"] as? String, let latest = c["current_version"] as? String else { continue }
                    let installed = (c["installed_versions"] as? [String])?.first ?? "?"
                    if out.contains(where: { $0.name.lowercased().replacingOccurrences(of: " ", with: "-") == token }) { continue }
                    out.append(AppUpdate(app: URL(fileURLWithPath: "/Applications"), name: token, current: installed, latest: latest,
                                         source: .brew, brewToken: token))
                }
            }
        }
        return out.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    private static func checkOne(_ app: URL) async -> AppUpdate? {
        guard let b = Bundle(url: app), let id = b.bundleIdentifier,
              let ver = b.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String else { return nil }
        let name = (b.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String) ?? app.deletingPathExtension().lastPathComponent
        let fromStore = FS.exists(app.appendingPathComponent("Contents/_MASReceipt/receipt"))
        if fromStore {
            guard let url = URL(string: "https://itunes.apple.com/lookup?bundleId=\(id)&entity=macSoftware"),
                  let (d, _) = try? await URLSession.shared.data(from: url),
                  let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
                  let r = (j["results"] as? [[String: Any]])?.first,
                  let latest = r["version"] as? String, older(ver, latest) else { return nil }
            let track = r["trackId"].map { "\($0)" } ?? ""
            return AppUpdate(app: app, name: name, current: ver, latest: latest, source: .appStore,
                             storeURL: URL(string: "macappstore://apps.apple.com/app/id\(track)"), notes: r["releaseNotes"] as? String)
        }
        if let feed = b.object(forInfoDictionaryKey: "SUFeedURL") as? String, let url = URL(string: feed), url.scheme == "https" {
            var req = URLRequest(url: url); req.timeoutInterval = 8
            guard let (d, _) = try? await URLSession.shared.data(for: req) else { return nil }
            let latest = AppcastParser.latest(d)
            guard let latest, older(ver, latest) else { return nil }
            return AppUpdate(app: app, name: name, current: ver, latest: latest, source: .sparkle)
        }
        return nil
    }
}

/// Reads the highest version in a Sparkle appcast.
final class AppcastParser: NSObject, XMLParserDelegate {
    private var versions: [String] = []
    private var text = ""

    static func latest(_ data: Data) -> String? {
        let p = AppcastParser()
        let x = XMLParser(data: data); x.delegate = p; x.parse()
        return p.versions.max { UpdateChecker.older($0, $1) }
    }
    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String] = [:]) {
        text = ""
        if name == "enclosure" {
            if let v = attributes["sparkle:shortVersionString"] ?? attributes["sparkle:version"] { versions.append(v) }
        }
    }
    func parser(_ parser: XMLParser, foundCharacters string: String) { text += string }
    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
        if name == "sparkle:shortVersionString" { versions.append(text.trimmingCharacters(in: .whitespacesAndNewlines)) }
    }
}

// MARK: - View

@MainActor
final class UpdaterModel: ObservableObject {
    static let shared = UpdaterModel()
    @Published var updates: [AppUpdate] = []
    @Published var checking = false
    @Published var checked = false
    @Published var status = ""
    @Published var upgrading: Set<String> = []

    func check() async {
        checking = true; status = L("Mengumpulkan aplikasi…")
        let r = await UpdateChecker.check { s in Task { @MainActor in UpdaterModel.shared.status = s } }
        withAnimation(.spring) { updates = r; checking = false; checked = true }
    }

    func update(_ u: AppUpdate) {
        switch u.source {
        case .appStore: if let s = u.storeURL { NSWorkspace.shared.open(s) }
        case .sparkle: NSWorkspace.shared.open(u.app)   // Sparkle apps offer the update themselves on launch
        case .brew:
            upgrading.insert(u.id)
            Task {
                let token = u.brewToken ?? u.name
                let r = await Task.detached { Shell.run("brew upgrade --cask \(token)") }.value
                upgrading.remove(u.id)
                if r.ok { withAnimation { updates.removeAll { $0.id == u.id } } }
            }
        }
    }
}

struct UpdaterView: View {
    @ObservedObject var m = UpdaterModel.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if !m.checked || m.checking {
                Hero(module: .updater, title: m.checking ? L("Mencari versi baru…") : L("Pembaruan Aplikasi"),
                     subtitle: m.checking ? m.status : L("Cek semua aplikasi sekaligus: dari App Store, dari situs pembuatnya, dan dari Homebrew. Versi baru biasanya lebih aman dan lebih cepat."),
                     busy: m.checking)
                HStack { Spacer(); RoundActionButton(title: L("Cek"), busy: m.checking) { Task { await m.check() } }; Spacer() }
            } else if m.updates.isEmpty {
                Hero(module: .updater, title: L("Semua sudah terbaru"), subtitle: L("Tidak ada pembaruan yang tersedia saat ini."), done: true)
                HStack { Spacer(); RoundActionButton(title: L("Cek lagi")) { Task { await m.check() } }; Spacer() }
            } else {
                ModuleHeader(module: .updater, subtitle: L("{} aplikasi punya versi baru", m.updates.count)) {
                    PillButton(title: L("Cek lagi"), icon: "arrow.clockwise") { Task { await m.check() } }
                }
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(Array(m.updates.enumerated()), id: \.element.id) { i, u in row(u).staggerIn(min(i, 12)) }
                    }
                    .padding(.bottom, 4)
                }
            }
        }
    }

    private func row(_ u: AppUpdate) -> some View {
        HStack(spacing: 12) {
            Image(nsImage: IconCache.icon(u.source == .brew ? "/Applications" : u.app.path))
                .resizable().frame(width: 38, height: 38)
            VStack(alignment: .leading, spacing: 3) {
                Text(u.name).font(.system(size: 14, weight: .semibold))
                HStack(spacing: 6) {
                    Text(u.current).foregroundStyle(.white.opacity(0.6))
                    Image(systemName: "arrow.right").font(.system(size: 9, weight: .bold))
                    Text(u.latest).foregroundStyle(Theme.lime).fontWeight(.semibold)
                    Text("· " + L(u.source.rawValue)).foregroundStyle(.white.opacity(0.5))
                }
                .font(.system(size: 12, design: .monospaced))
                if let n = u.notes, !n.isEmpty {
                    Text(n).font(.caption).foregroundStyle(.white.opacity(0.6)).lineLimit(2)
                }
            }
            Spacer()
            if m.upgrading.contains(u.id) { ProgressView().controlSize(.small) }
            else {
                PillButton(title: u.source == .appStore ? L("Buka App Store") : u.source == .brew ? L("Perbarui") : L("Buka & perbarui"),
                           icon: "arrow.down.circle") { m.update(u) }
            }
        }
        .padding(12)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.stroke))
    }
}
