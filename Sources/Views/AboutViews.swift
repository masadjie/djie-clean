import SwiftUI

enum Links {
    static let saweria = URL(string: "https://saweria.co/adjiedotapk")!
}

// MARK: - About

struct AboutView: View {
    @EnvironmentObject var state: AppState
    @State private var loginOn = LoginItem.enabled
    @State private var alertsOn = HealthAlerts.shared.enabled

    private var version: String {
        let v = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "–"
        let b = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? ""
        return "v\(v) (\(b))"
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                banner.staggerIn(0)
                HStack(alignment: .top, spacing: 18) {
                    settings.staggerIn(1)
                    family.staggerIn(2)
                }
                privacyNote.staggerIn(3)
            }
            .padding(.bottom, 10)
        }
        .onAppear { loginOn = LoginItem.enabled; alertsOn = HealthAlerts.shared.enabled }
    }

    private var banner: some View {
        HStack(spacing: 26) {
            ZStack {
                Circle().fill(Module.about.accent.opacity(0.35)).frame(width: 170, height: 170).blur(radius: 30)
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 136, height: 136)
                    .shadow(color: .black.opacity(0.4), radius: 18, y: 10)
            }
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    Text("Djie Clean").font(.system(size: 38, weight: .heavy, design: .rounded))
                    Text(version).font(.system(size: 12, weight: .semibold, design: .monospaced))
                        .padding(.horizontal, 9).padding(.vertical, 4)
                        .background(Color.white.opacity(0.16), in: Capsule())
                }
                Text(L("Perawatan Mac yang ringan, jujur, dan gratis. Semua yang dibersihkan masuk Trash dulu, dan tidak ada data yang dikirim ke mana pun."))
                    .font(.system(size: 14)).foregroundStyle(.white.opacity(0.8)).fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 10) {
                    stat(AppState.totalFreed.bytes, L("dilegakan sejak dipasang"), "leaf.fill", Theme.lime)
                    stat("\(Module.allCases.count - 2)", L("alat perawatan"), "square.grid.2x2.fill", Module.about.accent)
                    stat(L("Gratis"), L("dibuat oleh Adjie Kurniawan"), "heart.fill", Theme.coral)
                }
                .padding(.top, 4)
                HStack(spacing: 10) {
                    Button { state.requestedModule = .donate } label: {
                        Label(L("Dukung lewat Saweria"), systemImage: "heart.fill")
                            .font(.system(size: 13, weight: .semibold))
                            .padding(.horizontal, 16).padding(.vertical, 9)
                            .background(LinearGradient(colors: [Color(red: 0.98, green: 0.62, blue: 0.35), Color(red: 0.92, green: 0.36, blue: 0.48)],
                                                       startPoint: .leading, endPoint: .trailing), in: Capsule())
                            .shadow(color: Theme.coral.opacity(0.5), radius: 10)
                    }
                    .buttonStyle(PressableStyle())
                    PillButton(title: L("Izin aplikasi"), icon: "lock.shield") { state.showPermissions = true }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(26)
        .background {
            ZStack {
                LinearGradient(colors: [Module.about.accent.opacity(0.30), Color.white.opacity(0.05)], startPoint: .topLeading, endPoint: .bottomTrailing)
                RadialGradient(colors: [Color.white.opacity(0.12), .clear], center: .topTrailing, startRadius: 0, endRadius: 420)
            }
            .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        }
        .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(Color.white.opacity(0.16)))
    }

    private func stat(_ value: String, _ caption: String, _ icon: String, _ tint: Color) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon).font(.system(size: 14, weight: .semibold)).foregroundStyle(tint)
                .frame(width: 32, height: 32).background(tint.opacity(0.18), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            VStack(alignment: .leading, spacing: 0) {
                Text(value).font(.system(size: 15, weight: .bold, design: .rounded)).lineLimit(1)
                Text(caption).font(.system(size: 10)).foregroundStyle(.white.opacity(0.6)).lineLimit(1)
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .background(Color.black.opacity(0.2), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var settings: some View {
        VStack(alignment: .leading, spacing: 0) {
            sectionTitle(L("Pengaturan"), "gearshape.fill")
            settingRow(L("Jalankan saat login"), L("Ikon Djie Clean di menu bar langsung siap setelah Mac menyala"), "power", Theme.lime) {
                Toggle("", isOn: $loginOn).toggleStyle(.switch).labelsHidden()
                    .onChange(of: loginOn) { if let e = LoginItem.set(loginOn) { state.toast = e; loginOn = LoginItem.enabled } }
            }
            divider
            settingRow(L("Peringatan kesehatan Mac"), L("Notifikasi saat disk hampir penuh, CPU/memori tinggi, atau baterai lemah"), "bell.badge.fill", Theme.amber) {
                Toggle("", isOn: $alertsOn).toggleStyle(.switch).labelsHidden()
                    .onChange(of: alertsOn) { HealthAlerts.shared.enabled = alertsOn; if alertsOn { SystemMonitor.shared.startBackground() } }
            }
            divider
            settingRow(L("Bahasa"), L("Bahasa Indonesia atau English"), "globe", Module.about.accent) { LanguagePicker() }
            divider
            settingRow(L("Izin aplikasi"), state.hasFullDiskAccess ? L("Akses Disk Penuh aktif") : L("Akses Disk Penuh belum aktif"),
                       "lock.shield.fill", state.hasFullDiskAccess ? Theme.lime : Theme.coral) {
                PillButton(title: L("Atur")) { state.showPermissions = true }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Theme.stroke))
    }

    private var family: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle(L("Keluarga Djie"), "square.grid.2x2.fill")
            familyRow("Djie Shell", L("Klien SSH, SFTP & terminal untuk semua servermu"), "/Applications/Djie Shell.app")
            familyRow("Djie Cast", L("Cerminkan & kendalikan layar HP dari Mac"), "/Applications/Djie Cast.app")
            familyRow("Djie Clean", L("Perawatan, pembersihan & keamanan Mac"), Bundle.main.bundlePath, current: true)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Theme.stroke))
    }

    private func familyRow(_ name: String, _ detail: String, _ path: String, current: Bool = false) -> some View {
        let installed = FS.exists(URL(fileURLWithPath: path))
        return HStack(spacing: 12) {
            if installed { Image(nsImage: IconCache.icon(path)).resizable().frame(width: 44, height: 44) }
            else { Image(systemName: "app.dashed").font(.system(size: 30)).frame(width: 44, height: 44).foregroundStyle(.white.opacity(0.5)) }
            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(.system(size: 14, weight: .semibold))
                Text(detail).font(.system(size: 11)).foregroundStyle(.white.opacity(0.6)).lineLimit(2)
            }
            Spacer()
            if current {
                Text(L("Kamu di sini")).font(.system(size: 10, weight: .bold)).padding(.horizontal, 8).padding(.vertical, 4)
                    .background(Theme.lime.opacity(0.25), in: Capsule())
            } else if installed {
                PillButton(title: L("Buka")) { NSWorkspace.shared.open(URL(fileURLWithPath: path)) }
            } else {
                Text(L("Belum terpasang")).font(.system(size: 10)).foregroundStyle(.white.opacity(0.5))
            }
        }
        .padding(10)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var privacyNote: some View {
        HStack(spacing: 12) {
            Image(systemName: "hand.raised.fill").font(.system(size: 18)).foregroundStyle(Theme.lime)
            VStack(alignment: .leading, spacing: 2) {
                Text(L("Privasimu aman")).font(.system(size: 13, weight: .semibold))
                Text(L("Semua pemindaian berjalan di Mac ini. Tidak ada akun, tidak ada pelacakan. Koneksi keluar hanya untuk cek pembaruan aplikasi, Speedtest & IP publik, dan hanya saat kamu memintanya."))
                    .font(.system(size: 11)).foregroundStyle(.white.opacity(0.65)).fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            Text("© 2026 Adjie Kurniawan · 🇮🇩").font(.system(size: 11)).foregroundStyle(.white.opacity(0.5))
        }
        .padding(16)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Theme.stroke))
    }

    private func sectionTitle(_ t: String, _ icon: String) -> some View {
        Label(t, systemImage: icon).font(.system(size: 13, weight: .bold)).foregroundStyle(.white.opacity(0.85)).padding(.bottom, 8)
    }

    private var divider: some View { Divider().overlay(Color.white.opacity(0.08)) }

    private func settingRow<C: View>(_ title: String, _ sub: String, _ icon: String, _ tint: Color, @ViewBuilder control: () -> C) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon).font(.system(size: 13, weight: .semibold)).foregroundStyle(tint)
                .frame(width: 32, height: 32).background(tint.opacity(0.18), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: 13, weight: .semibold))
                Text(sub).font(.system(size: 11)).foregroundStyle(.white.opacity(0.6)).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            control()
        }
        .padding(.vertical, 10)
    }
}

// MARK: - Donate

struct DonateView: View {
    @EnvironmentObject var state: AppState

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                hero.staggerIn(0)
                HStack(alignment: .top, spacing: 18) {
                    qrCard.staggerIn(1)
                    howTo.staggerIn(2)
                }
                otherWays.staggerIn(3)
            }
            .padding(.bottom, 10)
        }
    }

    private var hero: some View {
        HStack(spacing: 24) {
            Illustration(module: .donate, size: 110)
                .frame(width: 180, height: 180)
            VStack(alignment: .leading, spacing: 10) {
                Text(L("DONASI")).font(.system(size: 11, weight: .bold, design: .monospaced)).tracking(3).foregroundStyle(.white.opacity(0.6))
                Text(L("Traktir kopi buat Djie Clean ☕️")).font(.system(size: 32, weight: .heavy, design: .rounded))
                Text(L("Djie Clean dibuat oleh Adjie Kurniawan dan dibagikan gratis. Donasi membantu fitur berikutnya lahir lebih cepat."))
                    .font(.system(size: 14)).foregroundStyle(.white.opacity(0.8)).fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 10) {
                    Button { NSWorkspace.shared.open(Links.saweria) } label: {
                        Label(L("Buka Saweria"), systemImage: "heart.fill")
                            .font(.system(size: 14, weight: .semibold)).foregroundStyle(.white)
                            .padding(.horizontal, 20).padding(.vertical, 11)
                            .background(LinearGradient(colors: [Color(red: 0.98, green: 0.65, blue: 0.35), Color(red: 0.92, green: 0.36, blue: 0.48)],
                                                       startPoint: .leading, endPoint: .trailing), in: Capsule())
                            .shadow(color: Theme.amber.opacity(0.55), radius: 14)
                    }
                    .buttonStyle(PressableStyle())
                    PillButton(title: L("Salin link"), icon: "link") {
                        NSPasteboard.general.clearContents(); NSPasteboard.general.setString(Links.saweria.absoluteString, forType: .string)
                        state.toast = L("Link Saweria disalin.")
                    }
                }
                .padding(.top, 4)
            }
            Spacer(minLength: 0)
        }
        .padding(24)
        .background(LinearGradient(colors: [Module.donate.accent.opacity(0.28), Color.white.opacity(0.05)], startPoint: .topLeading, endPoint: .bottomTrailing),
                    in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(Color.white.opacity(0.16)))
    }

    private var qrCard: some View {
        VStack(spacing: 12) {
            if let img = QR.image(Links.saweria.absoluteString, size: 260) {
                Image(nsImage: img).interpolation(.none).resizable().frame(width: 200, height: 200)
                    .padding(16).background(.white, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .shadow(color: Module.donate.accent.opacity(0.5), radius: 26)
            }
            Text("saweria.co/adjiedotapk").font(.system(size: 13, weight: .semibold, design: .monospaced))
            Text(L("Pindai dengan kamera HP")).font(.system(size: 11)).foregroundStyle(.white.opacity(0.6))
            HStack(spacing: 6) {
                ForEach(["QRIS", "GoPay", "OVO", "DANA", "LinkAja"], id: \.self) { m in
                    Text(m).font(.system(size: 10, weight: .bold))
                        .padding(.horizontal, 8).padding(.vertical, 4)
                        .background(Color.white.opacity(0.14), in: Capsule())
                }
            }
        }
        .padding(20)
        .frame(width: 300)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Theme.stroke))
    }

    private var howTo: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label(L("Cara donasi"), systemImage: "list.number").font(.system(size: 14, weight: .bold))
            step(1, "qrcode.viewfinder", L("Buka halaman Saweria"), L("Klik tombol Buka Saweria atau pindai kode QR dengan kamera HP."))
            step(2, "pencil.and.list.clipboard", L("Isi nominal & pesan"), L("Berapa pun sangat berarti. Boleh anonim."))
            step(3, "checkmark.seal.fill", L("Bayar & selesai"), L("Lewat QRIS, GoPay, OVO, DANA atau LinkAja. Tidak perlu kirim bukti transfer."))
            Spacer(minLength: 0)
        }
        .padding(20)
        .frame(maxWidth: .infinity, minHeight: 330, alignment: .topLeading)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Theme.stroke))
    }

    private func step(_ n: Int, _ icon: String, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            ZStack {
                Circle().fill(LinearGradient(colors: [Module.donate.accent, Module.donate.tint], startPoint: .topLeading, endPoint: .bottomTrailing))
                Text("\(n)").font(.system(size: 15, weight: .heavy, design: .rounded))
            }
            .frame(width: 36, height: 36)
            .shadow(color: Module.donate.accent.opacity(0.5), radius: 8)
            VStack(alignment: .leading, spacing: 3) {
                Label(title, systemImage: icon).font(.system(size: 13, weight: .semibold))
                Text(detail).font(.system(size: 12)).foregroundStyle(.white.opacity(0.7)).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var otherWays: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(L("Cara lain mendukung"), systemImage: "sparkles").font(.system(size: 14, weight: .bold))
            HStack(spacing: 12) {
                way("square.and.arrow.up.fill", L("Ceritakan ke teman"), L("Salin ajakan singkat untuk dibagikan")) {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(L("Coba Djie Clean, app gratis untuk membersihkan & merawat Mac. Dukung pembuatnya di {}", Links.saweria.absoluteString), forType: .string)
                    state.toast = L("Ajakan disalin, tinggal tempel.")
                }
                way("terminal.fill", L("Coba Djie Shell"), L("Klien SSH & terminal dari pembuat yang sama")) {
                    let p = "/Applications/Djie Shell.app"
                    if FS.exists(URL(fileURLWithPath: p)) { NSWorkspace.shared.open(URL(fileURLWithPath: p)) } else { state.toast = L("Djie Shell belum terpasang di Mac ini.") }
                }
                way("star.fill", L("Pakai terus"), L("Djie Clean makin bagus berkat yang memakainya")) { state.requestedModule = .dashboard }
            }
        }
        .padding(18)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Theme.stroke))
    }

    private func way(_ icon: String, _ title: String, _ detail: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon).font(.system(size: 16, weight: .semibold))
                    .frame(width: 38, height: 38)
                    .background(Color.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.system(size: 13, weight: .semibold))
                    Text(detail).font(.system(size: 11)).foregroundStyle(.white.opacity(0.6)).lineLimit(2)
                }
                Spacer(minLength: 0)
            }
            .padding(12)
            .frame(maxWidth: .infinity)
            .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(PressableStyle())
    }
}
