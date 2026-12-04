import SwiftUI

/// Cloud drives keep downloaded copies on disk. Evicting removes the local copy only — the file stays
/// in the cloud and downloads again on demand.
struct CloudProvider: Identifiable, Hashable, Sendable {
    var id: String { root.path }
    let name: String
    let icon: String
    let root: URL
    let isICloud: Bool
}

struct CloudFile: Identifiable, Hashable, Sendable {
    var id: String { url.path }
    let url: URL
    let size: Int64
    let lastUsed: Date?
}

enum CloudScanner {
    static func providers() -> [CloudProvider] {
        var out: [CloudProvider] = []
        let icloud = FS.library.appendingPathComponent("Mobile Documents/com~apple~CloudDocs")
        if FS.exists(icloud) { out.append(CloudProvider(name: L("iCloud Drive"), icon: "icloud.fill", root: icloud, isICloud: true)) }
        for d in FS.children(FS.library.appendingPathComponent("CloudStorage")) {
            let n = d.lastPathComponent
            let (name, icon): (String, String) =
                n.hasPrefix("GoogleDrive") ? ("Google Drive", "externaldrive.fill.badge.icloud") :
                n.hasPrefix("OneDrive") ? ("OneDrive", "cloud.fill") :
                n.hasPrefix("Dropbox") ? ("Dropbox", "shippingbox.fill") :
                n.hasPrefix("Box") ? ("Box", "archivebox.fill") : (n, "cloud.fill")
            let account = n.components(separatedBy: "-").dropFirst().joined(separator: "-")
            out.append(CloudProvider(name: account.isEmpty ? name : "\(name) · \(account)", icon: icon, root: d, isICloud: false))
        }
        return out
    }

    /// Files that are actually stored locally (downloaded), biggest first.
    static func localFiles(_ p: CloudProvider, minSize: Int64 = 5_000_000) -> [CloudFile] {
        let keys: [URLResourceKey] = [.isRegularFileKey, .totalFileAllocatedSizeKey, .contentAccessDateKey,
                                      .ubiquitousItemDownloadingStatusKey]
        guard let e = FS.fm.enumerator(at: p.root, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles, .skipsPackageDescendants],
                                       errorHandler: { _, _ in true }) else { return [] }
        var out: [CloudFile] = []
        for case let u as URL in e {
            guard let v = try? u.resourceValues(forKeys: Set(keys)), v.isRegularFile == true else { continue }
            let local = Int64(v.totalFileAllocatedSize ?? 0)   // 0 when only in the cloud
            guard local >= minSize else { continue }
            if p.isICloud, let s = v.ubiquitousItemDownloadingStatus, s == .notDownloaded { continue }
            out.append(CloudFile(url: u, size: local, lastUsed: v.contentAccessDate))
        }
        return out.sorted { $0.size > $1.size }
    }

    static func evict(_ f: CloudFile, iCloud: Bool) -> Bool {
        if iCloud { return (try? FS.fm.evictUbiquitousItem(at: f.url)) != nil }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/fileproviderctl")
        p.arguments = ["evict", f.url.path]
        p.standardOutput = FileHandle.nullDevice; p.standardError = FileHandle.nullDevice
        guard (try? p.run()) != nil else { return false }
        p.waitUntilExit()
        return p.terminationStatus == 0
    }
}

@MainActor
final class CloudModel: ObservableObject {
    static let shared = CloudModel()
    @Published var providers: [CloudProvider] = []
    @Published var files: [String: [CloudFile]] = [:]
    @Published var scanning = false
    @Published var scanned = false
    @Published var selection: Set<String> = []

    func scan() async {
        scanning = true
        let ps = await Task.detached { CloudScanner.providers() }.value
        var map: [String: [CloudFile]] = [:]
        for p in ps { map[p.id] = await Task.detached { CloudScanner.localFiles(p) }.value }
        withAnimation(.spring) { providers = ps; files = map; scanning = false; scanned = true; selection = [] }
    }
    var selectedSize: Int64 { files.values.flatMap { $0 }.filter { selection.contains($0.id) }.reduce(0) { $0 + $1.size } }
}

struct CloudView: View {
    @EnvironmentObject var state: AppState
    @ObservedObject var m = CloudModel.shared
    @State private var confirm = false
    @State private var working = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if !m.scanned || m.scanning {
                Hero(module: .cloud, title: m.scanning ? L("Memeriksa drive cloud…") : L("Pembersihan Cloud"),
                     subtitle: L("iCloud Drive, Google Drive, OneDrive dan Dropbox menyimpan salinan file di Mac. Hapus salinan lokalnya untuk melegakan disk. File tetap aman di cloud dan bisa diunduh lagi kapan saja."),
                     busy: m.scanning)
                HStack { Spacer(); RoundActionButton(title: L("Pindai"), busy: m.scanning) { Task { await m.scan() } }; Spacer() }
            } else if m.providers.isEmpty {
                Hero(module: .cloud, title: L("Tidak ada drive cloud"), subtitle: L("Belum ada iCloud Drive, Google Drive, OneDrive atau Dropbox di Mac ini."), done: true)
            } else {
                ModuleHeader(module: .cloud, subtitle: L("{} tersimpan lokal", m.files.values.flatMap { $0 }.reduce(Int64(0)) { $0 + $1.size }.bytes)) {
                    PillButton(title: L("Pindai ulang"), icon: "arrow.clockwise") { Task { await m.scan() } }
                }
                let allFiles = m.files.values.flatMap { $0 }
                SelectionBar(total: allFiles.count, selected: m.selection.count, size: m.selectedSize.bytes,
                             all: { m.selection = Set(allFiles.map(\.id)) }, none: { m.selection = [] },
                             invert: { m.selection = Set(allFiles.map(\.id)).subtracting(m.selection) },
                             quick: [(L("Tak dibuka > 3 bulan"), {
                                 let cutoff = Date().addingTimeInterval(-91 * 86_400)
                                 m.selection.formUnion(allFiles.filter { ($0.lastUsed ?? .distantPast) < cutoff }.map(\.id))
                             })])
                ScrollView {
                    VStack(spacing: 12) {
                        ForEach(Array(m.providers.enumerated()), id: \.element.id) { i, p in provider(p).staggerIn(i) }
                    }
                    .padding(.bottom, 4)
                }
                HStack { Spacer()
                    RoundActionButton(title: L("Hapus lokal"), busy: working, disabled: m.selection.isEmpty,
                                      caption: L("{} file · {}", m.selection.count, m.selectedSize.bytes)) { confirm = true }
                    Spacer() }
            }
        }
        .confirmationDialog(L("Hapus salinan lokal {} file?", m.selection.count), isPresented: $confirm) {
            Button(L("Hapus salinan lokal")) { evict() }
        } message: { Text(L("File tetap ada di cloud dan akan diunduh lagi otomatis saat dibuka. Tidak ada yang dihapus dari akunmu.")) }
    }

    private func provider(_ p: CloudProvider) -> some View {
        let files = m.files[p.id] ?? []
        let total = files.reduce(Int64(0)) { $0 + $1.size }
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                Image(systemName: p.icon).font(.system(size: 17, weight: .semibold)).frame(width: 38, height: 38)
                    .background(LinearGradient(colors: [Module.cloud.accent, Module.cloud.tint], startPoint: .topLeading, endPoint: .bottomTrailing),
                                in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                VStack(alignment: .leading, spacing: 1) {
                    Text(p.name).font(.system(size: 14, weight: .semibold))
                    Text(L("{} file besar tersimpan lokal", files.count)).font(.caption).foregroundStyle(.white.opacity(0.6))
                }
                Spacer()
                Text(total.bytes).font(.system(size: 15, weight: .bold, design: .rounded))
                Button(files.allSatisfy { m.selection.contains($0.id) } && !files.isEmpty ? L("Batal") : L("Pilih semua")) {
                    let ids = Set(files.map(\.id))
                    if ids.isSubset(of: m.selection) { m.selection.subtract(ids) } else { m.selection.formUnion(ids) }
                }.buttonStyle(.borderless).font(.caption).disabled(files.isEmpty)
            }
            ForEach(files.prefix(40)) { f in
                HStack(spacing: 8) {
                    Toggle("", isOn: Binding(get: { m.selection.contains(f.id) },
                                             set: { on in if on { m.selection.insert(f.id) } else { m.selection.remove(f.id) } }))
                        .toggleStyle(.checkbox).labelsHidden()
                    Image(nsImage: IconCache.icon(f.url.path)).resizable().frame(width: 18, height: 18)
                    Text(f.url.lastPathComponent).font(.callout).lineLimit(1)
                    Spacer()
                    if let d = f.lastUsed { Text(d.formatted(.relative(presentation: .named))).font(.caption).foregroundStyle(.white.opacity(0.5)) }
                    Text(f.size.bytes).font(.callout).monospacedDigit().frame(width: 80, alignment: .trailing)
                }
                .padding(.leading, 50)
            }
        }
        .padding(12)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.stroke))
    }

    private func evict() {
        working = true
        let chosen = m.providers.flatMap { p in (m.files[p.id] ?? []).filter { m.selection.contains($0.id) }.map { ($0, p.isICloud) } }
        Task {
            var freed: Int64 = 0, failed = 0
            for (f, ic) in chosen {
                if await Task.detached(operation: { CloudScanner.evict(f, iCloud: ic) }).value { freed += f.size } else { failed += 1 }
            }
            state.freedThisSession += freed
            state.toast = failed == 0 ? L("{} dilegakan, file tetap di cloud.", freed.bytes) : L("{} dilegakan · {} gagal (file sedang dipakai/belum tersinkron).", freed.bytes, failed)
            if failed == 0 && freed > 0 { state.celebrate += 1 }
            working = false
            await m.scan()
        }
    }
}
