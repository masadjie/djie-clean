import SwiftUI

enum Links {
    static let saweria = URL(string: "https://saweria.co/adjiedotapk")!
}

struct AboutView: View {
    @EnvironmentObject var state: AppState
    @State private var loginOn = LoginItem.enabled
    private var version: String {
        let v = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "–"
        let b = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? ""
        return "Versi \(v) (\(b))"
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 22) {
                VStack(spacing: 10) {
                    Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 128, height: 128)
                        .shadow(color: Module.about.accent.opacity(0.5), radius: 24)
                    Text("Djie Clean").font(.system(size: 32, weight: .bold, design: .rounded))
                    Text(version).font(.callout).foregroundStyle(.white.opacity(0.65))
                    Text("Perawatan Mac yang ringan, jujur, dan gratis. Semua yang dibersihkan masuk Trash dulu, dan tidak ada data yang dikirim ke mana pun.")
                        .multilineTextAlignment(.center).foregroundStyle(.white.opacity(0.8)).frame(maxWidth: 480)
                }
                .padding(.top, 10)
                .staggerIn(0)

                HStack(spacing: 12) {
                    aboutCard("Dibuat oleh", "Adjie Kurniawan", "person.crop.circle.fill")
                    aboutCard("Keluarga Djie", "Djie Shell · Djie Cast · Djie Clean", "square.grid.2x2.fill")
                    aboutCard("Untuk", "macOS 14 Sonoma ke atas", "laptopcomputer")
                }
                .staggerIn(1)

                VStack(spacing: 0) {
                    settingRow("Jalankan saat login", "Ikon Djie Clean di menu bar langsung siap setelah Mac menyala", "power") {
                        Toggle("", isOn: $loginOn).toggleStyle(.switch).labelsHidden()
                            .onChange(of: loginOn) { if let e = LoginItem.set(loginOn) { state.toast = e; loginOn = LoginItem.enabled } }
                    }
                    Divider().overlay(Color.white.opacity(0.08))
                    settingRow("Izin aplikasi", state.hasFullDiskAccess ? "Akses Disk Penuh aktif" : "Akses Disk Penuh belum aktif", "lock.shield") {
                        PillButton(title: "Atur") { state.showPermissions = true }
                    }
                    Divider().overlay(Color.white.opacity(0.08))
                    settingRow("Dukung pengembangan", "Traktir kopi lewat Saweria", "heart.fill") {
                        PillButton(title: "Donasi") { state.requestedModule = .donate }
                    }
                }
                .background(Theme.panel, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.stroke))
                .frame(maxWidth: 620)
                .staggerIn(2)

                Text("© 2026 Adjie Kurniawan · Dibuat di Indonesia 🇮🇩").font(.caption).foregroundStyle(.white.opacity(0.5))
            }
            .frame(maxWidth: .infinity)
            .padding(.bottom, 10)
        }
        .onAppear { loginOn = LoginItem.enabled }
    }

    private func aboutCard(_ title: String, _ value: String, _ icon: String) -> some View {
        VStack(spacing: 6) {
            Image(systemName: icon).font(.system(size: 20)).foregroundStyle(Module.about.accent)
            Text(title).font(.caption).foregroundStyle(.white.opacity(0.6))
            Text(value).font(.system(size: 13, weight: .semibold)).multilineTextAlignment(.center)
        }
        .padding(14).frame(maxWidth: .infinity, minHeight: 104)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.stroke))
    }

    private func settingRow<C: View>(_ title: String, _ sub: String, _ icon: String, @ViewBuilder control: () -> C) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon).frame(width: 30, height: 30).background(Color.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: 13, weight: .semibold))
                Text(sub).font(.caption).foregroundStyle(.white.opacity(0.6))
            }
            Spacer()
            control()
        }
        .padding(14)
    }
}

struct DonateView: View {
    var body: some View {
        ScrollView {
            VStack(spacing: 22) {
                VStack(spacing: 8) {
                    Text("DONASI").font(.system(size: 11, weight: .semibold, design: .monospaced)).tracking(2).foregroundStyle(.white.opacity(0.6))
                    Text("Traktir kopi buat Djie Clean ☕️").font(.system(size: 30, weight: .bold, design: .rounded))
                    Text("Djie Clean dibuat oleh Adjie Kurniawan dan dibagikan gratis. Donasi membantu fitur berikutnya lahir lebih cepat.")
                        .multilineTextAlignment(.center).foregroundStyle(.white.opacity(0.8)).frame(maxWidth: 480)
                }
                .padding(.top, 10)
                .staggerIn(0)

                HStack(alignment: .center, spacing: 28) {
                    VStack(spacing: 10) {
                        if let img = QR.image(Links.saweria.absoluteString, size: 240) {
                            Image(nsImage: img).interpolation(.none).resizable().frame(width: 190, height: 190)
                                .padding(14).background(.white, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                                .shadow(color: Module.donate.accent.opacity(0.5), radius: 24)
                        }
                        Text("Pindai dengan kamera HP").font(.caption).foregroundStyle(.white.opacity(0.65))
                    }
                    VStack(alignment: .leading, spacing: 14) {
                        step(1, "Buka halaman Saweria (klik tombol atau pindai QR)")
                        step(2, "Isi nominal & pesan, boleh anonim")
                        step(3, "Bayar lewat QRIS, GoPay, OVO, DANA atau LinkAja. Tidak perlu kirim bukti")
                        HStack(spacing: 10) {
                            Button { NSWorkspace.shared.open(Links.saweria) } label: {
                                Label("Buka Saweria", systemImage: "heart.fill")
                                    .font(.system(size: 14, weight: .semibold)).foregroundStyle(.white)
                                    .padding(.horizontal, 18).padding(.vertical, 10)
                                    .background(LinearGradient(colors: [Color(red: 0.95, green: 0.65, blue: 0.35), Color(red: 0.9, green: 0.4, blue: 0.45)],
                                                               startPoint: .leading, endPoint: .trailing), in: Capsule())
                                    .shadow(color: Theme.amber.opacity(0.5), radius: 12)
                            }
                            .buttonStyle(PressableStyle())
                            PillButton(title: "Salin link", icon: "link") {
                                NSPasteboard.general.clearContents(); NSPasteboard.general.setString(Links.saweria.absoluteString, forType: .string)
                            }
                        }
                        .padding(.top, 4)
                    }
                    .frame(maxWidth: 340)
                }
                .padding(24)
                .background(Theme.panel, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Theme.stroke))
                .staggerIn(1)

                Text("Tidak bisa donasi? Ceritakan Djie Clean ke teman, itu juga sangat membantu 💜")
                    .font(.callout).foregroundStyle(.white.opacity(0.7)).staggerIn(2)
            }
            .frame(maxWidth: .infinity)
        }
    }

    private func step(_ n: Int, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text("\(n)").font(.system(size: 12, weight: .bold)).frame(width: 24, height: 24).background(Color.white.opacity(0.18), in: Circle())
            Text(text).font(.callout).fixedSize(horizontal: false, vertical: true)
        }
    }
}
