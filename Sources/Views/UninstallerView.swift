import SwiftUI

struct UninstallerView: View {
    @EnvironmentObject var state: AppState
    @State private var search = ""
    @State private var filter: Filter = .all
    @State private var sort: Sort = .size
    @State private var selection: Set<String> = []
    @State private var detail: AppInfo?
    @State private var confirm = false
    @State private var working = false
    @State private var range = RangeSelection()

    enum Filter: CaseIterable { case all, unofficial, large, unused }
    enum Sort { case size, name, lastUsed }

    private var list: [AppInfo] {
        let sixMonths = Date().addingTimeInterval(-182 * 86_400)
        let base = state.apps.filter { a in
            (search.isEmpty || a.name.localizedCaseInsensitiveContains(search)) && {
                switch filter {
                case .all: true
                case .unofficial: a.sign.suspicious
                case .large: a.size >= 1_000_000_000
                case .unused: (a.lastUsed ?? .distantPast) < sixMonths
                }
            }()
        }
        switch sort {
        case .size: return base.sorted { $0.size > $1.size }
        case .name: return base.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        case .lastUsed: return base.sorted { ($0.lastUsed ?? .distantPast) < ($1.lastUsed ?? .distantPast) }
        }
    }
    private var chosen: [AppInfo] { state.apps.filter { selection.contains($0.id) } }
    private var chosenSize: Int64 { chosen.reduce(0) { $0 + $1.size } }

    var body: some View {
        VStack(spacing: 14) {
            ModuleHeader(module: .uninstaller, subtitle: L("{} aplikasi · {}", state.apps.count, state.apps.reduce(Int64(0)) { $0 + $1.size }.bytes)) {
                HStack(spacing: 8) {
                    HStack(spacing: 6) {
                        Image(systemName: "magnifyingglass").foregroundStyle(.white.opacity(0.6))
                        TextField(L("Cari aplikasi"), text: $search).textFieldStyle(.plain).frame(width: 160)
                    }
                    .padding(.horizontal, 10).padding(.vertical, 7)
                    .background(Color.white.opacity(0.12), in: Capsule())
                    Menu {
                        Picker(L("Urutkan"), selection: $sort) {
                            Text(L("Ukuran terbesar")).tag(Sort.size)
                            Text(L("Nama")).tag(Sort.name)
                            Text(L("Paling lama tidak dipakai")).tag(Sort.lastUsed)
                        }.pickerStyle(.inline)
                    } label: { Label(L("Urutkan"), systemImage: "arrow.up.arrow.down") }
                        .menuStyle(.borderlessButton).fixedSize()
                }
            }
            if state.appsScanning && state.apps.isEmpty {
                Hero(module: .uninstaller, title: L("Membaca aplikasi…"), subtitle: L("Menghitung ukuran dan memeriksa tanda tangan tiap app."), busy: true)
            } else {
                filterChips
                SelectionBar(total: list.count, selected: list.filter { selection.contains($0.id) }.count, size: chosenSize.bytes,
                             all: { selection.formUnion(list.map(\.id)) }, none: { selection.subtract(list.map(\.id)) },
                             invert: { selection = selection.symmetricDifference(Set(list.map(\.id))) })
                ScrollView {
                    let items = list
                    let ids = items.map(\.id)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 168, maximum: 220), spacing: 12)], spacing: 12) {
                        ForEach(Array(items.enumerated()), id: \.element.id) { i, app in
                            AppCard(app: app, selected: selection.contains(app.id),
                                    toggle: { withAnimation(.spring(response: 0.3)) { range.click(i, ids: ids, selection: &selection) } },
                                    info: { detail = app })
                                .staggerIn(min(i, 14))
                        }
                    }
                    .padding(.bottom, 6)
                }
                RoundActionButton(title: L("Uninstall"), busy: working, disabled: selection.isEmpty,
                                  caption: selection.isEmpty ? L("Pilih aplikasi · klik ⓘ untuk melihat sisa filenya")
                                                             : L("{} aplikasi · {} + sisa file", selection.count, chosenSize.bytes)) { confirm = true }
            }
        }
        .task { if state.apps.isEmpty { await state.scanApps() } }
        .sheet(item: $detail) { app in
            AppDetail(app: app).environmentObject(state).frame(width: 620, height: 560)
                .background(Theme.background(.uninstaller)).preferredColorScheme(.dark)
        }
        .confirmationDialog(L("Uninstall {} aplikasi?", selection.count), isPresented: $confirm) {
            Button(L("Uninstall & pindahkan ke Trash"), role: .destructive) {
                working = true
                let apps = chosen
                Task {
                    let r = await state.uninstallMany(apps)
                    state.toast = r.failed.isEmpty ? L("{} aplikasi dihapus.", r.done) : L("{} dihapus · gagal: {}", r.done, r.failed.joined(separator: ", "))
                    selection = []
                    working = false
                }
            }
        } message: {
            Text(L("Aplikasi yang sedang terbuka akan ditutup. Aplikasi beserta cache, preferensi dan agennya dipindahkan ke Trash. File sistem minta password admin lewat kotak dialog macOS."))
        }
    }

    private var filterChips: some View {
        HStack(spacing: 8) {
            chip(L("Semua"), "square.grid.2x2.fill", .all, state.apps.count)
            chip(L("Tidak resmi"), "exclamationmark.shield.fill", .unofficial, state.suspiciousApps.count)
            chip(L("Besar (> 1 GB)"), "externaldrive.fill", .large, state.apps.filter { $0.size >= 1_000_000_000 }.count)
            chip(L("Jarang dipakai"), "moon.zzz.fill", .unused, state.apps.filter { ($0.lastUsed ?? .distantPast) < Date().addingTimeInterval(-182 * 86_400) }.count)
            Spacer()
        }
    }

    private func chip(_ title: String, _ icon: String, _ f: Filter, _ n: Int) -> some View {
        let on = filter == f
        return Button { withAnimation(.spring(response: 0.35)) { filter = f } } label: {
            HStack(spacing: 6) {
                Image(systemName: icon).font(.system(size: 11, weight: .semibold))
                Text(title).font(.system(size: 12, weight: .semibold))
                Text("\(n)").font(.system(size: 11)).foregroundStyle(.white.opacity(0.7))
            }
            .padding(.horizontal, 12).padding(.vertical, 7)
            .background(on ? AnyShapeStyle(LinearGradient(colors: [Module.uninstaller.accent.opacity(0.7), Module.uninstaller.tint], startPoint: .leading, endPoint: .trailing))
                           : AnyShapeStyle(Color.white.opacity(0.1)), in: Capsule())
            .overlay(Capsule().strokeBorder(Color.white.opacity(on ? 0.4 : 0.12)))
        }
        .buttonStyle(PressableStyle())
    }
}

private struct AppCard: View {
    let app: AppInfo
    let selected: Bool
    let toggle: () -> Void
    let info: () -> Void
    @State private var hover = false

    var body: some View {
        VStack(spacing: 8) {
            ZStack(alignment: .topTrailing) {
                Image(nsImage: IconCache.icon(app.url.path)).resizable().frame(width: 64, height: 64)
                    .shadow(color: .black.opacity(0.35), radius: hover ? 10 : 5, y: 4)
                    .scaleEffect(hover ? 1.08 : 1)
                    .frame(maxWidth: .infinity)
                CheckBox(on: selected)
            }
            Text(app.name).font(.system(size: 13, weight: .semibold)).lineLimit(1)
            HStack(spacing: 4) {
                Text(app.size.bytes).font(.system(size: 11, weight: .bold, design: .rounded))
                if let v = app.version { Text("· \(v)").font(.system(size: 10)).foregroundStyle(.white.opacity(0.55)).lineLimit(1) }
            }
            HStack(spacing: 6) {
                if app.sign.suspicious {
                    Label(L("Tidak resmi"), systemImage: "exclamationmark.shield.fill")
                        .font(.system(size: 9, weight: .bold)).foregroundStyle(.white)
                        .padding(.horizontal, 6).padding(.vertical, 2).background(Theme.coral.opacity(0.85), in: Capsule())
                } else if let d = app.lastUsed {
                    Text(L("Dipakai {}", d.formatted(.relative(presentation: .named)))).font(.system(size: 9)).foregroundStyle(.white.opacity(0.55)).lineLimit(1)
                } else {
                    Text(L("Belum pernah dipakai")).font(.system(size: 9)).foregroundStyle(.white.opacity(0.55))
                }
                Spacer(minLength: 0)
                Button(action: info) { Image(systemName: "info.circle").font(.system(size: 13)) }
                    .buttonStyle(.borderless).help(L("Lihat sisa file"))
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous)
            .fill(selected ? Module.uninstaller.accent.opacity(0.2) : Color.white.opacity(hover ? 0.12 : 0.07)))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
            .strokeBorder(selected ? Module.uninstaller.accent.opacity(0.7) : Color.white.opacity(0.1), lineWidth: selected ? 1.5 : 1))
        .scaleEffect(hover ? 1.02 : 1)
        .animation(.spring(response: 0.3, dampingFraction: 0.7), value: hover)
        .contentShape(Rectangle())
        .onHover { hover = $0 }
        .onTapGesture(perform: toggle)
        .contextMenu {
            Button(L("Lihat sisa file")) { info() }
            Button(L("Tampilkan di Finder")) { FS.reveal(app.url) }
        }
    }
}

private struct AppDetail: View {
    @EnvironmentObject var state: AppState
    @Environment(\.dismiss) private var dismiss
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
                    Image(nsImage: IconCache.icon(app.url.path)).resizable().frame(width: 64, height: 64)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(app.name).font(.title2.bold())
                        Text([app.version.map { L("Versi {}", $0) }, app.bundleID].compactMap { $0 }.joined(separator: " · "))
                            .font(.caption).foregroundStyle(.white.opacity(0.65))
                        HStack { Text(app.sign.label).font(.caption).foregroundStyle(.white.opacity(0.65)); SignBadge(sign: app.sign) }
                    }
                    Spacer()
                    Button { dismiss() } label: { Image(systemName: "xmark.circle.fill").font(.title2) }.buttonStyle(.borderless)
                }
                if app.sign.suspicious {
                    Label(L("Tanda tangan app ini bukan dari pengembang resmi. Biasanya ini app bajakan atau sudah dimodifikasi — sebaiknya dihapus dan pasang versi resmi."),
                          systemImage: "exclamationmark.triangle.fill")
                        .font(.callout).foregroundStyle(Theme.coral)
                }
                Divider()
                if loading {
                    ProgressView(L("Mencari sisa file…")).frame(maxWidth: .infinity)
                } else {
                    Text(L("File yang akan dihapus")).font(.headline)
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
                            Text(L("{} file sistem butuh password admin. Jalankan sendiri di Terminal:", adminItems.count))
                                .font(.caption).foregroundStyle(Theme.amber)
                            let cmd = adminCommand
                            HStack {
                                Text(cmd).font(.system(.caption, design: .monospaced)).textSelection(.enabled).lineLimit(3)
                                Spacer()
                                Button(L("Salin")) { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(cmd, forType: .string) }
                            }
                            .padding(8).background(Color.black.opacity(0.3), in: RoundedRectangle(cornerRadius: 8))
                        }
                    }
                    HStack {
                        Text(LocalizedStringKey(L("Total **{}**", total.bytes))).foregroundStyle(.white.opacity(0.65))
                        Spacer()
                        RoundActionButton(title: L("Uninstall")) { confirm = true }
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
        .confirmationDialog(L("Uninstall {}?", app.name), isPresented: $confirm) {
            Button(L("Pindahkan ke Trash"), role: .destructive) {
                Task { await state.uninstall(app, leftovers: leftovers.filter { picked.contains($0.id) }); dismiss() }
            }
        } message: { Text(L("Tutup aplikasinya dulu. Semua file yang dicentang dipindahkan ke Trash ({}).", total.bytes)) }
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
