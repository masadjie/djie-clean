import SwiftUI

struct MonitorView: View {
    @StateObject private var m = DeviceMonitor()

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                HStack(spacing: 14) {
                    Image(systemName: "iphone.gen3").font(.system(size: 40, weight: .light))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(UIDevice.current.name).font(.system(.title3, design: .rounded, weight: .bold))
                        Text("\(DeviceMonitor.identifier) · iOS \(UIDevice.current.systemVersion)").font(.subheadline).foregroundStyle(Theme.soft)
                    }
                    Spacer()
                }
                .panel()
                bar(L("Penyimpanan"), "internaldrive.fill", m.disk.fraction, L("{} dari {}", m.disk.used.bytes, m.disk.total.bytes), Theme.amber)
                bar(L("Memori"), "memorychip.fill", Double(m.memUsed) / Double(max(m.memTotal, 1)), L("{} dari {}", mem(m.memUsed), mem(m.memTotal)), Tool.monitor.accent)
                bar(L("CPU"), "cpu.fill", m.cpu, L("{} inti", ProcessInfo.processInfo.processorCount), Theme.coral)
                if m.battery >= 0 {
                    bar(L("Baterai"), m.charging ? "battery.100percent.bolt" : "battery.75percent", Double(m.battery),
                        m.charging ? L("Mengisi daya") : m.lowPower ? L("Mode Daya Rendah aktif") : L("Memakai baterai"), Theme.lime)
                }
                HStack(spacing: 14) {
                    tile(L("Suhu"), thermal, "thermometer.medium")
                    tile(L("Nyala"), uptime, "clock.fill")
                }
                Text(L("iOS mengatur RAM sendiri. App \"pembersih RAM\" tidak membuat iPhone lebih cepat, jadi Djie Clean tidak punya tombol itu."))
                    .font(.footnote).foregroundStyle(Theme.soft).padding(.top, 4)
            }
            .padding(20)
        }
        .toolScreen(.monitor)
        .task { await m.run() }
    }

    private func mem(_ b: Int64) -> String { ByteCountFormatter.string(fromByteCount: b, countStyle: .memory) }

    private func bar(_ title: String, _ icon: String, _ f: Double, _ detail: String, _ tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(title, systemImage: icon).font(.headline)
                Spacer()
                Text("\(Int((f * 100).rounded()))%").font(.system(.title3, design: .rounded, weight: .bold)).monospacedDigit()
            }
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.14))
                    Capsule().fill(tint).frame(width: g.size.width * min(max(f, 0), 1)).animation(.easeOut(duration: 0.5), value: f)
                }
            }
            .frame(height: 8)
            Text(detail).font(.subheadline).foregroundStyle(Theme.soft).monospacedDigit()
        }
        .panel().accessibilityElement(children: .combine)
    }

    private func tile(_ title: String, _ value: String, _ icon: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(title, systemImage: icon).font(.subheadline).foregroundStyle(Theme.soft)
            Text(value).font(.system(.title3, design: .rounded, weight: .bold))
        }
        .frame(maxWidth: .infinity, alignment: .leading).panel().accessibilityElement(children: .combine)
    }

    private var thermal: String {
        switch m.thermal {
        case .nominal: L("Normal"); case .fair: L("Hangat"); case .serious: L("Panas"); case .critical: L("Terlalu panas")
        @unknown default: "–"
        }
    }
    private var uptime: String {
        let h = Int(m.uptime) / 3600
        return h >= 24 ? L("{} hari {} jam", h / 24, h % 24) : L("{} jam {} mnt", h, Int(m.uptime) / 60 % 60)
    }
}
