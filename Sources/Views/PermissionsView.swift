import SwiftUI

/// Onboarding sheet listing every permission Djie Clean needs, with live status.
struct PermissionsSheet: View {
    @EnvironmentObject var state: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var grantedAtOpen = Permissions.hasFullDiskAccess()
    private let poll = Timer.publish(every: 1.5, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 12) {
                Image(systemName: state.hasFullDiskAccess ? "checkmark.shield.fill" : "lock.shield.fill")
                    .font(.system(size: 46, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 96, height: 96)
                    .background(LinearGradient(colors: Module.dashboard.gradient.reversed(), startPoint: .top, endPoint: .bottom), in: Circle())
                    .overlay(Circle().strokeBorder(.white.opacity(0.4), lineWidth: 1.5))
                    .shadow(color: Module.dashboard.tint.opacity(0.6), radius: 20)
                Text(state.hasFullDiskAccess ? L("Izin sudah lengkap") : L("Djie Clean butuh izin kamu"))
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                Text(L("macOS melindungi banyak folder. Beri izin di bawah supaya pembersihan bisa menyeluruh. Djie Clean tidak pernah mengirim data ke mana pun."))
                    .font(.callout).foregroundStyle(.white.opacity(0.75)).multilineTextAlignment(.center)
                    .frame(maxWidth: 440).fixedSize(horizontal: false, vertical: true)
            }
            .padding(.top, 30).padding(.bottom, 22)

            VStack(spacing: 10) {
                ForEach(PermissionKind.allCases) { kind in PermissionRow(kind: kind) }
            }
            .padding(.horizontal, 28)

            if !state.hasFullDiskAccess {
                HStack(alignment: .center, spacing: 14) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(L("Cara memberi izin")).font(.caption.weight(.semibold)).foregroundStyle(.white.opacity(0.85))
                        Text(LocalizedStringKey(L("1. Klik **Buka Pengaturan**.\n2. **Seret ikon di samping** ke daftar di Pengaturan (atau klik **+** lalu pilih Djie Clean di folder Applications).\n3. Nyalakan sakelarnya. Status di sini berubah sendiri. Kalau tidak, klik **Mulai ulang**.")))
                            .font(.caption).foregroundStyle(.white.opacity(0.7))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                    DraggableAppIcon()
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
                .background(Color.black.opacity(0.2), in: RoundedRectangle(cornerRadius: 12))
                .padding(.horizontal, 28).padding(.top, 14)
            }

            HStack {
                Button(L("Tampilkan Djie Clean di Finder")) { FS.reveal(Bundle.main.bundleURL) }
                    .buttonStyle(.link).foregroundStyle(.white.opacity(0.7))
                Spacer()
                if !state.hasFullDiskAccess {
                    PillButton(title: L("Mulai ulang"), icon: "arrow.clockwise") { Permissions.relaunch() }
                    Button(L("Nanti saja")) { dismiss() }.keyboardShortcut(.cancelAction)
                } else {
                    Button(L("Selesai")) {
                        Task { await state.refreshStats() }
                        dismiss()
                    }
                    .keyboardShortcut(.defaultAction)
                }
            }
            .padding(.horizontal, 28).padding(.vertical, 20)
        }
        .frame(width: 580)
        .background(Theme.background(.dashboard))
        .foregroundStyle(.white)
        .preferredColorScheme(.dark)
        .onReceive(poll) { _ in
            state.checkPermissions()
            if state.hasFullDiskAccess && !grantedAtOpen {
                grantedAtOpen = true
                state.toast = L("Akses Disk Penuh aktif.")
                Task { await state.refreshStats() }
            }
        }
    }
}

private struct PermissionRow: View {
    @EnvironmentObject var state: AppState
    let kind: PermissionKind

    /// nil = macOS gives no way to check it in advance.
    private var granted: Bool? {
        switch kind {
        case .fullDisk: state.hasFullDiskAccess
        case .appManagement: nil
        }
    }

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: kind.icon)
                .font(.system(size: 18, weight: .semibold))
                .frame(width: 40, height: 40)
                .background(Color.white.opacity(0.15), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(kind.title).font(.headline)
                    Text(kind.required ? L("Wajib") : L("Disarankan"))
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background((kind.required ? Theme.coral : Color.white).opacity(0.22), in: Capsule())
                }
                Text(kind.why).font(.caption).foregroundStyle(.white.opacity(0.7)).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            status
        }
        .padding(14)
        .background(Color.black.opacity(0.22), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.stroke))
    }

    @ViewBuilder private var status: some View {
        if granted == true {
            Label(L("Diizinkan"), systemImage: "checkmark.circle.fill")
                .font(.callout.weight(.semibold)).foregroundStyle(Theme.lime)
        } else {
            VStack(alignment: .trailing, spacing: 4) {
                if granted == false {
                    Label(L("Belum"), systemImage: "xmark.circle.fill").font(.caption.weight(.semibold)).foregroundStyle(Theme.coral)
                } else {
                    Text(L("Cek manual")).font(.caption).foregroundStyle(.white.opacity(0.6))
                }
                PillButton(title: L("Buka Pengaturan")) { Permissions.open(kind) }
            }
        }
    }
}

/// The app's own icon, draggable straight into the System Settings privacy list.
private struct DraggableAppIcon: View {
    var body: some View {
        VStack(spacing: 4) {
            Image(nsImage: IconCache.icon(Bundle.main.bundlePath))
                .resizable().frame(width: 64, height: 64)
                .onDrag { NSItemProvider(contentsOf: Bundle.main.bundleURL) ?? NSItemProvider() }
                .help(L("Seret ke daftar Akses Disk Penuh di Pengaturan Sistem"))
            Text(L("Seret aku")).font(.caption2.weight(.semibold)).foregroundStyle(.white.opacity(0.8))
        }
        .padding(8)
        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [4])).foregroundStyle(.white.opacity(0.35)))
    }
}
