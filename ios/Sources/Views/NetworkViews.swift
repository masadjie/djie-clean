import SwiftUI

struct NetworkView: View {
    @StateObject private var speed = SpeedTest.shared
    @State private var ip: String?
    @State private var publicIP: String?
    @State private var asking = false
    @State private var devices: [NetDevice]?
    @State private var progress: Double?
    @State private var task: Task<Void, Never>?

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                VStack(spacing: 12) {
                    line(L("Koneksi"), ip != nil ? "Wi-Fi" : speed.cellular ? L("Data seluler") : L("Tidak terhubung"))
                    line(L("IP lokal"), ip ?? "–")
                    HStack {
                        Text(L("IP publik")).foregroundStyle(Theme.soft)
                        Spacer()
                        if let publicIP { Text(publicIP).monospacedDigit().textSelection(.enabled) }
                        else if asking { ProgressView() }
                        else { Button(L("Tampilkan")) { asking = true; Task { publicIP = await LocalNetwork.publicIP() ?? L("Gagal"); asking = false } }.fontWeight(.semibold).underline() }
                    }
                }
                .panel()
                Text(L("IP publik ditanyakan ke api.ipify.org, hanya saat kamu mengetuk Tampilkan.")).font(.caption).foregroundStyle(Theme.soft)
                    .frame(maxWidth: .infinity, alignment: .leading)

                if let progress {
                    VStack(spacing: 12) {
                        ProgressView(value: progress).tint(Tool.network.accent)
                        Text(L("Mencari perangkat… {}%", Int(progress * 100))).font(.subheadline).foregroundStyle(Theme.soft).monospacedDigit()
                        Button(L("Batal")) { task?.cancel() }.font(.headline).frame(minHeight: 44)
                    }
                    .panel()
                } else {
                    WideButton(title: devices == nil ? L("Pindai perangkat di Wi-Fi") : L("Pindai ulang"), icon: "dot.radiowaves.left.and.right", tint: Tool.network.accent, disabled: ip == nil) { sweep() }
                    if ip == nil { Text(L("Sambungkan ke Wi-Fi dulu untuk mencari perangkat.")).font(.subheadline).foregroundStyle(Theme.soft) }
                }
                if let devices {
                    Text(devices.isEmpty ? L("Tidak ada perangkat yang menjawab. Pastikan izin Jaringan Lokal untuk Djie Clean aktif di Pengaturan.") : L("{} perangkat menjawab. Perangkat yang tidur atau memblokir koneksi tidak terlihat.", devices.count))
                        .font(.subheadline).foregroundStyle(Theme.soft).frame(maxWidth: .infinity, alignment: .leading)
                    ForEach(devices) { d in
                        HStack(spacing: 12) {
                            Image(systemName: icon(d)).font(.title3).frame(width: 40, height: 40).background(.white.opacity(0.14), in: Circle())
                            VStack(alignment: .leading, spacing: 2) {
                                Text(d.ip == ip ? L("iPhone ini") : d.name ?? d.ip).font(.headline).lineLimit(1)
                                Text(([d.ip] + d.ports.map(LocalNetwork.portName)).joined(separator: " · ")).font(.caption).foregroundStyle(Theme.soft)
                            }
                            Spacer()
                        }
                        .panel(12)
                    }
                }
            }
            .padding(20)
        }
        .toolScreen(.network)
        .onAppear { ip = LocalNetwork.wifiIP() }
        .onDisappear { task?.cancel() }
    }

    private func line(_ a: String, _ b: String) -> some View {
        HStack { Text(a).foregroundStyle(Theme.soft); Spacer(); Text(b).fontWeight(.semibold).monospacedDigit().textSelection(.enabled) }
    }
    private func icon(_ d: NetDevice) -> String {
        if d.ip == ip || d.ports.contains(62078) { return "iphone" }
        if d.last == 1 { return "wifi.router.fill" }
        if d.ports.contains(9100) { return "printer.fill" }
        if d.ports.contains(554) { return "video.fill" }
        if d.ports.contains(445) || d.ports.contains(22) { return "desktopcomputer" }
        return "network"
    }
    private func sweep() {
        guard let ip else { return }
        progress = 0
        task = Task {
            let r = await LocalNetwork.sweep(ip) { p in Task { @MainActor in if progress != nil { progress = p } } }
            if !Task.isCancelled { devices = r }
            progress = nil
        }
    }
}

/// Lets SwiftUI roll the number between two readings.
private struct Rolling: View, Animatable {
    var value: Double
    var animatableData: Double { get { value } set { value = newValue } }
    var body: some View { Text(String(format: value >= 100 ? "%.0f" : "%.1f", max(value, 0))).monospacedDigit() }
}

struct SpeedTestView: View {
    @ObservedObject private var m = SpeedTest.shared
    private let upTint = Color(red: 0.78, green: 0.62, blue: 1)

    var body: some View {
        let upload = m.phase == .upload
        let value = upload ? m.up : m.down, tint = upload ? upTint : Tool.speedtest.accent
        ScrollView {
            VStack(spacing: 18) {
                Text(phase).font(.headline).foregroundStyle(m.phase == .failed ? Theme.amber : .white)
                ZStack {
                    Circle().trim(from: 0, to: 0.75).stroke(.white.opacity(0.13), style: StrokeStyle(lineWidth: 18, lineCap: .round)).rotationEffect(.degrees(135))
                    // 1 … 1000 Mbps on a log scale
                    Circle().trim(from: 0, to: 0.75 * min(1, log10(max(value, 1)) / 3)).stroke(tint, style: StrokeStyle(lineWidth: 18, lineCap: .round)).rotationEffect(.degrees(135))
                    VStack(spacing: 0) {
                        Rolling(value: value).font(.system(size: 64, weight: .bold, design: .rounded))
                        Text("Mbps").font(.headline).foregroundStyle(Theme.soft)
                    }
                }
                .frame(width: 250, height: 250).animation(.easeOut(duration: 0.4), value: value)
                .accessibilityElement(children: .ignore).accessibilityLabel(L("{} Mbps", Int(value)))
                HStack(spacing: 10) {
                    stat(L("Unduh"), m.down, "arrow.down", Tool.speedtest.accent)
                    stat(L("Unggah"), m.up, "arrow.up", upTint)
                    VStack(spacing: 4) {
                        Label("Ping", systemImage: "timer").font(.caption).foregroundStyle(Theme.soft)
                        Text(m.ping.map { "\(Int($0)) ms" } ?? "–").font(.system(.headline, design: .rounded)).monospacedDigit()
                    }
                    .frame(maxWidth: .infinity).panel(12)
                }
                RoundButton(title: m.running ? L("Batal") : m.phase == .idle ? L("Mulai") : L("Uji lagi"), tool: .speedtest) { if m.running { m.cancel() } else { m.start() } }
                    .padding(.vertical, 6)
                Text(m.used > 0 ? L("Data terpakai: {}", m.used.bytes) : m.cellular ? L("Kamu memakai data seluler. Pengujian bisa menghabiskan ratusan MB.") : L("Diukur sekitar 20 detik dengan server uji milik Apple."))
                    .font(.footnote).foregroundStyle(m.cellular ? Theme.amber : Theme.soft).multilineTextAlignment(.center).monospacedDigit()
                if !m.history.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(L("Riwayat")).font(.headline)
                        ForEach(m.history) { h in
                            HStack {
                                Text(h.date.medium).foregroundStyle(Theme.soft)
                                Spacer()
                                Text("↓ \(Int(h.down))  ↑ \(Int(h.up)) Mbps").fontWeight(.semibold).monospacedDigit()
                            }
                            .font(.footnote)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading).panel()
                }
            }
            .padding(20)
        }
        .toolScreen(.speedtest)
    }

    private var phase: String {
        switch m.phase {
        case .idle: L("Siap mengukur"); case .connecting: L("Menghubungkan…")
        case .download: L("Mengukur unduhan…"); case .upload: L("Mengukur unggahan…")
        case .done: L("Selesai"); case .failed: L("Pengujian gagal. Cek koneksi internet.")
        }
    }
    private func stat(_ t: String, _ v: Double, _ icon: String, _ tint: Color) -> some View {
        VStack(spacing: 4) {
            Label(t, systemImage: icon).font(.caption).foregroundStyle(tint)
            Rolling(value: v).font(.system(.headline, design: .rounded)).animation(.easeOut(duration: 0.4), value: v)
        }
        .frame(maxWidth: .infinity).panel(12)
    }
}
