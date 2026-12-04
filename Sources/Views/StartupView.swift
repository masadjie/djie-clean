import SwiftUI

struct StartupView: View {
    @EnvironmentObject var state: AppState
    @State private var hideApple = true
    @State private var removing: StartupItem?

    private var list: [StartupItem] { state.startup.filter { !hideApple || !$0.label.hasPrefix("com.apple.") } }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            ModuleHeader(module: .startup, subtitle: "Program yang otomatis jalan di latar belakang") {
                HStack {
                    Toggle("Sembunyikan Apple", isOn: $hideApple).toggleStyle(.switch).controlSize(.small)
                    PillButton(title: "Login Items", icon: "person.badge.key") { Permissions.openLoginItemsSettings() }
                    PillButton(title: "Muat ulang", icon: "arrow.clockwise") { Task { await state.scanStartup() } }
                }
            }
            if list.isEmpty {
                EmptyState(symbol: "power", title: "Tidak ada agen", message: "Tidak ada LaunchAgent atau LaunchDaemon pihak ketiga.")
            } else {
                List(list) { item in
                    HStack(spacing: 12) {
                        Image(systemName: item.scope == .daemon ? "gearshape.2.fill" : "person.crop.circle")
                            .foregroundStyle(item.scope == .daemon ? Theme.amber : Theme.lime).frame(width: 22)
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(item.label).font(.body.weight(.medium)).lineLimit(1)
                                if let s = item.sign { SignBadge(sign: s) }
                                if item.disabled { Text("nonaktif").font(.caption2).foregroundStyle(.secondary) }
                            }
                            Text(item.program ?? FS.pretty(item.plist)).font(.caption).foregroundStyle(.secondary)
                                .lineLimit(1).truncationMode(.middle)
                        }
                        Spacer()
                        Text(item.scope.rawValue).font(.caption).foregroundStyle(.secondary)
                        Button { FS.reveal(item.plist) } label: { Image(systemName: "magnifyingglass") }.buttonStyle(.borderless)
                        Button { removing = item } label: { Image(systemName: "xmark.circle") }.buttonStyle(.borderless)
                    }
                    .padding(.vertical, 3)
                    .listRowBackground(Color.clear)
                }
                .glassPanel()
            }
        }
        .task { if state.startup.isEmpty { await state.scanStartup() } }
        .sheet(item: $removing) { item in RemoveAgentSheet(item: item) }
    }
}

private struct RemoveAgentSheet: View {
    @EnvironmentObject var state: AppState
    @Environment(\.dismiss) private var dismiss
    let item: StartupItem
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Hapus \(item.label)?").font(.title3.bold())
            if item.scope == .user {
                Text("Agen ini akan dihentikan dan file .plist-nya dipindahkan ke Trash. Aplikasi pemiliknya mungkin memasangnya lagi saat dibuka.")
                    .foregroundStyle(.secondary)
                if let error { Text(error).foregroundStyle(Theme.coral).font(.caption) }
                HStack {
                    Spacer()
                    Button("Batal") { dismiss() }
                    Button("Hapus", role: .destructive) {
                        do {
                            try StartupScanner.removeUserAgent(item)
                            state.toast = "\(item.label) dihapus."
                            Task { await state.scanStartup() }
                            dismiss()
                        } catch { self.error = error.localizedDescription }
                    }.keyboardShortcut(.defaultAction)
                }
            } else {
                Text("Agen ini dipasang untuk seluruh sistem, jadi butuh password admin. Salin perintah ini lalu jalankan sendiri di Terminal:")
                    .foregroundStyle(.secondary)
                Text(item.adminCommand).font(.system(.callout, design: .monospaced)).textSelection(.enabled)
                    .padding(10).frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.black.opacity(0.3), in: RoundedRectangle(cornerRadius: 8))
                HStack {
                    Spacer()
                    Button("Tutup") { dismiss() }
                    Button("Salin perintah") {
                        NSPasteboard.general.clearContents(); NSPasteboard.general.setString(item.adminCommand, forType: .string)
                        state.toast = "Perintah disalin."
                        dismiss()
                    }.keyboardShortcut(.defaultAction)
                }
            }
        }
        .padding(24).frame(width: 520)
    }
}
