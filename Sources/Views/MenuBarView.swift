import SwiftUI

/// Popover shown when the Djie Clean icon in the menu bar is clicked.
struct MenuBarDashboard: View {
    @ObservedObject var mon = SystemMonitor.shared
    @EnvironmentObject var state: AppState
    @Environment(\.openWindow) private var openWindow
    @State private var loginOn = LoginItem.enabled

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 10) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 30, height: 30)
                VStack(alignment: .leading, spacing: 0) {
                    Text("Djie Clean").font(.system(size: 14, weight: .bold, design: .rounded))
                    Text("\(mon.batteryLine) · nyala \(uptimeText)").font(.system(size: 10)).foregroundStyle(.white.opacity(0.6))
                }
                Spacer()
                Button { openMain() } label: { Image(systemName: "macwindow") }
                    .buttonStyle(.borderless).help("Buka Djie Clean")
            }

            LiveStatsGrid(compact: true)

            HStack(spacing: 8) {
                QuickButton(title: "Pindai Cerdas", icon: "wand.and.stars") { openMain(.dashboard) }
                QuickButton(title: "Peta Ruang", icon: "chart.pie.fill") { openMain(.spaceLens) }
                QuickButton(title: "Perawatan", icon: "wrench.and.screwdriver.fill") { openMain(.maintenance) }
            }

            Divider().overlay(Color.white.opacity(0.1))
            HStack {
                Toggle("Jalankan saat login", isOn: $loginOn)
                    .toggleStyle(.switch).controlSize(.mini).font(.system(size: 11))
                    .onChange(of: loginOn) { LoginItem.set(loginOn) }
                Spacer()
                Button("Keluar") { NSApp.terminate(nil) }.buttonStyle(.borderless).font(.system(size: 11))
            }
        }
        .padding(14)
        .frame(width: 360)
        .background(AnimatedBackground(module: .monitor).opacity(0.95))
        .foregroundStyle(.white)
        .preferredColorScheme(.dark)
        .onAppear { mon.start(); loginOn = LoginItem.enabled }
        .onDisappear { mon.stop() }
    }

    private var uptimeText: String {
        let h = Int(mon.uptime) / 3600, d = h / 24
        return d > 0 ? "\(d) hari \(h % 24) jam" : "\(h) jam \(Int(mon.uptime) / 60 % 60) mnt"
    }

    private func openMain(_ module: Module? = nil) {
        if let module { state.requestedModule = module }
        openWindow(id: "main")
        NSApp.activate(ignoringOtherApps: true)
    }
}

private struct QuickButton: View {
    let title: String
    let icon: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: icon).font(.system(size: 14, weight: .semibold))
                Text(title).font(.system(size: 10, weight: .medium))
            }
            .frame(maxWidth: .infinity).padding(.vertical, 8)
            .background(Color.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(PressableStyle())
    }
}

/// Disk / memory / CPU / network / battery tiles. Used in the menu bar and on the Monitor page.
struct LiveStatsGrid: View {
    @ObservedObject var mon = SystemMonitor.shared
    var compact = false

    var body: some View {
        let cols = compact ? [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)]
                           : [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)]
        LazyVGrid(columns: cols, spacing: compact ? 8 : 14) {
            StatTile(title: "Disk", icon: "internaldrive.fill", tint: Theme.teal, compact: compact,
                     value: mon.diskFree.bytes, caption: "kosong dari \(mon.diskTotal.bytes)",
                     fraction: mon.diskTotal > 0 ? 1 - Double(mon.diskFree) / Double(mon.diskTotal) : 0)
            StatTile(title: "Memori", icon: "memorychip.fill", tint: Theme.amber, compact: compact,
                     value: mon.memUsed.bytes, caption: "dari \(mon.memTotal.bytes)",
                     fraction: mon.memTotal > 0 ? Double(mon.memUsed) / Double(mon.memTotal) : 0)
            StatTile(title: "CPU", icon: "cpu.fill", tint: Theme.coral, compact: compact,
                     value: "\(Int(mon.cpu * 100))%", caption: "beban prosesor", history: mon.cpuHistory)
            StatTile(title: "Jaringan", icon: "arrow.up.arrow.down", tint: Color(red: 0.45, green: 0.7, blue: 1), compact: compact,
                     value: "↓ \(mon.down.rate)", caption: "↑ \(mon.up.rate) · \(mon.localIP)",
                     history: mon.downHistory.map { $0 / max(mon.downHistory.max() ?? 1, 1) })
            if let b = mon.battery {
                StatTile(title: "Baterai", icon: b.charging ? "battery.100.bolt" : "battery.75", tint: Theme.lime, compact: compact,
                         value: "\(b.percent)%", caption: b.charging ? "mengisi daya" : b.onAC ? "terhubung ke listrik" : b.minutesLeft.map { "sisa ±\($0 / 60) j \($0 % 60) m" } ?? "memakai baterai",
                         fraction: Double(b.percent) / 100)
            }
            if !compact || mon.battery == nil {
                TopProcsTile(procs: mon.topProcs, compact: compact)
            }
        }
    }
}

private struct StatTile: View {
    let title: String
    let icon: String
    let tint: Color
    var compact = false
    let value: String
    let caption: String
    var fraction: Double? = nil
    var history: [Double]? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 4 : 8) {
            HStack(spacing: 6) {
                Image(systemName: icon).font(.system(size: compact ? 10 : 12, weight: .semibold)).foregroundStyle(tint)
                Text(title).font(.system(size: compact ? 10 : 12, weight: .semibold)).foregroundStyle(.white.opacity(0.75))
                Spacer()
            }
            Text(value).font(.system(size: compact ? 16 : 24, weight: .bold, design: .rounded))
                .monospacedDigit().contentTransition(.numericText()).lineLimit(1).minimumScaleFactor(0.6)
                .animation(.snappy, value: value)
            if let fraction {
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.12))
                        Capsule().fill(LinearGradient(colors: [tint.opacity(0.7), tint], startPoint: .leading, endPoint: .trailing))
                            .frame(width: g.size.width * min(max(fraction, 0), 1))
                            .animation(.spring(response: 0.6), value: fraction)
                    }
                }
                .frame(height: compact ? 5 : 7)
            } else if let history {
                Sparkline(values: history, tint: tint).frame(height: compact ? 18 : 34)
            }
            Text(caption).font(.system(size: compact ? 9 : 11)).foregroundStyle(.white.opacity(0.6)).lineLimit(1)
        }
        .padding(compact ? 10 : 16)
        .background(Color.black.opacity(0.22), in: RoundedRectangle(cornerRadius: compact ? 12 : 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: compact ? 12 : 16, style: .continuous).strokeBorder(Theme.stroke))
    }
}

private struct TopProcsTile: View {
    let procs: [SystemMonitor.Proc]
    var compact = false
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Image(systemName: "flame.fill").font(.system(size: compact ? 10 : 12)).foregroundStyle(Theme.amber)
                Text("Paling berat").font(.system(size: compact ? 10 : 12, weight: .semibold)).foregroundStyle(.white.opacity(0.75))
            }
            ForEach(procs.prefix(compact ? 3 : 5)) { p in
                HStack {
                    Text(p.name).font(.system(size: compact ? 10 : 12)).lineLimit(1)
                    Spacer()
                    Text("\(Int(p.cpu))%").font(.system(size: compact ? 10 : 12, weight: .semibold)).monospacedDigit()
                }
            }
            if procs.isEmpty { Text("Membaca…").font(.caption2).foregroundStyle(.white.opacity(0.5)) }
        }
        .padding(compact ? 10 : 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.black.opacity(0.22), in: RoundedRectangle(cornerRadius: compact ? 12 : 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: compact ? 12 : 16, style: .continuous).strokeBorder(Theme.stroke))
    }
}

struct Sparkline: View {
    let values: [Double]   // 0...1
    let tint: Color
    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            let pts = values.enumerated().map { i, v in
                CGPoint(x: w * CGFloat(i) / CGFloat(max(values.count - 1, 1)), y: h - h * CGFloat(min(max(v, 0), 1)))
            }
            ZStack {
                Path { p in
                    guard let f = pts.first else { return }
                    p.move(to: CGPoint(x: f.x, y: h)); p.addLine(to: f)
                    pts.dropFirst().forEach { p.addLine(to: $0) }
                    p.addLine(to: CGPoint(x: w, y: h)); p.closeSubpath()
                }
                .fill(LinearGradient(colors: [tint.opacity(0.45), tint.opacity(0)], startPoint: .top, endPoint: .bottom))
                Path { p in
                    guard let f = pts.first else { return }
                    p.move(to: f); pts.dropFirst().forEach { p.addLine(to: $0) }
                }
                .stroke(tint, style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
            }
            .animation(.easeOut(duration: 0.4), value: values)
        }
    }
}

extension SystemMonitor {
    var batteryLine: String {
        guard let b = battery else { return "Listrik" }
        return "Baterai \(b.percent)%\(b.charging ? " ⚡︎" : "")"
    }
}

/// Monitor page inside the main window: live stats + full Mac specifications.
struct MonitorView: View {
    @ObservedObject var mon = SystemMonitor.shared
    @ObservedObject var specs = SpecsModel.shared
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            ModuleHeader(module: .monitor, subtitle: "Diperbarui tiap 2 detik · ikon Djie Clean juga ada di menu bar") { EmptyView() }
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    LiveStatsGrid()
                    SpecsSection()
                }
                .padding(.bottom, 8)
            }
        }
        .onAppear { mon.start(); Task { await specs.load() } }
        .onDisappear { mon.stop() }
    }
}

@MainActor
final class SpecsModel: ObservableObject {
    static let shared = SpecsModel()
    @Published var specs: MacSpecs?
    func load() async {
        guard specs == nil else { return }
        let s = await Task.detached { MacSpecs.read() }.value
        withAnimation(.spring) { specs = s }
    }
}

private struct SpecsSection: View {
    @ObservedObject var m = SpecsModel.shared
    @ObservedObject var mon = SystemMonitor.shared
    @State private var showSerial = false
    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Spesifikasi Mac").font(.system(size: 18, weight: .bold, design: .rounded))
                Spacer()
                if let s = m.specs {
                    PillButton(title: copied ? "Tersalin" : "Salin spesifikasi", icon: copied ? "checkmark" : "doc.on.doc") {
                        NSPasteboard.general.clearContents(); NSPasteboard.general.setString(s.summary, forType: .string)
                        withAnimation { copied = true }
                        Task { try? await Task.sleep(for: .seconds(2)); withAnimation { copied = false } }
                    }
                    PillButton(title: "Tentang Mac Ini", icon: "apple.logo") {
                        NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Utilities/System Information.app"))
                    }
                }
            }
            if let s = m.specs {
                hero(s).staggerIn(0)
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)], spacing: 14) {
                    card("Prosesor", "cpu", Theme.coral, [
                        ("Chip", s.chip),
                        ("Inti CPU", "\(s.coresTotal) inti"),
                        ("Performa", "\(s.coresP) inti"),
                        ("Efisiensi", "\(s.coresE) inti"),
                        ("Arsitektur", s.arch),
                    ]).staggerIn(1)
                    card("Grafis", "square.stack.3d.up.fill", Color(red: 0.7, green: 0.55, blue: 1), [
                        ("GPU", s.chip),
                        ("Inti GPU", s.gpuCores.isEmpty ? "–" : "\(s.gpuCores) inti"),
                        ("Dukungan", s.metal),
                    ]).staggerIn(2)
                    card("Memori", "memorychip.fill", Theme.amber, [
                        ("Kapasitas", s.memory),
                        ("Jenis", s.memoryType.isEmpty ? "Memori terpadu" : s.memoryType),
                        ("Dipakai sekarang", mon.memUsed.bytes),
                    ]).staggerIn(3)
                    card("Penyimpanan", "internaldrive.fill", Theme.teal, [
                        ("Kapasitas", s.diskSize.bytes),
                        ("Kosong", mon.diskFree > 0 ? mon.diskFree.bytes : s.diskFree.bytes),
                        ("Drive", s.diskName),
                        ("Format", s.diskFS),
                        ("Kesehatan (SMART)", s.diskSMART == "Verified" ? "Baik" : s.diskSMART),
                    ]).staggerIn(4)
                    card("Layar", "display", Color(red: 0.45, green: 0.75, blue: 1), [
                        ("Jenis", s.displayType),
                        ("Ukuran", s.screenInches.map { String(format: "%.1f inci", $0) } ?? "–"),
                        ("Resolusi asli", s.pixels),
                        ("Tampak seperti", s.looksLike),
                        ("Refresh rate", s.refresh.isEmpty ? "–" : s.refresh),
                    ]).staggerIn(5)
                    card("Baterai", "battery.100", Theme.lime, [
                        ("Kondisi", s.batteryHealth.isEmpty ? "–" : s.batteryHealth),
                        ("Kapasitas maks", s.batteryMax.isEmpty ? "–" : s.batteryMax),
                        ("Siklus", s.batteryCycles.map { "\($0)" } ?? "–"),
                        ("Isi sekarang", mon.battery.map { "\($0.percent)%\($0.charging ? " · mengisi" : "")" } ?? "–"),
                    ]).staggerIn(6)
                    card("Sistem", "apple.logo", .white, [
                        ("macOS", s.osName),
                        ("Build", s.osBuild),
                        ("Kernel", s.kernel),
                        ("Firmware", s.firmware),
                        ("Nyala sejak", Date().addingTimeInterval(-mon.uptime).formatted(date: .abbreviated, time: .shortened)),
                    ]).staggerIn(7)
                    card("Jaringan", "network", Color(red: 0.35, green: 1, blue: 0.8), [
                        ("Nama komputer", s.hostname),
                        ("IP lokal", mon.localIP),
                        ("Unduh", mon.down.rate),
                        ("Unggah", mon.up.rate),
                    ]).staggerIn(8)
                    identity(s).staggerIn(9)
                }
            } else {
                HStack(spacing: 10) { ProgressView().controlSize(.small); Text("Membaca spesifikasi…").foregroundStyle(.white.opacity(0.7)) }
                    .padding(20)
            }
        }
    }

    private func hero(_ s: MacSpecs) -> some View {
        HStack(spacing: 22) {
            Image(nsImage: NSImage(named: NSImage.computerName) ?? NSApp.applicationIconImage)
                .resizable().aspectRatio(contentMode: .fit).frame(width: 120, height: 96)
                .shadow(color: Module.monitor.accent.opacity(0.5), radius: 20)
            VStack(alignment: .leading, spacing: 6) {
                Text(s.title).font(.system(size: 26, weight: .bold, design: .rounded))
                Text([s.modelID, s.partNumber].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.system(size: 12, design: .monospaced)).foregroundStyle(.white.opacity(0.65))
                HStack(spacing: 8) {
                    chip("\(s.coresTotal)-inti CPU", "cpu")
                    if !s.gpuCores.isEmpty { chip("\(s.gpuCores)-inti GPU", "square.stack.3d.up") }
                    chip(s.memory, "memorychip")
                    chip(s.diskSize.bytes, "internaldrive")
                    chip(s.osName, "apple.logo")
                }
            }
            Spacer()
        }
        .padding(18)
        .background(LinearGradient(colors: [Module.monitor.accent.opacity(0.25), Color.black.opacity(0.2)], startPoint: .topLeading, endPoint: .bottomTrailing),
                    in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Color.white.opacity(0.18)))
    }

    private func chip(_ text: String, _ icon: String) -> some View {
        Label(text, systemImage: icon).font(.system(size: 11, weight: .semibold))
            .padding(.horizontal, 9).padding(.vertical, 4)
            .background(Color.white.opacity(0.14), in: Capsule())
    }

    private func card(_ title: String, _ icon: String, _ tint: Color, _ rows: [(String, String)]) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 7) {
                Image(systemName: icon).font(.system(size: 12, weight: .semibold)).foregroundStyle(tint)
                Text(title).font(.system(size: 13, weight: .bold))
            }
            ForEach(Array(rows.enumerated()), id: \.offset) { _, r in
                HStack(alignment: .firstTextBaseline) {
                    Text(r.0).font(.system(size: 11)).foregroundStyle(.white.opacity(0.6))
                    Spacer(minLength: 8)
                    Text(r.1.isEmpty ? "–" : r.1).font(.system(size: 12, weight: .semibold)).multilineTextAlignment(.trailing)
                        .lineLimit(1).minimumScaleFactor(0.75).textSelection(.enabled)
                        .contentTransition(.numericText()).animation(.snappy, value: r.1)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 150, alignment: .topLeading)
        .background(Color.black.opacity(0.22), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.stroke))
    }

    private func identity(_ s: MacSpecs) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 7) {
                Image(systemName: "person.text.rectangle.fill").font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.amber)
                Text("Identitas").font(.system(size: 13, weight: .bold))
            }
            HStack {
                Text("Nomor seri").font(.system(size: 11)).foregroundStyle(.white.opacity(0.6))
                Spacer()
                Text(showSerial ? s.serial : String(repeating: "•", count: 10))
                    .font(.system(size: 12, weight: .semibold, design: .monospaced)).textSelection(.enabled)
                Button { withAnimation { showSerial.toggle() } } label: { Image(systemName: showSerial ? "eye.slash" : "eye") }
                    .buttonStyle(.borderless).help(showSerial ? "Sembunyikan" : "Tampilkan nomor seri")
            }
            HStack {
                Text("Nomor model").font(.system(size: 11)).foregroundStyle(.white.opacity(0.6)); Spacer()
                Text(s.partNumber).font(.system(size: 12, weight: .semibold))
            }
            HStack {
                Text("Kunci Aktivasi").font(.system(size: 11)).foregroundStyle(.white.opacity(0.6)); Spacer()
                Label(s.activationLock ? "Aktif" : "Mati", systemImage: s.activationLock ? "lock.fill" : "lock.open")
                    .font(.system(size: 12, weight: .semibold)).foregroundStyle(s.activationLock ? Theme.lime : Theme.amber)
            }
            Button("Cek garansi di Apple") { NSWorkspace.shared.open(URL(string: "https://checkcoverage.apple.com")!) }
                .buttonStyle(.borderless).font(.system(size: 11, weight: .semibold))
            Spacer(minLength: 0)
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 150, alignment: .topLeading)
        .background(Color.black.opacity(0.22), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.stroke))
    }
}
