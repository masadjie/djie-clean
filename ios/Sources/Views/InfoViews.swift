import CoreImage.CIFilterBuiltins
import SwiftUI

/// Things iOS does not let any app clean, with the place where the user can do it.
struct GuidesView: View {
    private struct Guide: Identifiable { let icon, title, why: String; let steps: [String]; var id: String { title } }
    private var guides: [Guide] {
        [Guide(icon: "trash.fill", title: L("Kosongkan Baru Dihapus"), why: L("Foto yang dihapus masih memakai ruang selama 30 hari."),
               steps: [L("Buka app Foto → Koleksi"), L("Gulir ke Utilitas → Baru Dihapus, lalu buka kuncinya"), L("Ketuk Pilih → Hapus Semua")]),
         Guide(icon: "message.fill", title: L("Media & cache WhatsApp"), why: L("Isi WhatsApp hanya bisa dihapus dari WhatsApp."),
               steps: [L("WhatsApp → Pengaturan → Penyimpanan dan Data"), L("Buka Kelola Penyimpanan"), L("Pilih chat atau file besar, lalu hapus")]),
         Guide(icon: "safari.fill", title: L("Cache & riwayat Safari"), why: L("Kamu akan keluar dari sebagian situs web."),
               steps: [L("Pengaturan → Aplikasi → Safari"), L("Ketuk Hapus Riwayat dan Data Situs Web")]),
         Guide(icon: "square.stack.3d.down.right.fill", title: L("Cache app lain & app jarang dipakai"), why: L("Lepaskan App menghapus app tetapi menyimpan datanya."),
               steps: [L("Pengaturan → Umum → Penyimpanan iPhone"), L("Pilih app yang paling besar"), L("Ketuk Lepaskan App, atau Hapus App lalu pasang lagi untuk mengosongkan cache-nya")]),
         Guide(icon: "icloud.fill", title: L("Simpan foto asli di iCloud"), why: L("iPhone hanya menyimpan versi kecil. Butuh ruang iCloud yang cukup."),
               steps: [L("Pengaturan → namamu → iCloud → Foto"), L("Pilih Optimalkan Penyimpanan iPhone")]),
         Guide(icon: "arrow.down.app.fill", title: L("Perbarui aplikasi"), why: L("Djie Clean di iPhone tidak bisa memperbarui app lain."),
               steps: [L("Buka App Store → ketuk foto profilmu"), L("Gulir ke bawah, lalu ketuk Perbarui Semua")]),
         Guide(icon: "hand.raised.fill", title: L("Cek izin & keamanan"), why: L("iOS mengisolasi tiap app, jadi tidak ada pemindai malware seperti di Mac."),
               steps: [L("Pengaturan → Privasi & Keamanan → Pemeriksaan Keselamatan"), L("Tinjau app yang memakai lokasi, mikrofon, dan kamera"), L("Pengaturan → Umum → VPN & Manajemen Perangkat: hapus profil yang tidak kamu kenal")])]
    }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(L("Bagian ini dikunci iOS untuk semua app, termasuk Djie Clean. Begini cara melakukannya sendiri."))
                    .font(.subheadline).foregroundStyle(Theme.soft)
                ForEach(guides) { g in
                    VStack(alignment: .leading, spacing: 10) {
                        Label(g.title, systemImage: g.icon).font(.headline)
                        Text(g.why).font(.subheadline).foregroundStyle(Theme.soft)
                        ForEach(Array(g.steps.enumerated()), id: \.offset) { i, s in
                            HStack(alignment: .firstTextBaseline, spacing: 10) {
                                Text("\(i + 1)").font(.subheadline.weight(.bold)).foregroundStyle(Tool.guides.accent).frame(width: 14)
                                Text(s).font(.subheadline)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading).panel()
                }
            }
            .padding(20)
        }
        .toolScreen(.guides)
    }
}

struct AboutView: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject private var language = Language.shared
    @AppStorage("tab.about") private var stayHere = false

    private var version: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "–" }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                VStack(spacing: 8) {
                    Image("Logo").resizable().frame(width: 96, height: 96).clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous)).accessibilityHidden(true)
                    Text("Djie Clean").font(.system(.title, design: .rounded, weight: .bold))
                    Text("v\(version)").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.soft)
                    if model.removedTotal > 0 { Text(L("{} dihapus sejak dipasang", model.removedTotal.bytes)).font(.subheadline).foregroundStyle(Theme.lime) }
                }
                .frame(maxWidth: .infinity).padding(.vertical, 10)

                VStack(alignment: .leading, spacing: 10) {
                    Label(L("Bahasa"), systemImage: "globe").font(.headline)
                    Picker(L("Bahasa"), selection: Binding(get: { language.choice }, set: { stayHere = true; language.choice = $0 })) {
                        Text(L("Ikuti sistem")).tag("system"); Text("Indonesia").tag("id"); Text("English").tag("en")
                    }
                    .pickerStyle(.segmented)
                }
                .panel()
                VStack(alignment: .leading, spacing: 8) {
                    Label(L("Privasimu aman"), systemImage: "hand.raised.fill").font(.headline)
                    Text(L("Foto, kontak, dan file diperiksa di iPhone ini. Tidak ada akun dan tidak ada pelacakan. Koneksi keluar hanya untuk Speedtest dan IP publik, saat kamu memintanya."))
                        .font(.subheadline).foregroundStyle(Theme.soft)
                }
                .frame(maxWidth: .infinity, alignment: .leading).panel()
                VStack(spacing: 0) {
                    button(L("Izin aplikasi"), "lock.shield.fill") { openSettings() }
                    Divider().overlay(Theme.stroke)
                    link(L("Djie Clean untuk Mac"), "desktopcomputer", "https://masadjie.github.io/djie-clean/")
                    Divider().overlay(Theme.stroke)
                    NavigationLink { DonateView() } label: { rowLabel(L("Dukung lewat Saweria"), "heart.fill") }
                }
                .panel(6)
                Text("© 2026 Adjie Kurniawan").font(.footnote).foregroundStyle(Theme.soft)
            }
            .padding(20)
        }
        .toolScreen(.about)
    }
    private func rowLabel(_ t: String, _ icon: String) -> some View {
        HStack { Label(t, systemImage: icon).font(.body.weight(.semibold)); Spacer(); Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(Theme.soft) }
            .padding(.horizontal, 12).frame(minHeight: 50).contentShape(Rectangle())
    }
    private func button(_ t: String, _ icon: String, _ a: @escaping () -> Void) -> some View { Button(action: a) { rowLabel(t, icon) } }
    private func link(_ t: String, _ icon: String, _ u: String) -> some View { Link(destination: URL(string: u)!) { rowLabel(t, icon) } }
}

struct DonateView: View {
    @EnvironmentObject var model: AppModel
    private let url = URL(string: "https://saweria.co/adjiedotapk")!
    private let qr: UIImage? = {
        let f = CIFilter.qrCodeGenerator()
        f.message = Data("https://saweria.co/adjiedotapk".utf8)
        guard let o = f.outputImage?.transformed(by: .init(scaleX: 10, y: 10)), let c = CIContext().createCGImage(o, from: o.extent) else { return nil }
        return UIImage(cgImage: c)
    }()
    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                Text(L("Traktir kopi buat Djie Clean")).font(.system(.title2, design: .rounded, weight: .bold)).multilineTextAlignment(.center)
                Text(L("Djie Clean dibuat oleh Adjie Kurniawan dan dibagikan gratis. Donasi membantu fitur berikutnya lahir lebih cepat."))
                    .font(.subheadline).foregroundStyle(Theme.soft).multilineTextAlignment(.center)
                if let qr {
                    Image(uiImage: qr).interpolation(.none).resizable().frame(width: 210, height: 210).padding(16)
                        .background(.white, in: RoundedRectangle(cornerRadius: 22, style: .continuous)).accessibilityLabel(L("Kode QR Saweria"))
                }
                Text("saweria.co/adjiedotapk").font(.headline)
                Text("QRIS · GoPay · OVO · DANA · LinkAja").font(.footnote).foregroundStyle(Theme.soft)
                WideButton(title: L("Buka Saweria"), icon: "heart.fill", tint: Tool.donate.accent) { UIApplication.shared.open(url) }
                Button { UIPasteboard.general.url = url; model.say(L("Link Saweria disalin.")) } label: {
                    Label(L("Salin link"), systemImage: "link").font(.headline).frame(minHeight: 44)
                }
            }
            .padding(24)
        }
        .toolScreen(.donate)
    }
}
