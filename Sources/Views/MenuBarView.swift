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

/// Monitor page inside the main window.
struct MonitorView: View {
    @ObservedObject var mon = SystemMonitor.shared
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            ModuleHeader(module: .monitor, subtitle: "Diperbarui tiap 2 detik · ikon Djie Clean juga ada di menu bar") { EmptyView() }
            ScrollView { LiveStatsGrid().padding(.bottom, 8) }
        }
        .onAppear { mon.start() }
        .onDisappear { mon.stop() }
    }
}
