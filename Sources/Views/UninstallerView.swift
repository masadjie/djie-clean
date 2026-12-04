import SwiftUI

struct UninstallerView: View {
    @EnvironmentObject var state: AppState
    @State private var selected: AppInfo.ID?
    @State private var search = ""
    @State private var onlySuspicious = false

    private var list: [AppInfo] {
        state.apps.filter {
            (search.isEmpty || $0.name.localizedCaseInsensitiveContains(search)) && (!onlySuspicious || $0.sign.suspicious)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            ModuleHeader(module: .uninstaller, subtitle: "Hapus aplikasi beserta semua sisa filenya") {
                HStack {
                    Toggle("Hanya yang tidak resmi", isOn: $onlySuspicious).toggleStyle(.switch).controlSize(.small)
                    TextField("Cari aplikasi", text: $search).textFieldStyle(.roundedBorder).frame(width: 180)
                }
            }
            if state.appsScanning && state.apps.isEmpty {
                Hero(module: .uninstaller, title: "Membaca aplikasi…", subtitle: "Menghitung ukuran dan memeriksa tanda tangan tiap app.", busy: true)
            } else {
                HStack(alignment: .top, spacing: 16) {
                    List(list, selection: $selected) { app in
                        HStack(spacing: 10) {
                            Image(nsImage: NSWorkspace.shared.icon(forFile: app.url.path)).resizable().frame(width: 28, height: 28)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(app.name).lineLimit(1)
                                HStack(spacing: 6) {
                                    Text(app.size.bytes).font(.caption).foregroundStyle(.white.opacity(0.65))
                                    if app.sign.suspicious { Image(systemName: "exclamationmark.shield.fill").font(.caption).foregroundStyle(Theme.coral) }
                                }
                            }
                        }
                        .tag(app.id)
                    }
                    .glassPanel()
                    .frame(width: 300)

                    if let app = state.apps.first(where: { $0.id == selected }) {
                        AppDetail(app: app).id(app.id)
                    } else {
                        Hero(module: .uninstaller, title: "Pilih aplikasi",
                             subtitle: "Djie Clean mencari semua file pendukung, cache dan agen latar belakangnya, lalu menghapusnya bersih.")
                    }
                }
            }
        }
        .task { if state.apps.isEmpty { await state.scanApps() } }
    }
}

private struct AppDetail: View {
    @EnvironmentObject var state: AppState
    let app: AppInfo
    @State private var leftovers: [CleanItem] = []
    @State private var picked: Set<String> = []
    @State private var loading = true
    @State private var confirm = false

    private var total: Int64 { app.size + leftovers.filter { picked.contains($0.id) && !$0.needsAdmin }.reduce(0) { $0 + $1.size } }
    private var adminItems: [CleanItem] { leftovers.filter { $0.needsAdmin } }

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 14) {
                    Image(nsImage: NSWorkspace.shared.icon(forFile: app.url.path)).resizable().frame(width: 64, height: 64)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(app.name).font(.title2.bold())
                        Text([app.version.map { "Versi \($0)" }, app.bundleID].compactMap { $0 }.joined(separator: " · "))
                            .font(.caption).foregroundStyle(.white.opacity(0.65))
                        HStack { Text(app.sign.label).font(.caption).foregroundStyle(.white.opacity(0.65)); SignBadge(sign: app.sign) }
                    }
                    Spacer()
                }
                if app.sign.suspicious {
                    Label("Tanda tangan app ini bukan dari pengembang resmi. Biasanya ini app bajakan atau sudah dimodifikasi — sebaiknya dihapus dan pasang versi resmi.",
                          systemImage: "exclamationmark.triangle.fill")
                        .font(.callout).foregroundStyle(Theme.coral)
                }
                Divider()
                if loading {
                    ProgressView("Mencari sisa file…").frame(maxWidth: .infinity)
                } else {
                    Text("File yang akan dihapus").font(.headline)
                    ScrollView {
                        VStack(alignment: .leading, spacing: 6) {
                            row(name: app.url.lastPathComponent, path: FS.pretty(app.url), size: app.size, on: .constant(true), locked: true)
                            ForEach(leftovers) { item in
                                row(name: item.name, path: FS.pretty(item.urls[0]), size: item.size,
                                    on: Binding(get: { picked.contains(item.id) && !item.needsAdmin },
                                                set: { on in if on { picked.insert(item.id) } else { picked.remove(item.id) } }),
                                    locked: item.needsAdmin, admin: item.needsAdmin)
                            }
                        }
                    }
                    if !adminItems.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("\(adminItems.count) file sistem butuh password admin. Jalankan sendiri di Terminal:")
                                .font(.caption).foregroundStyle(Theme.amber)
                            let cmd = adminCommand
                            HStack {
                                Text(cmd).font(.system(.caption, design: .monospaced)).textSelection(.enabled).lineLimit(3)
                                Spacer()
                                Button("Salin") { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(cmd, forType: .string) }
                            }
                            .padding(8).background(Color.black.opacity(0.3), in: RoundedRectangle(cornerRadius: 8))
                        }
                    }
                    HStack {
                        Text("Total **\(total.bytes)**").foregroundStyle(.white.opacity(0.65))
                        Spacer()
                        RoundActionButton(title: "Uninstall") { confirm = true }
                    }
                }
            }
        }
        .task {
            let a = app
            leftovers = await Task.detached { AppScanner.leftovers(for: a) }.value
            picked = Set(leftovers.map(\.id))
            loading = false
        }
        .confirmationDialog("Uninstall \(app.name)?", isPresented: $confirm) {
            Button("Pindahkan ke Trash", role: .destructive) {
                Task { await state.uninstall(app, leftovers: leftovers.filter { picked.contains($0.id) }) }
            }
        } message: { Text("Tutup aplikasinya dulu. Semua file yang dicentang dipindahkan ke Trash (\(total.bytes)).") }
    }

    private var adminCommand: String {
        var parts: [String] = []
        for i in adminItems {
            let p = i.urls[0].path
            if p.hasPrefix("/Library/LaunchDaemons/") {
                parts.append("sudo launchctl bootout system '\(p)'")
            }
        }
        parts.append("sudo rm -rf " + adminItems.map { "'\($0.urls[0].path)'" }.joined(separator: " "))
        return parts.joined(separator: "; ")
    }

    private func row(name: String, path: String, size: Int64, on: Binding<Bool>, locked: Bool, admin: Bool = false) -> some View {
        HStack {
            Toggle("", isOn: on).toggleStyle(.checkbox).labelsHidden().disabled(locked)
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 6) {
                    Text(name).lineLimit(1)
                    if admin { Text("admin").font(.caption2.bold()).foregroundStyle(Theme.amber) }
                }
                Text(path).font(.caption).foregroundStyle(.white.opacity(0.65)).lineLimit(1).truncationMode(.middle)
            }
            Spacer()
            Text(size.bytes).font(.callout).monospacedDigit().foregroundStyle(.white.opacity(0.65))
        }
    }
}
