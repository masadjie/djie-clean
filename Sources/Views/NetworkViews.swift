import SwiftUI

@MainActor
final class NetworkModel: ObservableObject {
    static let shared = NetworkModel()
    @Published var info = NetInfo()
    @Published var devices: [NetDevice] = []
    @Published var scanning = false
    @Published var scanned = false
    @Published var publicIP: String?
    @Published var probing: Set<String> = []

    func loadInfo() async { info = await Task.detached { NetScanner.info() }.value }

    func scan() async {
        scanning = true
        await loadInfo()
        let i = info
        let r = await NetScanner.sweep(i)
        withAnimation(.spring) { devices = r; scanning = false; scanned = true }
    }

    func ports(_ d: NetDevice) async {
        probing.insert(d.ip)
        let p = await NetScanner.openPorts(d.ip)
        if let i = devices.firstIndex(of: d) { withAnimation { devices[i].ports = p } }
        probing.remove(d.ip)
    }
}

struct NetworkView: View {
    @ObservedObject var m = NetworkModel.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ModuleHeader(module: .network, subtitle: L("Siapa saja yang terhubung ke jaringanmu")) {
                if m.scanned { PillButton(title: L("Pindai ulang"), icon: "arrow.clockwise") { Task { await m.scan() } } }
            }
            HStack(spacing: 10) {
                infoTile(L("Wi-Fi"), m.info.ssid ?? "–", "wifi")
                infoTile(L("IP Mac ini"), m.info.ip ?? "–", "laptopcomputer")
                infoTile(L("Router"), m.info.gateway ?? "–", "wifi.router")
                Button { Task { m.publicIP = await NetScanner.publicIP() ?? "gagal" } } label: {
                    infoTile(L("IP publik"), m.publicIP ?? L("Klik untuk cek"), "globe")
                }.buttonStyle(PressableStyle())
            }
            if !m.scanned || m.scanning {
                Hero(module: .network, title: m.scanning ? L("Memindai jaringan…") : L("Scan Jaringan"),
                     subtitle: L("Temukan semua perangkat di jaringan yang sama: ponsel, laptop, TV, printer, CCTV, termasuk yang tidak kamu kenal."),
                     busy: m.scanning)
                HStack { Spacer(); RoundActionButton(title: L("Pindai"), busy: m.scanning) { Task { await m.scan() } }; Spacer() }
            } else {
                Text(L("{} perangkat ditemukan · klik perangkat untuk cek port yang terbuka", m.devices.count))
                    .font(.caption).foregroundStyle(.white.opacity(0.7))
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(Array(m.devices.enumerated()), id: \.element.id) { i, d in device(d).staggerIn(min(i, 12)) }
                    }
                    .padding(.bottom, 4)
                }
            }
        }
        .task { await m.loadInfo() }
    }

    private func infoTile(_ title: String, _ value: String, _ icon: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon).font(.system(size: 15, weight: .semibold)).frame(width: 30, height: 30)
                .background(Color.white.opacity(0.14), in: Circle())
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.caption2).foregroundStyle(.white.opacity(0.6))
                Text(value).font(.system(size: 13, weight: .semibold)).lineLimit(1).textSelection(.enabled)
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        .frame(maxWidth: .infinity)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.stroke))
    }

    private func device(_ d: NetDevice) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                Image(systemName: d.kind.icon).font(.system(size: 18, weight: .semibold)).frame(width: 40, height: 40)
                    .background(LinearGradient(colors: [Module.network.accent, Module.network.tint], startPoint: .topLeading, endPoint: .bottomTrailing),
                                in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(d.name ?? d.kind.label).font(.system(size: 14, weight: .semibold)).lineLimit(1)
                        if d.isSelf || d.isGateway {
                            Text(d.kind.label).font(.system(size: 9, weight: .bold)).padding(.horizontal, 6).padding(.vertical, 2)
                                .background(Color.white.opacity(0.2), in: Capsule())
                        }
                    }
                    Text([d.ip, d.mac].compactMap { $0 }.joined(separator: " · ")).font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.6)).textSelection(.enabled)
                }
                Spacer()
                if m.probing.contains(d.ip) { ProgressView().controlSize(.small) }
                else if d.ports == nil {
                    PillButton(title: L("Cek port"), icon: "dot.radiowaves.left.and.right") { Task { await m.ports(d) } }
                }
            }
            if let ports = d.ports {
                HStack(spacing: 6) {
                    if ports.isEmpty { Text(L("Tidak ada port umum yang terbuka")).font(.caption).foregroundStyle(.white.opacity(0.6)) }
                    ForEach(ports, id: \.self) { p in
                        Text("\(p) \(NetScanner.portName(p))").font(.system(size: 10, weight: .semibold, design: .monospaced))
                            .padding(.horizontal, 7).padding(.vertical, 3)
                            .background((p == 23 || p == 21 ? Theme.coral : Theme.teal).opacity(0.3), in: Capsule())
                    }
                }
                .padding(.leading, 52)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding(12)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.stroke))
    }
}

// MARK: - Wi-Fi passwords

struct WiFiView: View {
    @State private var saved: [String] = []
    @State private var current: String?
    @State private var shown: [String: String] = [:]
    @State private var errors: [String: String] = [:]
    @State private var loading: String?
    @State private var qrFor: String?
    @State private var search = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ModuleHeader(module: .wifi, subtitle: L("Lihat password Wi-Fi yang pernah tersimpan di Mac ini")) {
                TextField(L("Cari jaringan"), text: $search).textFieldStyle(.roundedBorder).frame(width: 180)
            }
            Label(L("macOS akan meminta izin (password Mac / Touch ID) setiap kali password dibuka. Djie Clean tidak menyimpannya."),
                  systemImage: "lock.shield").font(.caption).foregroundStyle(.white.opacity(0.75))
            ScrollView {
                LazyVStack(spacing: 8) {
                    ForEach(Array(list.enumerated()), id: \.element) { i, ssid in row(ssid).staggerIn(min(i, 12)) }
                    if saved.isEmpty { ProgressView().padding(30) }
                }
                .padding(.bottom, 4)
            }
        }
        .task {
            let r = await Task.detached { (WiFi.savedNetworks(), WiFi.currentSSID()) }.value
            withAnimation { saved = r.0; current = r.1 }
        }
        .sheet(item: Binding(get: { qrFor.map { QRItem(ssid: $0) } }, set: { qrFor = $0?.ssid })) { item in
            VStack(spacing: 14) {
                Text(L("Pindai untuk terhubung ke {}", item.ssid)).font(.headline)
                if let pw = shown[item.ssid], let img = QR.image(QR.wifi(ssid: item.ssid, password: pw)) {
                    Image(nsImage: img).interpolation(.none).resizable().frame(width: 220, height: 220)
                        .padding(12).background(.white, in: RoundedRectangle(cornerRadius: 12))
                }
                Text(L("Arahkan kamera iPhone/Android ke kode ini.")).font(.caption).foregroundStyle(.secondary)
                Button(L("Tutup")) { qrFor = nil }.keyboardShortcut(.defaultAction)
            }
            .padding(26)
        }
    }

    private var list: [String] {
        let s = saved.filter { search.isEmpty || $0.localizedCaseInsensitiveContains(search) }
        guard let current, s.contains(current) else { return s }
        return [current] + s.filter { $0 != current }
    }

    private func row(_ ssid: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: ssid == current ? "wifi" : "wifi.square").font(.system(size: 16, weight: .semibold))
                .frame(width: 36, height: 36)
                .background(LinearGradient(colors: [Module.wifi.accent, Module.wifi.tint], startPoint: .topLeading, endPoint: .bottomTrailing),
                            in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(ssid).font(.system(size: 14, weight: .semibold)).lineLimit(1)
                    if ssid == current { Text(L("Terhubung")).font(.system(size: 9, weight: .bold)).padding(.horizontal, 6).padding(.vertical, 2).background(Theme.lime.opacity(0.35), in: Capsule()) }
                }
                if let pw = shown[ssid] {
                    Text(pw).font(.system(size: 13, design: .monospaced)).textSelection(.enabled).transition(.opacity)
                } else if let e = errors[ssid] {
                    Text(e).font(.caption).foregroundStyle(Theme.amber)
                } else {
                    Text("••••••••").font(.system(size: 13, design: .monospaced)).foregroundStyle(.white.opacity(0.5))
                }
            }
            Spacer()
            if loading == ssid { ProgressView().controlSize(.small) }
            else if let pw = shown[ssid] {
                PillButton(title: L("Salin"), icon: "doc.on.doc") {
                    NSPasteboard.general.clearContents(); NSPasteboard.general.setString(pw, forType: .string)
                }
                PillButton(title: L("QR"), icon: "qrcode") { qrFor = ssid }
                PillButton(title: L("Sembunyikan"), icon: "eye.slash") { withAnimation { shown[ssid] = nil } }
            } else {
                PillButton(title: L("Lihat password"), icon: "eye") {
                    loading = ssid
                    Task {
                        let r = await Task.detached { WiFi.password(for: ssid) }.value
                        withAnimation {
                            if let p = r.password { shown[ssid] = p; errors[ssid] = nil } else { errors[ssid] = r.error }
                            loading = nil
                        }
                    }
                }
            }
        }
        .padding(12)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(ssid == current ? Theme.lime.opacity(0.5) : Theme.stroke))
    }
}

private struct QRItem: Identifiable { let ssid: String; var id: String { ssid } }
