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
                         value: mon.memUsed.bytes, caption: L("dari {}", mon.memTotal.bytes),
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
                Text(L("{} kosong", mon.diskFree.bytes)).font(.system(size: 17, weight: .bold, design: .rounded)).contentTransition(.numericText())
                Text(L("dari {}", mon.diskTotal.bytes)).font(.system(size: 10)).foregroundStyle(.white.opacity(0.6))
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
            HStack { Spacer(); Button(L("Keluar dari Djie Clean")) { AppLife.quit() }.buttonStyle(.borderless) }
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
        NSApp.setActivationPolicy(.regular)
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
                     value: mon.memUsed.bytes, caption: L("dari {}", mon.memTotal.bytes),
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
                .monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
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
                    if let path = p.appPath {
                        Image(nsImage: IconCache.icon(path)).resizable().frame(width: compact ? 14 : 18, height: compact ? 14 : 18)
                    }
                    Text(p.display.isEmpty ? p.name : p.display)
                        .font(.system(size: compact ? 10 : 12)).lineLimit(1)
                    Spacer()
                    Text("\(Int(p.cpu))%").font(.system(size: compact ? 10 : 12, weight: .semibold)).monospacedDigit()
                    Button { target = p } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.white.opacity(0.55)) }
                        .buttonStyle(.borderless).help(L("Keluar dari {}", p.name))
                        .opacity(quitting.contains(p.pid) ? 0.3 : 1)
                }
            }
            if procs.isEmpty { Text(L("Membaca…")).font(.caption2).foregroundStyle(.white.opacity(0.5)) }
        }
        .padding(compact ? 10 : 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.black.opacity(0.22), in: RoundedRectangle(cornerRadius: compact ? 12 : 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: compact ? 12 : 16, style: .continuous).strokeBorder(Theme.stroke))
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
    private let mon = SystemMonitor.shared          // not observed: only the live tiles redraw every 2 s
    private let specs = SpecsModel.shared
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

/// A spec value: fixed text, or a live one read from the monitor (only that row redraws every 2 s).
private enum SpecValue {
    case text(String)
    case live((SystemMonitor) -> String)
}
extension SpecValue: ExpressibleByStringLiteral, ExpressibleByStringInterpolation {
    init(stringLiteral v: String) { self = .text(v) }
}
private func spec(_ v: String) -> SpecValue { .text(v) }

private struct LiveSpec: View {
    @ObservedObject var mon = SystemMonitor.shared
    let read: (SystemMonitor) -> String
    var body: some View {
        let v = read(mon)
        Text(v.isEmpty ? "–" : v)
    }
}

private struct SpecsSection: View {
    @ObservedObject var m = SpecsModel.shared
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
                hero(s)
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)], spacing: 14) {
                    card(L("Prosesor"), "cpu", Theme.coral, [
                        (L("Chip"), spec(s.chip)),
                        (L("Inti CPU"), spec(L("{} inti", s.coresTotal))),
                        (L("Performa"), spec(L("{} inti", s.coresP))),
                        (L("Efisiensi"), spec(L("{} inti", s.coresE))),
                        (L("Arsitektur"), spec(s.arch)),
                    ])
                    card(L("Grafis"), "square.stack.3d.up.fill", Color(red: 0.7, green: 0.55, blue: 1), [
                        (L("GPU"), spec(s.chip)),
                        (L("Inti GPU"), spec(s.gpuCores.isEmpty ? "–" : L("{} inti", s.gpuCores))),
                        (L("Dukungan"), spec(s.metal)),
                    ])
                    card(L("Memori"), "memorychip.fill", Theme.amber, [
                        (L("Kapasitas"), spec(s.memory)),
                        (L("Jenis"), spec(s.memoryType.isEmpty ? L("Memori terpadu") : s.memoryType)),
                                                (L("Dipakai sekarang"), .live { $0.memUsed.bytes }),
                    ])
                    card(L("Penyimpanan"), "internaldrive.fill", Theme.teal, [
                        (L("Kapasitas"), spec(s.diskSize.bytes)),
                                                (L("Kosong"), .live { $0.diskFree > 0 ? $0.diskFree.bytes : s.diskFree.bytes }),
                        (L("Drive"), spec(s.diskName)),
                        (L("Format"), spec(s.diskFS)),
                        (L("Kesehatan (SMART)"), spec(s.diskSMART == L("Verified") ? L("Baik") : s.diskSMART)),
                    ])
                    card(L("Layar"), "display", Color(red: 0.45, green: 0.75, blue: 1), [
                        (L("Jenis"), spec(s.displayType)),
                        (L("Ukuran"), spec(s.screenInches.map { String(format: L("%.1f inci"), $0) } ?? "–")),
                        (L("Resolusi asli"), spec(s.pixels)),
                        (L("Tampak seperti"), spec(s.looksLike)),
                        (L("Refresh rate"), spec(s.refresh.isEmpty ? "–" : s.refresh)),
                    ])
                    card(L("Baterai"), "battery.100", Theme.lime, [
                        (L("Kondisi"), spec(s.batteryHealth.isEmpty ? "–" : s.batteryHealth)),
                        (L("Kapasitas maks"), spec(s.batteryMax.isEmpty ? "–" : s.batteryMax)),
                        (L("Siklus"), spec(s.batteryCycles.map { "\($0)" } ?? "–")),
                                                (L("Isi sekarang"), .live { $0.battery.map { "\($0.percent)%\($0.charging ? L(" · mengisi") : "")" } ?? "–" }),
                    ])
                    card(L("Sistem"), "apple.logo", .white, [
                        ("macOS", spec(s.osName)),
                        (L("Build"), spec(s.osBuild)),
                        (L("Kernel"), spec(s.kernel)),
                        (L("Firmware"), spec(s.firmware)),
                                                (L("Nyala sejak"), spec(Date().addingTimeInterval(-ProcessInfo.processInfo.systemUptime).formatted(date: .abbreviated, time: .shortened))),
                    ])
                    card(L("Jaringan"), "network", Color(red: 0.35, green: 1, blue: 0.8), [
                        (L("Nama komputer"), spec(s.hostname)),
                                                (L("IP lokal"), .live { $0.localIP }),
                                                (L("Unduh"), .live { $0.down.rate }),
                                                (L("Unggah"), .live { $0.up.rate }),
                    ])
                    identity(s)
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
                    chip(L("{}-inti CPU", s.coresTotal), "cpu")
                    if !s.gpuCores.isEmpty { chip(L("{}-inti GPU", s.gpuCores), "square.stack.3d.up") }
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

    private func card(_ title: String, _ icon: String, _ tint: Color, _ rows: [(String, SpecValue)]) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 7) {
                Image(systemName: icon).font(.system(size: 12, weight: .semibold)).foregroundStyle(tint)
                Text(title).font(.system(size: 13, weight: .bold))
            }
            ForEach(Array(rows.enumerated()), id: \.offset) { _, r in
                HStack(alignment: .firstTextBaseline) {
                    Text(r.0).font(.system(size: 11)).foregroundStyle(.white.opacity(0.6))
                    Spacer(minLength: 8)
                    Group {
                        switch r.1 {
                        case .text(let t): Text(t.isEmpty ? "–" : t)
                        case .live(let read): LiveSpec(read: read)
                        }
                    }
                    .font(.system(size: 12, weight: .semibold)).multilineTextAlignment(.trailing)
                    .lineLimit(1).minimumScaleFactor(0.75).textSelection(.enabled)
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
