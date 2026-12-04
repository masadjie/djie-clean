import SwiftUI

/// Internet speed test using Apple's own `networkQuality` tool (Apple's test servers, no third party).
struct SpeedResult: Codable, Hashable, Identifiable {
    var id: Date { date }
    let date: Date
    let down: Double        // Mbps
    let up: Double          // Mbps
    let ping: Double?       // ms
    let rpm: Int?           // responsiveness (round-trips per minute)
    let iface: String?
}

@MainActor
final class SpeedTestModel: ObservableObject {
    static let shared = SpeedTestModel()
    enum Phase: Equatable { case idle, download, upload, done, failed(String) }

    @Published var phase: Phase = .idle
    @Published var result: SpeedResult?
    @Published var history: [SpeedResult] = []
    @Published var elapsed: Double = 0
    private var timer: Timer?
    private var process: Process?

    init() {
        if let d = UserDefaults.standard.data(forKey: "speedHistory"), let h = try? JSONDecoder().decode([SpeedResult].self, from: d) { history = h }
    }

    var running: Bool { phase == .download || phase == .upload }

    func start() {
        guard !running else { return }
        withAnimation(.spring) { phase = .download; result = nil; elapsed = 0 }
        let start = Date()
        timer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { _ in
            MainActor.assumeIsolated {
                let m = SpeedTestModel.shared
                m.elapsed = Date().timeIntervalSince(start)
                // sequential run: download first, then upload (each ~10–15 s)
                if m.phase == .download && m.elapsed > 13 { withAnimation(.spring) { m.phase = .upload } }
            }
        }
        Task.detached {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/networkQuality")
            p.arguments = ["-s", "-c", "-M", "30"]
            let out = Pipe(); p.standardOutput = out; p.standardError = FileHandle.nullDevice
            await MainActor.run { SpeedTestModel.shared.process = p }
            var parsed: SpeedResult?
            var errMsg: String?
            do {
                try p.run()
                let data = out.fileHandleForReading.readDataToEndOfFile()
                p.waitUntilExit()
                if let j = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                    let dl = (j["dl_throughput"] as? NSNumber)?.doubleValue ?? 0
                    let ul = (j["ul_throughput"] as? NSNumber)?.doubleValue ?? 0
                    let rpm = (j["responsiveness"] as? NSNumber)?.intValue ?? (j["dl_responsiveness"] as? NSNumber)?.intValue
                    let rtt = (j["base_rtt"] as? NSNumber)?.doubleValue
                    if dl > 0 || ul > 0 {
                        parsed = SpeedResult(date: Date(), down: dl / 1_000_000, up: ul / 1_000_000, ping: rtt, rpm: rpm, iface: j["interface_name"] as? String)
                    } else { errMsg = (j["error_code"] as? NSNumber).map { L("Gagal (kode {})", $0) } ?? L("Tidak ada koneksi internet.") }
                } else { errMsg = p.terminationStatus == 15 ? L("Dibatalkan.") : L("Tidak ada koneksi internet.") }
            } catch { errMsg = error.localizedDescription }
            let r = parsed, e = errMsg
            await MainActor.run { SpeedTestModel.shared.finish(r, e) }
        }
    }

    func cancel() { process?.terminate() }

    private func finish(_ r: SpeedResult?, _ error: String?) {
        timer?.invalidate(); timer = nil; process = nil
        withAnimation(.spring(response: 0.7, dampingFraction: 0.75)) {
            if let r {
                result = r
                history = Array(([r] + history).prefix(8))
                if let d = try? JSONEncoder().encode(history) { UserDefaults.standard.set(d, forKey: "speedHistory") }
                phase = .done
            } else { phase = .failed(error ?? L("Gagal.")) }
        }
    }
}

struct SpeedTestView: View {
    @ObservedObject var m = SpeedTestModel.shared
    @ObservedObject var net = NetworkModel.shared

    var body: some View {
        VStack(spacing: 16) {
            ModuleHeader(module: .speedtest, subtitle: L("Kecepatan internet diukur dengan server uji milik Apple (networkQuality)")) {
                if let s = net.info.ssid { Label(s, systemImage: "wifi").font(.system(size: 12, weight: .semibold)) }
            }
            HStack(spacing: 22) {
                Gauge(title: L("Unduh"), icon: "arrow.down.circle.fill", value: m.result?.down,
                      active: m.phase == .download, tint: Module.speedtest.accent)
                Gauge(title: L("Unggah"), icon: "arrow.up.circle.fill", value: m.result?.up,
                      active: m.phase == .upload, tint: Color(red: 0.75, green: 0.55, blue: 1))
            }
            .frame(maxHeight: .infinity)
            HStack(spacing: 12) {
                stat(L("Ping"), m.result?.ping.map { String(format: "%.0f ms", $0) } ?? "–", "timer")
                stat(L("Responsivitas"), rpmText, "bolt.horizontal.fill")
                stat(L("Kualitas"), quality, "star.fill")
                stat(L("Antarmuka"), m.result?.iface ?? net.info.iface, "network")
            }
            if case .failed(let e) = m.phase {
                Label(e, systemImage: "exclamationmark.triangle.fill").foregroundStyle(Theme.amber).font(.callout)
            }
            HStack(alignment: .bottom) {
                history
                Spacer()
                RoundActionButton(title: m.running ? L("Batal") : (m.result == nil ? L("Mulai") : L("Uji lagi")),
                                  caption: m.running ? (m.phase == .download ? L("Mengukur unduhan…") : L("Mengukur unggahan…")) : nil) {
                    if m.running { m.cancel() } else { m.start() }
                }
                Spacer()
                Color.clear.frame(width: 260, height: 1)
            }
        }
        .task { await net.loadInfo() }
    }

    private var rpmText: String {
        guard let r = m.result?.rpm else { return "–" }
        return "\(r) RPM"
    }
    private var quality: String {
        guard let r = m.result else { return "–" }
        let rpm = r.rpm ?? 0
        if r.down >= 100 && rpm >= 800 { return L("Sangat baik") }
        if r.down >= 25 && rpm >= 300 { return L("Baik") }
        if r.down >= 8 { return L("Cukup") }
        return L("Lambat")
    }

    private func stat(_ title: String, _ value: String, _ icon: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(title, systemImage: icon).font(.system(size: 11, weight: .semibold)).foregroundStyle(.white.opacity(0.7))
            Text(value).font(.system(size: 17, weight: .bold, design: .rounded)).contentTransition(.numericText()).lineLimit(1)
        }
        .padding(12).frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.stroke))
    }

    private var history: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(L("Riwayat")).font(.system(size: 11, weight: .semibold)).foregroundStyle(.white.opacity(0.7))
            if m.history.isEmpty { Text(L("Belum ada pengujian")).font(.caption).foregroundStyle(.white.opacity(0.5)) }
            ForEach(m.history.prefix(4)) { h in
                HStack(spacing: 8) {
                    Text(h.date.formatted(date: .abbreviated, time: .shortened)).foregroundStyle(.white.opacity(0.6))
                    Text("↓ \(String(format: "%.0f", h.down))").fontWeight(.semibold)
                    Text("↑ \(String(format: "%.0f", h.up))").fontWeight(.semibold)
                    Text("Mbps").foregroundStyle(.white.opacity(0.5))
                }
                .font(.system(size: 10, design: .rounded))
            }
        }
        .frame(width: 260, alignment: .leading)
    }
}

/// Semicircle speed gauge (0–1000 Mbps on a log-ish scale) with a sweeping needle while measuring.
private struct Gauge: View {
    let title: String
    let icon: String
    let value: Double?
    let active: Bool
    let tint: Color
    @State private var sweep = false

    private func fraction(_ mbps: Double) -> Double { min(1, log10(max(mbps, 1)) / 3) }   // 1, 10, 100, 1000

    var body: some View {
        let f = value.map(fraction) ?? (active ? (sweep ? 0.75 : 0.2) : 0)
        VStack(spacing: 6) {
            ZStack {
                Circle().trim(from: 0, to: 0.5).stroke(Color.white.opacity(0.12), style: StrokeStyle(lineWidth: 16, lineCap: .round))
                    .rotationEffect(.degrees(180))
                Circle().trim(from: 0, to: 0.5 * f)
                    .stroke(AngularGradient(colors: [tint.opacity(0.5), tint, .white], center: .center, startAngle: .degrees(180), endAngle: .degrees(360)),
                            style: StrokeStyle(lineWidth: 16, lineCap: .round))
                    .rotationEffect(.degrees(180))
                    .shadow(color: tint.opacity(0.7), radius: 12)
                ForEach(["1", "10", "100", "1000"].indices, id: \.self) { i in
                    let a = Double(i) / 3 * .pi
                    Text(["1", "10", "100", "1G"][i]).font(.system(size: 9, weight: .semibold)).foregroundStyle(.white.opacity(0.5))
                        .offset(x: -cos(a) * 128, y: -sin(a) * 128)
                }
                Capsule().fill(.white).frame(width: 4, height: 92).offset(y: -46)
                    .rotationEffect(.degrees(-90 + 180 * f))
                    .shadow(color: tint, radius: 6)
                Circle().fill(.white).frame(width: 14, height: 14)
                VStack(spacing: 0) {
                    Text(value.map { String(format: $0 >= 100 ? "%.0f" : "%.1f", $0) } ?? (active ? "…" : "–"))
                        .font(.system(size: 34, weight: .bold, design: .rounded)).contentTransition(.numericText())
                    Text("Mbps").font(.system(size: 12, weight: .semibold)).foregroundStyle(.white.opacity(0.6))
                }
                .offset(y: 46)
            }
            .frame(width: 240, height: 200)
            .animation(.spring(response: 1.1, dampingFraction: 0.6), value: f)
            Label(title, systemImage: icon).font(.system(size: 14, weight: .semibold)).foregroundStyle(active ? tint : .white)
        }
        .padding(18)
        .frame(maxWidth: .infinity)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(active ? tint.opacity(0.6) : Theme.stroke))
        .onChange(of: active) { start() }
        .onAppear { start() }
    }

    private func start() {
        sweep = false
        guard active else { return }
        withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) { sweep = true }
    }
}
