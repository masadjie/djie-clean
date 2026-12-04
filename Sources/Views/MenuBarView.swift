import SwiftUI

/// Popover shown when the Djie Clean icon in the menu bar is clicked.
struct MenuBarDashboard: View {
    @ObservedObject var mon = SystemMonitor.shared
    @ObservedObject var specs = SpecsModel.shared
    @EnvironmentObject var state: AppState
    @Environment(\.openWindow) private var openWindow
    @State private var showSettings = false
    @State private var loginOn = LoginItem.enabled
    @State private var alertsOn = HealthAlerts.shared.enabled

    var body: some View {
        VStack(spacing: 10) {
            healthCard
            if showSettings { settings.transition(.move(edge: .top).combined(with: .opacity)) }
            diskTile
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                MiniTile(title: L("Memori"), icon: "memorychip.fill", tint: Theme.amber,
                         value: mon.memUsed.bytes, caption: "dari \(mon.memTotal.bytes)",
                         fraction: mon.memTotal > 0 ? Double(mon.memUsed) / Double(mon.memTotal) : 0)
                MiniTile(title: L("CPU"), icon: "cpu.fill", tint: Theme.coral, value: "\(Int(mon.cpu * 100))%", caption: L("beban prosesor"),
                         history: mon.cpuHistory)
                MiniTile(title: L("Jaringan"), icon: "arrow.up.arrow.down", tint: Color(red: 0.45, green: 0.75, blue: 1),
                         value: "↓ \(mon.down.rate)", caption: "↑ \(mon.up.rate)",
                         history: mon.downHistory.map { $0 / max(mon.downHistory.max() ?? 1, 1) })
                if let b = mon.battery {
                    MiniTile(title: L("Baterai"), icon: b.charging ? "battery.100.bolt" : "battery.75", tint: Theme.lime,
                             value: "\(b.percent)%", caption: b.charging ? L("mengisi daya") : b.onAC ? L("terhubung listrik") : b.minutesLeft.map { L("±{} j {} m lagi", $0 / 60, $0 % 60) } ?? L("memakai baterai"),
                             fraction: Double(b.percent) / 100)
                } else {
                    MiniTile(title: L("Nyala"), icon: "clock.fill", tint: Theme.lime, value: uptimeText, caption: L("sejak dinyalakan"))
                }
            }
            TopProcsTile(procs: mon.topProcs, compact: true)
            footer
        }
        .padding(12)
        .frame(width: 372)
        .background(AnimatedBackground(module: .dashboard))
        .foregroundStyle(.white)
        .preferredColorScheme(.dark)
        .animation(.spring(response: 0.4, dampingFraction: 0.85), value: showSettings)
        .onAppear { mon.start(); loginOn = LoginItem.enabled; alertsOn = HealthAlerts.shared.enabled; Task { await specs.load() } }
        .onDisappear { mon.stop() }
    }

    private var healthCard: some View {
        let h = mon.health
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 3) {
                    (Text(L("Kesehatan Mac: ")).foregroundStyle(.white) + Text(h.label).foregroundStyle(h.color))
                        .font(.system(size: 19, weight: .bold, design: .rounded))
                        .contentTransition(.numericText()).animation(.snappy, value: h.label)
                    Text(specs.specs?.title ?? L("Mac")).font(.system(size: 11)).foregroundStyle(.white.opacity(0.65))
                }
                Spacer()
                Image(nsImage: NSImage(named: NSImage.computerName) ?? NSApp.applicationIconImage)
                    .resizable().aspectRatio(contentMode: .fit).frame(width: 64, height: 44)
                    .shadow(color: h.color.opacity(0.5), radius: 12)
            }
            ForEach(mon.issues) { i in
                Button { open(i.module) } label: {
                    HStack(spacing: 8) {
                        Image(systemName: i.icon).foregroundStyle(Theme.amber).frame(width: 16)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(i.title).font(.system(size: 11, weight: .semibold))
                            Text(i.detail).font(.system(size: 10)).foregroundStyle(.white.opacity(0.6))
                        }
                        Spacer()
                        Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold)).foregroundStyle(.white.opacity(0.5))
                    }
                    .padding(8).background(Color.black.opacity(0.2), in: RoundedRectangle(cornerRadius: 9))
                }
                .buttonStyle(PressableStyle())
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding(14)
        .background(LinearGradient(colors: [Color.white.opacity(0.14), Color.white.opacity(0.05)], startPoint: .top, endPoint: .bottom),
                    in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.white.opacity(0.14)))
    }

    private var diskTile: some View {
        let used = mon.diskTotal > 0 ? 1 - Double(mon.diskFree) / Double(mon.diskTotal) : 0
        return HStack(spacing: 12) {
            ZStack {
                Circle().stroke(Color.white.opacity(0.15), lineWidth: 6)
                Circle().trim(from: 0, to: used).stroke(LinearGradient(colors: [Theme.teal, Theme.lime], startPoint: .top, endPoint: .bottom),
                                                         style: StrokeStyle(lineWidth: 6, lineCap: .round))
                    .rotationEffect(.degrees(-90)).animation(.spring(response: 0.8), value: used)
                Image(systemName: "internaldrive.fill").font(.system(size: 14))
            }
            .frame(width: 46, height: 46)
            VStack(alignment: .leading, spacing: 2) {
                Text(L("Macintosh HD")).font(.system(size: 11, weight: .semibold)).foregroundStyle(.white.opacity(0.7))
                Text("\(mon.diskFree.bytes) kosong").font(.system(size: 17, weight: .bold, design: .rounded)).contentTransition(.numericText())
                Text("dari \(mon.diskTotal.bytes)").font(.system(size: 10)).foregroundStyle(.white.opacity(0.6))
            }
            Spacer()
            Button { open(.dashboard) } label: {
                Text(L("Bersihkan")).font(.system(size: 12, weight: .semibold))
                    .padding(.horizontal, 14).padding(.vertical, 7)
                    .background(LinearGradient(colors: [Module.dashboard.accent, Module.dashboard.tint], startPoint: .leading, endPoint: .trailing), in: Capsule())
                    .shadow(color: Module.dashboard.accent.opacity(0.5), radius: 8)
            }
            .buttonStyle(PressableStyle())
        }
        .padding(12)
        .background(Color.black.opacity(0.22), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.stroke))
    }

    private var settings: some View {
        VStack(spacing: 8) {
            Toggle(L("Jalankan saat login"), isOn: $loginOn).onChange(of: loginOn) { LoginItem.set(loginOn) }
            Toggle(L("Peringatan kesehatan Mac"), isOn: $alertsOn).onChange(of: alertsOn) {
                HealthAlerts.shared.enabled = alertsOn
                if alertsOn { SystemMonitor.shared.startBackground() }
            }
            HStack { Text(L("Bahasa")); Spacer(); LanguagePicker() }
            HStack { Spacer(); Button(L("Keluar dari Djie Clean")) { NSApp.terminate(nil) }.buttonStyle(.borderless) }
        }
        .toggleStyle(.switch).controlSize(.small).font(.system(size: 12))
        .padding(12)
        .background(Color.black.opacity(0.25), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var footer: some View {
        HStack(spacing: 8) {
            footerIcon("gauge.with.dots.needle.67percent", L("Monitor")) { open(.monitor) }
            Spacer()
            Button { open(nil) } label: {
                Text(L("Buka Djie Clean")).font(.system(size: 13, weight: .semibold))
            }
            .buttonStyle(.plain)
            Spacer()
            footerIcon("sparkles", L("Pindai Cerdas")) { open(.dashboard) }
            footerIcon(showSettings ? "xmark" : "gearshape.fill", L("Pengaturan")) { showSettings.toggle() }
        }
        .padding(.top, 4)
    }

    private func footerIcon(_ icon: String, _ help: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 13, weight: .semibold))
                .frame(width: 30, height: 30)
                .background(Color.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .contentTransition(.symbolEffect(.replace))
        }
        .buttonStyle(PressableStyle()).help(help)
    }

    private var uptimeText: String {
        let h = Int(mon.uptime) / 3600, d = h / 24
        return d > 0 ? L("{} h {} j", d, h % 24) : L("{} j {} m", h, Int(mon.uptime) / 60 % 60)
    }

    private func open(_ module: Module?) {
        if let module { state.requestedModule = module }
        openWindow(id: "main")
        NSApp.activate(ignoringOtherApps: true)
    }
}

private struct MiniTile: View {
    let title: String
    let icon: String
    let tint: Color
    let value: String
    let caption: String
    var fraction: Double? = nil
    var history: [Double]? = nil
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 5) {
                Image(systemName: icon).font(.system(size: 10, weight: .semibold)).foregroundStyle(tint)
                Text(title).font(.system(size: 10, weight: .semibold)).foregroundStyle(.white.opacity(0.7))
            }
            Text(value).font(.system(size: 15, weight: .bold, design: .rounded)).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.6).contentTransition(.numericText()).animation(.snappy, value: value)
            if let fraction {
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.12))
                        Capsule().fill(tint).frame(width: g.size.width * min(max(fraction, 0), 1)).animation(.spring(response: 0.6), value: fraction)
                    }
                }.frame(height: 5)
            } else if let history {
                Sparkline(values: history, tint: tint).frame(height: 16)
            }
            Text(caption).font(.system(size: 9)).foregroundStyle(.white.opacity(0.6)).lineLimit(1)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.black.opacity(0.22), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.stroke))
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
            StatTile(title: L("Disk"), icon: "internaldrive.fill", tint: Theme.teal, compact: compact,
                     value: mon.diskFree.bytes, caption: L("kosong dari {}", mon.diskTotal.bytes),
                     fraction: mon.diskTotal > 0 ? 1 - Double(mon.diskFree) / Double(mon.diskTotal) : 0)
            StatTile(title: L("Memori"), icon: "memorychip.fill", tint: Theme.amber, compact: compact,
                     value: mon.memUsed.bytes, caption: "dari \(mon.memTotal.bytes)",
                     fraction: mon.memTotal > 0 ? Double(mon.memUsed) / Double(mon.memTotal) : 0)
            StatTile(title: L("CPU"), icon: "cpu.fill", tint: Theme.coral, compact: compact,
                     value: "\(Int(mon.cpu * 100))%", caption: L("beban prosesor"), history: mon.cpuHistory)
            StatTile(title: L("Jaringan"), icon: "arrow.up.arrow.down", tint: Color(red: 0.45, green: 0.7, blue: 1), compact: compact,
                     value: "↓ \(mon.down.rate)", caption: "↑ \(mon.up.rate) · \(mon.localIP)",
                     history: mon.downHistory.map { $0 / max(mon.downHistory.max() ?? 1, 1) })
            if let b = mon.battery {
                StatTile(title: L("Baterai"), icon: b.charging ? "battery.100.bolt" : "battery.75", tint: Theme.lime, compact: compact,
                         value: "\(b.percent)%", caption: b.charging ? L("mengisi daya") : b.onAC ? L("terhubung ke listrik") : b.minutesLeft.map { L("sisa ±{} j {} m", $0 / 60, $0 % 60) } ?? L("memakai baterai"),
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
    @State private var target: SystemMonitor.Proc?
    @State private var quitting: Set<Int32> = []

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 4 : 6) {
            HStack(spacing: 6) {
                Image(systemName: "flame.fill").font(.system(size: compact ? 10 : 12)).foregroundStyle(Theme.amber)
                Text(L("Paling berat")).font(.system(size: compact ? 10 : 12, weight: .semibold)).foregroundStyle(.white.opacity(0.75))
            }
            ForEach(procs.filter { $0.name != L("Djie Clean") }.prefix(compact ? 3 : 5)) { p in
                HStack(spacing: 6) {
                    if let app = NSRunningApplication(processIdentifier: p.pid), let icon = app.icon {
                        Image(nsImage: icon).resizable().frame(width: compact ? 14 : 18, height: compact ? 14 : 18)
                    }
                    Text(NSRunningApplication(processIdentifier: p.pid)?.localizedName ?? p.name)
                        .font(.system(size: compact ? 10 : 12)).lineLimit(1)
                    Spacer()
                    Text("\(Int(p.cpu))%").font(.system(size: compact ? 10 : 12, weight: .semibold)).monospacedDigit()
                    Button { target = p } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.white.opacity(0.55)) }
                        .buttonStyle(.borderless).help(L("Keluar dari {}", p.name))
                        .opacity(quitting.contains(p.pid) ? 0.3 : 1)
                }
                .transition(.opacity)
            }
            if procs.isEmpty { Text(L("Membaca…")).font(.caption2).foregroundStyle(.white.opacity(0.5)) }
        }
        .padding(compact ? 10 : 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.black.opacity(0.22), in: RoundedRectangle(cornerRadius: compact ? 12 : 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: compact ? 12 : 16, style: .continuous).strokeBorder(Theme.stroke))
        .animation(.easeOut(duration: 0.3), value: procs.map(\.pid))
        .confirmationDialog(L("Keluar dari {}?", target?.name ?? ""), isPresented: Binding(get: { target != nil }, set: { if !$0 { target = nil } })) {
            Button(L("Keluar")) { if let t = target { quitting.insert(t.pid); _ = ProcessKiller.quit(t.pid, force: false) } }
            Button(L("Paksa keluar"), role: .destructive) { if let t = target { quitting.insert(t.pid); _ = ProcessKiller.quit(t.pid, force: true) } }
        } message: { Text(L("\"Keluar\" memberi kesempatan app menyimpan pekerjaan. \"Paksa keluar\" langsung menutup dan pekerjaan yang belum disimpan bisa hilang.")) }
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
        guard let b = battery else { return L("Listrik") }
        return L("Baterai {}%{}", b.percent, b.charging ? " ⚡︎" : "")
    }
}

/// Monitor page inside the main window: live stats + full Mac specifications.
struct MonitorView: View {
    @ObservedObject var mon = SystemMonitor.shared
    @ObservedObject var specs = SpecsModel.shared
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            ModuleHeader(module: .monitor, subtitle: L("Diperbarui tiap 2 detik · ikon Djie Clean juga ada di menu bar")) { EmptyView() }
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
                Text(L("Spesifikasi Mac")).font(.system(size: 18, weight: .bold, design: .rounded))
                Spacer()
                if let s = m.specs {
                    PillButton(title: copied ? L("Tersalin") : L("Salin spesifikasi"), icon: copied ? "checkmark" : "doc.on.doc") {
                        NSPasteboard.general.clearContents(); NSPasteboard.general.setString(s.summary, forType: .string)
                        withAnimation { copied = true }
                        Task { try? await Task.sleep(for: .seconds(2)); withAnimation { copied = false } }
                    }
                    PillButton(title: L("Tentang Mac Ini"), icon: "apple.logo") {
                        NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Utilities/System Information.app"))
                    }
                }
            }
            if let s = m.specs {
                hero(s).staggerIn(0)
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)], spacing: 14) {
                    card(L("Prosesor"), "cpu", Theme.coral, [
                        (L("Chip"), s.chip),
                        (L("Inti CPU"), "\(s.coresTotal) inti"),
                        (L("Performa"), "\(s.coresP) inti"),
                        (L("Efisiensi"), "\(s.coresE) inti"),
                        (L("Arsitektur"), s.arch),
                    ]).staggerIn(1)
                    card(L("Grafis"), "square.stack.3d.up.fill", Color(red: 0.7, green: 0.55, blue: 1), [
                        (L("GPU"), s.chip),
                        (L("Inti GPU"), s.gpuCores.isEmpty ? "–" : "\(s.gpuCores) inti"),
                        (L("Dukungan"), s.metal),
                    ]).staggerIn(2)
                    card(L("Memori"), "memorychip.fill", Theme.amber, [
                        (L("Kapasitas"), s.memory),
                        (L("Jenis"), s.memoryType.isEmpty ? L("Memori terpadu") : s.memoryType),
                        (L("Dipakai sekarang"), mon.memUsed.bytes),
                    ]).staggerIn(3)
                    card(L("Penyimpanan"), "internaldrive.fill", Theme.teal, [
                        (L("Kapasitas"), s.diskSize.bytes),
                        (L("Kosong"), mon.diskFree > 0 ? mon.diskFree.bytes : s.diskFree.bytes),
                        (L("Drive"), s.diskName),
                        (L("Format"), s.diskFS),
                        (L("Kesehatan (SMART)"), s.diskSMART == L("Verified") ? L("Baik") : s.diskSMART),
                    ]).staggerIn(4)
                    card(L("Layar"), "display", Color(red: 0.45, green: 0.75, blue: 1), [
                        (L("Jenis"), s.displayType),
                        (L("Ukuran"), s.screenInches.map { String(format: L("%.1f inci"), $0) } ?? "–"),
                        (L("Resolusi asli"), s.pixels),
                        (L("Tampak seperti"), s.looksLike),
                        (L("Refresh rate"), s.refresh.isEmpty ? "–" : s.refresh),
                    ]).staggerIn(5)
                    card(L("Baterai"), "battery.100", Theme.lime, [
                        (L("Kondisi"), s.batteryHealth.isEmpty ? "–" : s.batteryHealth),
                        (L("Kapasitas maks"), s.batteryMax.isEmpty ? "–" : s.batteryMax),
                        (L("Siklus"), s.batteryCycles.map { "\($0)" } ?? "–"),
                        (L("Isi sekarang"), mon.battery.map { "\($0.percent)%\($0.charging ? " · mengisi" : "")" } ?? "–"),
                    ]).staggerIn(6)
                    card(L("Sistem"), "apple.logo", .white, [
                        ("macOS", s.osName),
                        (L("Build"), s.osBuild),
                        (L("Kernel"), s.kernel),
                        (L("Firmware"), s.firmware),
                        (L("Nyala sejak"), Date().addingTimeInterval(-mon.uptime).formatted(date: .abbreviated, time: .shortened)),
                    ]).staggerIn(7)
                    card(L("Jaringan"), "network", Color(red: 0.35, green: 1, blue: 0.8), [
                        (L("Nama komputer"), s.hostname),
                        (L("IP lokal"), mon.localIP),
                        (L("Unduh"), mon.down.rate),
                        (L("Unggah"), mon.up.rate),
                    ]).staggerIn(8)
                    identity(s).staggerIn(9)
                }
            } else {
                HStack(spacing: 10) { ProgressView().controlSize(.small); Text(L("Membaca spesifikasi…")).foregroundStyle(.white.opacity(0.7)) }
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
                Text(L("Identitas")).font(.system(size: 13, weight: .bold))
            }
            HStack {
                Text(L("Nomor seri")).font(.system(size: 11)).foregroundStyle(.white.opacity(0.6))
                Spacer()
                Text(showSerial ? s.serial : String(repeating: "•", count: 10))
                    .font(.system(size: 12, weight: .semibold, design: .monospaced)).textSelection(.enabled)
                Button { withAnimation { showSerial.toggle() } } label: { Image(systemName: showSerial ? "eye.slash" : "eye") }
                    .buttonStyle(.borderless).help(showSerial ? L("Sembunyikan") : L("Tampilkan nomor seri"))
            }
            HStack {
                Text(L("Nomor model")).font(.system(size: 11)).foregroundStyle(.white.opacity(0.6)); Spacer()
                Text(s.partNumber).font(.system(size: 12, weight: .semibold))
            }
            HStack {
                Text(L("Kunci Aktivasi")).font(.system(size: 11)).foregroundStyle(.white.opacity(0.6)); Spacer()
                Label(s.activationLock ? L("Aktif") : L("Mati"), systemImage: s.activationLock ? "lock.fill" : "lock.open")
                    .font(.system(size: 12, weight: .semibold)).foregroundStyle(s.activationLock ? Theme.lime : Theme.amber)
            }
            Button(L("Cek garansi di Apple")) { NSWorkspace.shared.open(URL(string: "https://checkcoverage.apple.com")!) }
                .buttonStyle(.borderless).font(.system(size: 11, weight: .semibold))
            Spacer(minLength: 0)
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 150, alignment: .topLeading)
        .background(Color.black.opacity(0.22), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.stroke))
    }
}
