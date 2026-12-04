import SwiftUI

struct StartupView: View {
    @EnvironmentObject var state: AppState
    @State private var hideApple = true
    @State private var selection: Set<String> = []
    @State private var range = RangeSelection()
    @State private var confirm = false
    @State private var working = false

    private var list: [StartupItem] { state.startup.filter { !hideApple || !$0.label.hasPrefix("com.apple.") } }
    private var chosen: [StartupItem] { state.startup.filter { selection.contains($0.id) } }

    var body: some View {
        VStack(spacing: 14) {
            ModuleHeader(module: .startup, subtitle: L("Program yang otomatis jalan di latar belakang")) {
                HStack {
                    Toggle(L("Sembunyikan Apple"), isOn: $hideApple).toggleStyle(.switch).controlSize(.small)
                    PillButton(title: L("Login Items"), icon: "person.badge.key") { Permissions.openLoginItemsSettings() }
                    PillButton(title: L("Muat ulang"), icon: "arrow.clockwise") { Task { await state.scanStartup() } }
                }
            }
            if list.isEmpty {
                EmptyState(symbol: "power", title: L("Tidak ada agen"), message: L("Tidak ada LaunchAgent atau LaunchDaemon pihak ketiga."))
            } else {
                SelectionBar(total: list.count, selected: list.filter { selection.contains($0.id) }.count,
                             all: { selection.formUnion(list.map(\.id)) }, none: { selection = [] },
                             invert: { selection = selection.symmetricDifference(Set(list.map(\.id))) },
                             quick: [(L("Tidak resmi"), { selection.formUnion(list.filter { $0.sign?.suspicious == true }.map(\.id)) })])
                ScrollView {
                    let items = list
                    let ids = items.map(\.id)
                    LazyVStack(spacing: 6) {
                        ForEach(Array(items.enumerated()), id: \.element.id) { i, item in
                            row(item) { withAnimation(.spring(response: 0.3)) { range.click(i, ids: ids, selection: &selection) } }
                                .staggerIn(min(i, 12))
                        }
                    }
                    .padding(.bottom, 4)
                }
                RoundActionButton(title: L("Hapus"), busy: working, disabled: selection.isEmpty,
                                  caption: L("{} agen dipilih", selection.count)) { confirm = true }
            }
        }
        .task { if state.startup.isEmpty { await state.scanStartup() } }
        .confirmationDialog(L("Hentikan & hapus {} agen?", selection.count), isPresented: $confirm) {
            Button(L("Hapus"), role: .destructive) { remove() }
        } message: {
            Text(chosen.contains { $0.scope != .user }
                 ? L("Agen milik pengguna dipindahkan ke Trash. Agen sistem butuh password admin lewat kotak dialog macOS. Aplikasi pemiliknya mungkin memasangnya lagi saat dibuka.")
                 : L("Agen dihentikan dan file .plist-nya dipindahkan ke Trash. Aplikasi pemiliknya mungkin memasangnya lagi saat dibuka."))
        }
    }

    private func row(_ item: StartupItem, toggle: @escaping () -> Void) -> some View {
        let on = selection.contains(item.id)
        return HStack(spacing: 12) {
            CheckBox(on: on)
            Image(systemName: item.scope == .daemon ? "gearshape.2.fill" : "person.crop.circle.fill")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 34, height: 34)
                .background(LinearGradient(colors: item.scope == .daemon ? [Theme.amber, Module.startup.tint] : [Module.startup.accent, Module.startup.tint],
                                           startPoint: .topLeading, endPoint: .bottomTrailing),
                            in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(item.label).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                    if let s = item.sign { SignBadge(sign: s) }
                    if item.disabled { Text(L("nonaktif")).font(.caption2).foregroundStyle(.white.opacity(0.55)) }
                }
                Text(item.program ?? FS.pretty(item.plist)).font(.caption).foregroundStyle(.white.opacity(0.55))
                    .lineLimit(1).truncationMode(.middle)
            }
            Spacer()
            Text(L(item.scope.rawValue)).font(.system(size: 10, weight: .semibold))
                .padding(.horizontal, 8).padding(.vertical, 3).background(Color.white.opacity(0.1), in: Capsule())
            Button { FS.reveal(item.plist) } label: { Image(systemName: "magnifyingglass") }.buttonStyle(.borderless)
        }
        .padding(.horizontal, 12).padding(.vertical, 9)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(on ? Module.startup.accent.opacity(0.16) : Color.white.opacity(0.06)))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(on ? Module.startup.accent.opacity(0.6) : Color.white.opacity(0.08)))
        .contentShape(Rectangle())
        .onTapGesture(perform: toggle)
    }

    private func remove() {
        working = true
        let items = chosen
        Task {
            var failed: [String] = []
            for i in items where i.scope == .user {
                let it = i
                if (try? await Task.detached { try StartupScanner.removeUserAgent(it) }.value) == nil { failed.append(i.label) }
            }
            let system = items.filter { $0.scope != .user }
            if !system.isEmpty {
                let q = { (s: String) in "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'" }
                let uid = getuid()
                let cmd = system.map { i in
                    let domain = i.scope == .daemon ? "system" : "gui/\(uid)"
                    return "launchctl bootout \(domain)/\(i.label) 2>/dev/null; mv \(q(i.plist.path)) \(q(FS.home.appendingPathComponent(".Trash").path))/ 2>/dev/null || rm -f \(q(i.plist.path))"
                }.joined(separator: "; ")
                let r = await Task.detached { Shell.run(cmd, admin: true) }.value
                if !r.ok { failed += system.map(\.label) }
            }
            state.toast = failed.isEmpty ? L("{} agen dihapus.", items.count) : L("{} gagal: {}", failed.count, failed.joined(separator: ", "))
            if failed.isEmpty { state.celebrate += 1 }
            selection = []
            working = false
            await state.scanStartup()
        }
    }
}
