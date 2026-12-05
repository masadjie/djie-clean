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
    enum Phase: Equatable { case idle, connecting, download, upload, done, failed(String) }

    @Published var phase: Phase = .idle
    @Published var result: SpeedResult?
    @Published var history: [SpeedResult] = []
    /// Live readings while the test runs (Mbps), streamed from networkQuality's progress line.
    @Published var liveDown: Double = 0
    @Published var liveUp: Double = 0
    @Published var liveRPM: Int = 0
    @Published var downSamples: [Double] = []
    @Published var upSamples: [Double] = []
    private var process: Process?

    init() {
        if let d = UserDefaults.standard.data(forKey: "speedHistory"), let h = try? JSONDecoder().decode([SpeedResult].self, from: d) { history = h }
    }

    var running: Bool { phase == .connecting || phase == .download || phase == .upload }
    /// What the gauges show: the live value while testing, the final result afterwards.
    var down: Double { result?.down ?? liveDown }
    var up: Double { result?.up ?? liveUp }

    func start() {
        guard !running else { return }
        withAnimation(.spring) {
            phase = .connecting; result = nil; liveDown = 0; liveUp = 0; liveRPM = 0; downSamples = []; upSamples = []
        }
        // networkQuality only prints its live progress to a terminal, so run it under a pseudo-terminal (`script`).
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/script")
        p.arguments = ["-q", "/dev/null", "/usr/bin/networkQuality", "-s"]
        let out = Pipe()
        p.standardOutput = out; p.standardError = out; p.standardInput = FileHandle.nullDevice
        let buffer = LineBuffer()
        out.fileHandleForReading.readabilityHandler = { h in
            let d = h.availableData
            guard !d.isEmpty else { h.readabilityHandler = nil; return }
            for line in buffer.feed(d) { Task { @MainActor in SpeedTestModel.shared.handle(line) } }
        }
        p.terminationHandler = { proc in
            out.fileHandleForReading.readabilityHandler = nil
            let rest = buffer.flush()
            let status = proc.terminationStatus
            Task { @MainActor in
                let m = SpeedTestModel.shared
                rest.forEach { m.handle($0) }
                m.finish(status)
            }
        }
        process = p
        summary = [:]
        do { try p.run() } catch { phase = .failed(error.localizedDescription) }
    }

    func cancel() {
        guard let p = process else { return }
        cancelled = true
        let k = Process(); k.executableURL = URL(fileURLWithPath: "/usr/bin/pkill"); k.arguments = ["-TERM", "-P", "\(p.processIdentifier)"]
        try? k.run()
        p.terminate()
    }

    private var summary: [String: Double] = [:]
    private var cancelled = false

    private static let live = try! NSRegularExpression(pattern: #"Downlink: ([\d.]+) Mbps, (\d+) RPM - Uplink: ([\d.]+) Mbps, (\d+) RPM"#)
    private static func num(_ line: String, _ pattern: String) -> Double? {
        guard let r = line.range(of: pattern, options: .regularExpression) else { return nil }
        let m = line[r].split(whereSeparator: { !"0123456789.".contains($0) }).first
        return m.flatMap { Double($0) }
    }

    private func handle(_ line: String) {
        let ns = line as NSString
        if let m = Self.live.firstMatch(in: line, range: NSRange(location: 0, length: ns.length)) {
            let d = Double(ns.substring(with: m.range(at: 1))) ?? 0, dr = Int(ns.substring(with: m.range(at: 2))) ?? 0
            let u = Double(ns.substring(with: m.range(at: 3))) ?? 0, ur = Int(ns.substring(with: m.range(at: 4))) ?? 0
            let next: Phase = u > 0 ? .upload : (d > 0 ? .download : .connecting)
            if next != phase, running { withAnimation(.spring(response: 0.6, dampingFraction: 0.8)) { phase = next } }
            liveDown = d; liveUp = u; liveRPM = max(dr, ur)
            if next == .download { downSamples = Array((downSamples + [d]).suffix(60)) }
            if next == .upload { upSamples = Array((upSamples + [u]).suffix(60)) }
            return
        }
        if line.contains("Uplink capacity") { summary["up"] = Self.num(line, #"[\d.]+ Mbps"#) }
        else if line.contains("Downlink capacity") { summary["down"] = Self.num(line, #"[\d.]+ Mbps"#) }
        else if line.contains("Downlink Responsiveness") { summary["rpm"] = Self.num(line, #"\d+ RPM"#) }
        else if line.contains("Idle Latency") { summary["ping"] = Self.num(line, #"[\d.]+ milliseconds"#) }
    }

    private func finish(_ status: Int32) {
        process = nil
        let wasCancelled = cancelled; cancelled = false
        withAnimation(.spring(response: 0.7, dampingFraction: 0.75)) {
            if let d = summary["down"], let u = summary["up"], d > 0 || u > 0 {
                let r = SpeedResult(date: Date(), down: d, up: u, ping: summary["ping"], rpm: summary["rpm"].map { Int($0) },
                                    iface: NetworkModel.shared.info.iface)
                result = r
                history = Array(([r] + history).prefix(8))
                if let data = try? JSONEncoder().encode(history) { UserDefaults.standard.set(data, forKey: "speedHistory") }
                phase = .done
            } else if wasCancelled {
                phase = .idle; liveDown = 0; liveUp = 0
            } else {
                phase = .failed(L("Tidak ada koneksi internet."))
            }
        }
    }
}

/// Splits a byte stream into lines on \r or \n and strips terminal escape codes.
private final class LineBuffer: @unchecked Sendable {
    private var pending = ""
    private let lock = NSLock()
    func feed(_ d: Data) -> [String] {
        lock.lock(); defer { lock.unlock() }
        pending += String(decoding: d, as: UTF8.self)
        var parts = pending.components(separatedBy: CharacterSet(charactersIn: "\r\n"))
        pending = parts.removeLast()
        return parts.map(Self.clean).filter { !$0.isEmpty }
    }
    func flush() -> [String] {
        lock.lock(); defer { lock.unlock() }
        let r = [Self.clean(pending)].filter { !$0.isEmpty }; pending = ""; return r
    }
    private static func clean(_ s: String) -> String {
        s.replacingOccurrences(of: "\u{1B}\\[[0-9;]*[A-Za-z]", with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines.union(.controlCharacters))
    }
}

struct SpeedTestView: View {
    @ObservedObject var m = SpeedTestModel.shared
    @ObservedObject var net = NetworkModel.shared

    var body: some View {
        VStack(spacing: 14) {
            ModuleHeader(module: .speedtest, subtitle: L("Kecepatan internet diukur dengan server uji milik Apple (networkQuality)")) {
                if let s = net.info.ssid { Label(s, systemImage: "wifi").font(.system(size: 12, weight: .semibold)) }
            }
            phaseChip
            HStack(spacing: 22) {
                Gauge(title: L("Unduh"), icon: "arrow.down.circle.fill", value: m.down, samples: m.downSamples,
                      active: m.phase == .download, finished: m.result != nil || m.phase == .upload,
                      tint: Module.speedtest.accent)
                Gauge(title: L("Unggah"), icon: "arrow.up.circle.fill", value: m.up, samples: m.upSamples,
                      active: m.phase == .upload, finished: m.result != nil,
                      tint: Color(red: 0.75, green: 0.55, blue: 1))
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
                RoundActionButton(title: m.running ? L("Batal") : (m.result == nil ? L("Mulai") : L("Uji lagi")), busy: false) {
                    if m.running { m.cancel() } else { m.start() }
                }
                Spacer()
                Color.clear.frame(width: 260, height: 1)
            }
        }
        .task { await net.loadInfo() }
    }

    private var phaseChip: some View {
        let (text, icon): (String, String) = switch m.phase {
        case .idle: (L("Siap mengukur"), "speedometer")
        case .connecting: (L("Menghubungkan ke server Apple…"), "antenna.radiowaves.left.and.right")
        case .download: (L("Mengukur unduhan…"), "arrow.down")
        case .upload: (L("Mengukur unggahan…"), "arrow.up")
        case .done: (L("Selesai"), "checkmark.seal.fill")
        case .failed: (L("Gagal"), "exclamationmark.triangle.fill")
        }
        return HStack(spacing: 8) {
            if m.running { PulseDot(color: Module.speedtest.accent) } else { Image(systemName: icon) }
            Text(text).contentTransition(.opacity)
        }
        .font(.system(size: 13, weight: .semibold))
        .padding(.horizontal, 14).padding(.vertical, 7)
        .background(Color.white.opacity(0.1), in: Capsule())
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.15)))
        .animation(.snappy, value: text)
    }

    private var rpmText: String {
        if m.running { return m.liveRPM > 0 ? "\(m.liveRPM) RPM" : "…" }
        guard let r = m.result?.rpm else { return "–" }
        return "\(r) RPM"
    }
    private var quality: String {
        guard let r = m.result else { return m.running ? "…" : "–" }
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
                .animation(.snappy, value: value)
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

/// A number that rolls smoothly from one value to the next (SwiftUI interpolates `value`).
struct RollingNumber: View, Animatable {
    var value: Double
    var animatableData: Double { get { value } set { value = newValue } }
    var body: some View {
        Text(String(format: value >= 100 ? "%.0f" : "%.1f", max(value, 0))).monospacedDigit()
    }
}

private struct PulseDot: View {
    let color: Color
    @State private var on = false
    var body: some View {
        Circle().fill(color).frame(width: 8, height: 8)
            .background(Circle().fill(color.opacity(0.5)).scaleEffect(on ? 2.4 : 1).opacity(on ? 0 : 1))
            .onAppear { withAnimation(.easeOut(duration: 1).repeatForever(autoreverses: false)) { on = true } }
    }
}

/// Semicircle speed gauge (1–1000 Mbps on a log scale). Needle, arc and number follow the live reading.
private struct Gauge: View {
    let title: String
    let icon: String
    let value: Double
    let samples: [Double]
    let active: Bool
    let finished: Bool
    let tint: Color
    @State private var glow = false

    private func fraction(_ mbps: Double) -> Double { mbps <= 0 ? 0 : min(1, log10(max(mbps, 1)) / 3) }   // 1, 10, 100, 1000

    var body: some View {
        let f = fraction(value)
        VStack(spacing: 8) {
            ZStack {
                Circle().trim(from: 0, to: 0.5).stroke(Color.white.opacity(0.12), style: StrokeStyle(lineWidth: 16, lineCap: .round))
                    .rotationEffect(.degrees(180))
                // tick marks
                ForEach(0..<31, id: \.self) { i in
                    Capsule().fill(Color.white.opacity(i % 10 == 0 ? 0.55 : 0.18))
                        .frame(width: 2, height: i % 10 == 0 ? 10 : 5)
                        .offset(y: -100)
                        .rotationEffect(.degrees(-90 + Double(i) * 6))
                }
                Circle().trim(from: 0, to: 0.5 * f)
                    .stroke(AngularGradient(colors: [tint.opacity(0.5), tint, .white], center: .center, startAngle: .degrees(180), endAngle: .degrees(360)),
                            style: StrokeStyle(lineWidth: 16, lineCap: .round))
                    .rotationEffect(.degrees(180))
                    .shadow(color: tint.opacity(active ? 0.9 : 0.5), radius: active ? 14 : 8)
                ForEach(0..<4, id: \.self) { i in
                    let a = Double(i) / 3 * .pi
                    Text(["1", "10", "100", "1G"][i]).font(.system(size: 9, weight: .semibold)).foregroundStyle(.white.opacity(0.5))
                        .offset(x: -cos(a) * 128, y: -sin(a) * 128)
                }
                Capsule().fill(LinearGradient(colors: [.white, tint], startPoint: .top, endPoint: .bottom))
                    .frame(width: 4, height: 92).offset(y: -46)
                    .rotationEffect(.degrees(-90 + 180 * f))
                    .shadow(color: tint, radius: 6)
                Circle().fill(.white).frame(width: 14, height: 14)
                    .shadow(color: tint, radius: active ? 8 : 0)
                VStack(spacing: 0) {
                    RollingNumber(value: value)
                        .font(.system(size: 40, weight: .bold, design: .rounded))
                        .foregroundStyle(active ? tint : .white)
                        .opacity(value > 0 || active ? 1 : 0.35)
                    Text("Mbps").font(.system(size: 12, weight: .semibold)).foregroundStyle(.white.opacity(0.6))
                }
                .offset(y: 50)
            }
            .frame(width: 240, height: 200)
            .animation(.easeOut(duration: 0.55), value: value)
            LiveLine(values: samples, tint: tint).frame(height: 30).padding(.horizontal, 10)
                .opacity(samples.isEmpty ? 0.25 : 1)
            HStack(spacing: 6) {
                Label(title, systemImage: icon)
                if finished && !active { Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.lime).transition(.scale.combined(with: .opacity)) }
            }
            .font(.system(size: 14, weight: .semibold)).foregroundStyle(active ? tint : .white)
        }
        .padding(18)
        .frame(maxWidth: .infinity)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
            .strokeBorder(active ? tint.opacity(glow ? 0.9 : 0.35) : Theme.stroke, lineWidth: active ? 1.5 : 1))
        .scaleEffect(active ? 1.02 : 1)
        .animation(.spring(response: 0.5, dampingFraction: 0.75), value: active)
        .animation(.spring, value: finished)
        .onChange(of: active) { pulse() }
        .onAppear { pulse() }
    }

    private func pulse() {
        glow = false
        guard active else { return }
        withAnimation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true)) { glow = true }
    }
}

/// Throughput samples drawn as a soft area line, scaled to its own peak.
private struct LiveLine: View {
    let values: [Double]
    let tint: Color
    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            let peak = max(values.max() ?? 1, 1)
            let pts = values.enumerated().map { i, v in
                CGPoint(x: w * CGFloat(i) / CGFloat(max(values.count - 1, 1)), y: h - h * CGFloat(v / peak))
            }
            ZStack {
                Capsule().fill(Color.white.opacity(0.08)).frame(height: 2).frame(maxHeight: .infinity, alignment: .bottom)
                if pts.count > 1 {
                    Path { p in
                        p.move(to: CGPoint(x: pts[0].x, y: h)); pts.forEach { p.addLine(to: $0) }
                        p.addLine(to: CGPoint(x: pts.last!.x, y: h)); p.closeSubpath()
                    }
                    .fill(LinearGradient(colors: [tint.opacity(0.45), tint.opacity(0)], startPoint: .top, endPoint: .bottom))
                    Path { p in p.move(to: pts[0]); pts.dropFirst().forEach { p.addLine(to: $0) } }
                        .stroke(tint, style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
                }
            }
        }
    }
}
