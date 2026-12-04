import SwiftUI

/// Runs a shell command. Admin commands go through macOS's own password dialog
/// (`do shell script … with administrator privileges`); Djie Clean never sees the password.
enum Shell {
    struct Result: Sendable { let ok: Bool; let output: String }

    static func run(_ command: String, admin: Bool = false) -> Result {
        let p = Process()
        if admin {
            let escaped = command.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
            p.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
            p.arguments = ["-e", "do shell script \"\(escaped)\" with administrator privileges"]
        } else {
            p.executableURL = URL(fileURLWithPath: "/bin/zsh")
            p.arguments = ["-lc", command]
        }
        let out = Pipe(); p.standardOutput = out; p.standardError = out
        do { try p.run() } catch { return Result(ok: false, output: error.localizedDescription) }
        let data = out.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        var text = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        if text.contains("-128") { text = "Dibatalkan." }
        return Result(ok: p.terminationStatus == 0, output: text)
    }

    static func exists(_ tool: String) -> Bool { run(L("command -v {}", tool)).ok }
}

struct MaintTask: Identifiable, Hashable {
    let id: String
    let title: String
    let detail: String
    let icon: String
    let command: String
    var admin = false
    var requires: String? = nil      // tool that must exist
    var defaultOn = true
}

@MainActor
final class MaintenanceModel: ObservableObject {
    static let shared = MaintenanceModel()

    enum Status: Equatable { case idle, running, ok(String), failed(String) }

    let all: [MaintTask] = [
        MaintTask(id: "dns", title: L("Bersihkan cache DNS"), detail: L("Atasi situs yang tidak bisa dibuka atau alamat lama yang masih nyangkut."),
                  icon: "network", command: "dscacheutil -flushcache; killall -HUP mDNSResponder", admin: true),
        MaintTask(id: "ram", title: L("Lega-kan memori (RAM)"), detail: L("Membuang cache memori yang tidak aktif supaya app berat lebih lancar."),
                  icon: "memorychip", command: "purge", admin: true),
        MaintTask(id: "ls", title: L("Perbaiki menu \"Buka Dengan\""), detail: L("Membangun ulang database Launch Services (ikon & app ganda di Buka Dengan)."),
                  icon: "list.bullet.rectangle", command: "/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -r -domain local -domain system -domain user"),
        MaintTask(id: "ql", title: L("Reset cache Quick Look"), detail: L("Pratinjau file (spasi) yang rusak atau lambat."),
                  icon: "eye", command: "qlmanage -r && qlmanage -r cache"),
        MaintTask(id: "font", title: L("Bersihkan cache font"), detail: L("Font yang tampil aneh atau dobel."),
                  icon: "textformat", command: "atsutil databases -removeUser", defaultOn: false),
        MaintTask(id: "spot", title: L("Indeks ulang Spotlight"), detail: L("Pencarian Spotlight tidak menemukan file. Indeks dibangun ulang di latar (bisa makan waktu)."),
                  icon: "magnifyingglass", command: "mdutil -E /", admin: true, defaultOn: false),
        MaintTask(id: "tm", title: L("Hapus snapshot lokal Time Machine"), detail: L("Snapshot lokal bisa menahan puluhan GB ruang \"purgeable\"."),
                  icon: "clock.arrow.circlepath", command: "tmutil thinlocalsnapshots / 999999999999 4", admin: true, defaultOn: false),
        MaintTask(id: "brew", title: L("Bersihkan Homebrew"), detail: L("Hapus versi lama paket & unduhan (brew cleanup + autoremove)."),
                  icon: "mug", command: "brew cleanup -s --prune=all && brew autoremove", requires: "brew"),
        MaintTask(id: "npm", title: L("Bersihkan cache npm"), detail: L("Cache paket npm yang bisa diunduh ulang."),
                  icon: "shippingbox", command: "npm cache clean --force", requires: "npm"),
        MaintTask(id: "sim", title: L("Hapus simulator iOS yang tak terpakai"), detail: L("Simulator untuk versi iOS yang sudah tidak terpasang."),
                  icon: "iphone", command: "xcrun simctl delete unavailable", requires: "xcrun"),
        MaintTask(id: "docker", title: L("Bersihkan Docker / OrbStack"), detail: L("Container yang berhenti, image menggantung & build cache (docker system prune)."),
                  icon: "shippingbox.and.arrow.backward", command: "docker system prune -f", requires: "docker", defaultOn: false),
    ]

    @Published var available: [MaintTask] = []
    @Published var selected: Set<String> = []
    @Published var status: [String: Status] = [:]
    @Published var running = false
    @Published var snapshots: Int?

    func load() async {
        let list = all
        let avail = await Task.detached { list.filter { $0.requires.map(Shell.exists) ?? true } }.value
        let snaps = await Task.detached { Shell.run("tmutil listlocalsnapshots / | grep -c com.apple") }.value
        withAnimation {
            available = avail
            if selected.isEmpty { selected = Set(avail.filter(\.defaultOn).map(\.id)) }
            snapshots = Int(snaps.output)
        }
    }

    /// Admin tasks are batched into one command so macOS asks for the password only once.
    func runSelected() async {
        running = true
        let tasks = available.filter { selected.contains($0.id) }
        for t in tasks { status[t.id] = .idle }
        let adminTasks = tasks.filter(\.admin)
        for t in tasks where !t.admin {
            withAnimation { status[t.id] = .running }
            let r = await Task.detached { Shell.run(t.command) }.value
            withAnimation { status[t.id] = r.ok ? .ok(lastLine(r.output)) : .failed(lastLine(r.output)) }
        }
        if !adminTasks.isEmpty {
            for t in adminTasks { status[t.id] = .running }
            let joined = adminTasks.map { "( \($0.command) )" }.joined(separator: "; ")
            let r = await Task.detached { Shell.run(joined, admin: true) }.value
            for t in adminTasks { withAnimation { status[t.id] = r.ok ? .ok("") : .failed(lastLine(r.output)) } }
        }
        running = false
        await load()
    }

    private func lastLine(_ s: String) -> String { s.split(separator: "\n").last.map(String.init) ?? "" }
}

struct MaintenanceView: View {
    @EnvironmentObject var state: AppState
    @ObservedObject var m = MaintenanceModel.shared
    @State private var confirm = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ModuleHeader(module: .maintenance, subtitle: L("Skrip perawatan untuk Mac yang terasa lambat atau aneh")) {
                if let s = m.snapshots, s > 0 {
                    Label(L("{} snapshot Time Machine lokal", s), systemImage: "clock.arrow.circlepath").font(.caption).foregroundStyle(Theme.amber)
                }
            }
            ScrollView {
                VStack(spacing: 8) {
                    ForEach(Array(m.available.enumerated()), id: \.element.id) { i, t in row(t).staggerIn(i) }
                }
                .padding(.bottom, 4)
            }
            HStack {
                Spacer()
                RoundActionButton(title: L("Jalankan"), busy: m.running, disabled: m.selected.isEmpty,
                                  caption: L("{} tugas dipilih", m.selected.count)) { confirm = true }
                Spacer()
            }
        }
        .task { await m.load() }
        .confirmationDialog(L("Jalankan {} tugas perawatan?", m.selected.count), isPresented: $confirm) {
            Button(L("Jalankan")) { Task { await m.runSelected(); state.toast = L("Perawatan selesai."); state.celebrate += 1 } }
        } message: {
            let admin = m.available.filter { m.selected.contains($0.id) && $0.admin }
            Text(admin.isEmpty ? L("Tugas berjalan di latar.") : L("{} tugas butuh hak admin — macOS akan menampilkan kotak password miliknya sendiri, sekali saja.", admin.count))
        }
    }

    private func row(_ t: MaintTask) -> some View {
        HStack(spacing: 12) {
            Toggle("", isOn: Binding(get: { m.selected.contains(t.id) },
                                     set: { on in if on { m.selected.insert(t.id) } else { m.selected.remove(t.id) } }))
                .toggleStyle(.checkbox).labelsHidden().disabled(m.running)
            Image(systemName: t.icon).font(.system(size: 15, weight: .semibold)).frame(width: 34, height: 34)
                .background(LinearGradient(colors: [Module.maintenance.accent, Module.maintenance.tint], startPoint: .topLeading, endPoint: .bottomTrailing),
                            in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(t.title).font(.system(size: 13, weight: .semibold))
                    if t.admin { Image(systemName: "lock.fill").font(.system(size: 9)).foregroundStyle(Theme.amber).help("Butuh password admin") }
                }
                Text(t.detail).font(.caption).foregroundStyle(.white.opacity(0.65)).lineLimit(2)
            }
            Spacer()
            statusView(m.status[t.id] ?? .idle)
        }
        .padding(12)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.stroke))
    }

    @ViewBuilder private func statusView(_ s: MaintenanceModel.Status) -> some View {
        switch s {
        case .idle: EmptyView()
        case .running: ProgressView().controlSize(.small)
        case .ok: Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.lime).transition(.scale)
        case .failed(let msg): Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.coral).help(msg)
        }
    }
}
