import SwiftUI

/// Visual language: every module has its own vivid full-window gradient, a large glowing
/// illustration in the centre and one big round action button at the bottom.
enum Theme {
    static let panel = Color.black.opacity(0.22)
    static let stroke = Color.white.opacity(0.12)
    static let teal = Color(red: 0.13, green: 0.82, blue: 0.72)
    static let lime = Color(red: 0.72, green: 0.95, blue: 0.40)
    static let amber = Color(red: 1.00, green: 0.78, blue: 0.35)
    static let coral = Color(red: 1.00, green: 0.48, blue: 0.48)
    static let accent = LinearGradient(colors: [teal, lime], startPoint: .topLeading, endPoint: .bottomTrailing)

    static func background(_ m: Module) -> some View { AnimatedBackground(module: m) }
}

enum Module: String, CaseIterable, Identifiable, Hashable {
    case dashboard, monitor
    case junk, deep, chatFiles, cloud, trash
    case spaceLens, large, duplicates, similarPhotos, shredder
    case malware, privacy
    case uninstaller, updater, startup
    case maintenance
    case network, speedtest, wifi
    case about, donate

    var id: String { rawValue }

    private var meta: (title: String, subtitle: String, icon: String, section: String) {
        switch self {
        case .dashboard: (L("Pindai Cerdas"), L("Semua dalam sekali klik"), "wand.and.stars", "")
        case .monitor: (L("Monitor"), L("Disk, RAM, CPU, jaringan"), "gauge.with.dots.needle.67percent", "")
        case .junk: (L("Sampah Sistem"), L("Cache & log"), "bubbles.and.sparkles.fill", L("Pembersihan"))
        case .deep: (L("Deep Clean"), L("Browser, backup, build lama"), "scope", L("Pembersihan"))
        case .chatFiles: (L("Lampiran Chat"), L("WhatsApp, Telegram, Pesan"), "message.fill", L("Pembersihan"))
        case .cloud: (L("Pembersihan Cloud"), L("iCloud, Google Drive, OneDrive"), "icloud.fill", L("Pembersihan"))
        case .trash: (L("Tempat Sampah"), L("Kosongkan permanen"), "trash.fill", L("Pembersihan"))
        case .spaceLens: (L("Peta Ruang"), L("Folder paling makan tempat"), "chart.pie.fill", L("File"))
        case .large: (L("File Besar & Lama"), L("Pemakan ruang terbesar"), "doc.text.magnifyingglass", L("File"))
        case .duplicates: (L("File Duplikat"), L("Salinan yang sama persis"), "doc.on.doc.fill", L("File"))
        case .malware: (L("Perlindungan Malware"), L("Adware, malware, app bajakan"), "shield.lefthalf.filled", L("Keamanan"))
        case .privacy: (L("Privasi"), L("Riwayat, cookie, jejak digital"), "hand.raised.fill", L("Keamanan"))
        case .similarPhotos: (L("Foto Mirip"), L("Jepretan beruntun & dobel"), "photo.on.rectangle.angled", L("File"))
        case .shredder: (L("Penghapus Permanen"), L("Hapus tanpa lewat Trash"), "flame.fill", L("File"))
        case .updater: (L("Pembaruan Aplikasi"), L("Versi baru dari semua app"), "arrow.down.app.fill", L("Aplikasi"))
        case .uninstaller: (L("Uninstaller"), L("Hapus app sampai bersih"), "xmark.app.fill", L("Aplikasi"))
        case .startup: (L("Startup & Agen"), L("Program latar belakang"), "power.circle.fill", L("Aplikasi"))
        case .maintenance: (L("Perawatan"), L("DNS, RAM, Spotlight, Homebrew"), "wrench.and.screwdriver.fill", L("Optimasi"))
        case .network: (L("Scan Jaringan"), L("Perangkat di Wi-Fi yang sama"), "network", L("Jaringan"))
        case .speedtest: (L("Speedtest"), L("Kecepatan unduh & unggah"), "speedometer", L("Jaringan"))
        case .wifi: (L("Password Wi-Fi"), L("Lihat password tersimpan"), "wifi", L("Jaringan"))
        case .about: (L("Tentang"), L("Versi & pengaturan"), "info.circle.fill", L("Lainnya"))
        case .donate: (L("Donasi"), L("Traktir kopi lewat Saweria"), "heart.fill", L("Lainnya"))
        }
    }
    var title: String { meta.title }
    var subtitle: String { meta.subtitle }
    var icon: String { meta.icon }
    var section: String { meta.section }

    var tint: Color { gradient[1] }
    /// Third colour used for drifting background light and glows.
    var accent: Color {
        switch self {
        case .dashboard: Color(red: 0.98, green: 0.40, blue: 0.86)
        case .monitor: Color(red: 0.45, green: 0.85, blue: 1.0)
        case .junk: Color(red: 0.75, green: 1.0, blue: 0.45)
        case .deep: Color(red: 0.40, green: 1.0, blue: 0.85)
        case .chatFiles: Color(red: 0.45, green: 1.0, blue: 0.55)
        case .cloud: Color(red: 0.55, green: 0.85, blue: 1.0)
        case .trash: Color(red: 1.0, green: 0.62, blue: 0.35)
        case .spaceLens: Color(red: 1.0, green: 0.55, blue: 0.95)
        case .large: Color(red: 0.35, green: 0.95, blue: 1.0)
        case .duplicates: Color(red: 0.75, green: 0.65, blue: 1.0)
        case .malware: Color(red: 1.0, green: 0.45, blue: 0.75)
        case .privacy: Color(red: 0.95, green: 0.55, blue: 1.0)
        case .similarPhotos: Color(red: 1.0, green: 0.75, blue: 0.45)
        case .shredder: Color(red: 1.0, green: 0.50, blue: 0.35)
        case .updater: Color(red: 0.45, green: 0.85, blue: 1.0)
        case .uninstaller: Color(red: 1.0, green: 0.50, blue: 0.85)
        case .startup: Color(red: 1.0, green: 0.90, blue: 0.35)
        case .maintenance: Color(red: 1.0, green: 0.75, blue: 0.35)
        case .network: Color(red: 0.35, green: 1.0, blue: 0.80)
        case .speedtest: Color(red: 0.40, green: 1.0, blue: 0.75)
        case .wifi: Color(red: 0.45, green: 0.75, blue: 1.0)
        case .about: Color(red: 0.55, green: 0.80, blue: 1.0)
        case .donate: Color(red: 1.0, green: 0.62, blue: 0.45)
        }
    }
    var gradient: [Color] {
        switch self {
        case .dashboard: [Color(red: 0.24, green: 0.08, blue: 0.50), Color(red: 0.58, green: 0.16, blue: 0.70)]
        case .monitor: [Color(red: 0.05, green: 0.12, blue: 0.32), Color(red: 0.12, green: 0.36, blue: 0.70)]
        case .junk: [Color(red: 0.02, green: 0.30, blue: 0.32), Color(red: 0.10, green: 0.60, blue: 0.45)]
        case .deep: [Color(red: 0.02, green: 0.18, blue: 0.30), Color(red: 0.05, green: 0.50, blue: 0.58)]
        case .chatFiles: [Color(red: 0.02, green: 0.25, blue: 0.20), Color(red: 0.07, green: 0.55, blue: 0.38)]
        case .cloud: [Color(red: 0.06, green: 0.20, blue: 0.45), Color(red: 0.20, green: 0.55, blue: 0.90)]
        case .trash: [Color(red: 0.40, green: 0.06, blue: 0.16), Color(red: 0.86, green: 0.26, blue: 0.36)]
        case .spaceLens: [Color(red: 0.28, green: 0.06, blue: 0.40), Color(red: 0.70, green: 0.20, blue: 0.70)]
        case .large: [Color(red: 0.06, green: 0.16, blue: 0.45), Color(red: 0.16, green: 0.45, blue: 0.85)]
        case .duplicates: [Color(red: 0.16, green: 0.10, blue: 0.42), Color(red: 0.40, green: 0.30, blue: 0.80)]
        case .malware: [Color(red: 0.36, green: 0.05, blue: 0.30), Color(red: 0.80, green: 0.18, blue: 0.55)]
        case .privacy: [Color(red: 0.26, green: 0.06, blue: 0.40), Color(red: 0.62, green: 0.22, blue: 0.80)]
        case .similarPhotos: [Color(red: 0.36, green: 0.16, blue: 0.08), Color(red: 0.85, green: 0.45, blue: 0.25)]
        case .shredder: [Color(red: 0.36, green: 0.06, blue: 0.06), Color(red: 0.80, green: 0.26, blue: 0.18)]
        case .updater: [Color(red: 0.04, green: 0.16, blue: 0.40), Color(red: 0.10, green: 0.48, blue: 0.85)]
        case .uninstaller: [Color(red: 0.14, green: 0.12, blue: 0.48), Color(red: 0.42, green: 0.30, blue: 0.85)]
        case .startup: [Color(red: 0.42, green: 0.16, blue: 0.06), Color(red: 0.88, green: 0.50, blue: 0.14)]
        case .maintenance: [Color(red: 0.40, green: 0.20, blue: 0.04), Color(red: 0.85, green: 0.55, blue: 0.12)]
        case .network: [Color(red: 0.02, green: 0.22, blue: 0.28), Color(red: 0.05, green: 0.55, blue: 0.55)]
        case .speedtest: [Color(red: 0.03, green: 0.18, blue: 0.30), Color(red: 0.06, green: 0.48, blue: 0.62)]
        case .wifi: [Color(red: 0.05, green: 0.14, blue: 0.40), Color(red: 0.15, green: 0.40, blue: 0.85)]
        case .about: [Color(red: 0.07, green: 0.09, blue: 0.16), Color(red: 0.16, green: 0.24, blue: 0.45)]
        case .donate: [Color(red: 0.40, green: 0.12, blue: 0.14), Color(red: 0.88, green: 0.42, blue: 0.32)]
        }
    }
}

// MARK: - Building blocks

struct Card<Content: View>: View {
    var padding: CGFloat = 16
    @ViewBuilder var content: Content
    var body: some View {
        content
            .padding(padding)
            .background(Theme.panel, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.stroke))
    }
}

/// Large animated illustration: breathing halo, rotating light ring, rising particles,
/// orbiting dots while working and a bounce when finished.
/// Every motion is a repeat-forever animation handled by the render server, so the view's body is not
/// re-evaluated per frame (that is what made the app feel heavy).
struct Illustration: View {
    let module: Module
    var size: CGFloat = 180
    var working = false
    var done = false
    @State private var appeared = false
    @State private var spin = false
    @State private var float = false
    @ObservedObject private var motion = Motion.shared

    var body: some View {
        ZStack {
            Circle().fill(module.accent.opacity(working ? 0.45 : 0.28))
                .frame(width: size * 1.6, height: size * 1.6).padding(80).blur(radius: 40).drawingGroup()
            Circle().fill(Color.white.opacity(0.07))
                .frame(width: size * 1.4, height: size * 1.4)
            if working {
                FloatingParticles(count: 24, speed: 2.2, color: .white)
                    .frame(width: size * 1.9, height: size * 1.9)
                    .mask(RadialGradient(colors: [.white, .clear], center: .center, startRadius: size * 0.4, endRadius: size * 0.95))
                    .transition(.opacity)
            }
            // rotating light ring (+ orbiting dots while working)
            ZStack {
                Circle()
                    .trim(from: 0, to: working ? 0.62 : 1)
                    .stroke(AngularGradient(colors: [.white.opacity(0), .white.opacity(0.95), module.accent, .white.opacity(0)], center: .center),
                            style: StrokeStyle(lineWidth: working ? 4 : 2.5, lineCap: .round))
                    .frame(width: size * 1.2, height: size * 1.2)
                if working {
                    ForEach(0..<3, id: \.self) { i in
                        Circle().fill(.white).frame(width: 9, height: 9)
                            .shadow(color: module.accent, radius: 6)
                            .offset(x: size * 0.6)
                            .rotationEffect(.degrees(Double(i) * 120 + 40))
                    }
                }
            }
            .rotationEffect(.degrees(spin ? 360 : 0))
            .id("\(working)\(motion.active)")   // restart with the new speed / pause in the background
            .onAppear { if motion.active { withAnimation(.linear(duration: working ? 2.6 : 14).repeatForever(autoreverses: false)) { spin = true } } }
            .onDisappear { spin = false }
            // glossy orb
            Circle()
                .fill(LinearGradient(colors: [Color.white.opacity(0.42), module.tint.opacity(0.7), module.gradient[0].opacity(0.8)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: size, height: size)
                .overlay(Circle().strokeBorder(Color.white.opacity(0.5), lineWidth: 1.5))
                .overlay(
                    Ellipse().fill(LinearGradient(colors: [.white.opacity(0.55), .white.opacity(0)], startPoint: .top, endPoint: .bottom))
                        .frame(width: size * 0.66, height: size * 0.34).offset(y: -size * 0.26)
                )
                .shadow(color: module.accent.opacity(0.7), radius: working ? 46 : 30)
            Image(systemName: done ? "checkmark" : module.icon)
                .font(.system(size: size * 0.42, weight: .semibold))
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.25), radius: 8, y: 4)
                .offset(y: float ? -5 : 5)
                .onChange(of: motion.active) { float = false; if motion.active { withAnimation(.easeInOut(duration: 2.6).repeatForever(autoreverses: true)) { float = true } } }
                .contentTransition(.symbolEffect(.replace))
                .symbolEffect(.bounce, value: done)
                .symbolEffect(.pulse, isActive: working)
        }
        .frame(width: size * 1.9, height: size * 1.9)
        .scaleEffect(appeared ? 1 : 0.55)
        .opacity(appeared ? 1 : 0)
        .onAppear {
            withAnimation(.spring(response: 0.7, dampingFraction: 0.62)) { appeared = true }
            if motion.active { withAnimation(.easeInOut(duration: 2.6).repeatForever(autoreverses: true)) { float = true } }
        }
    }
}

/// Intro block: illustration + title + description, centred.
struct Hero: View {
    let module: Module
    let title: String
    let subtitle: String
    var busy = false
    var done = false
    var body: some View {
        VStack(spacing: 4) {
            Illustration(module: module, working: busy, done: done)
            VStack(spacing: 8) {
                Text(title).font(.system(size: 30, weight: .bold, design: .rounded))
                    .contentTransition(.numericText())
                    .animation(.snappy, value: title)
                Text(subtitle).font(.system(size: 14)).foregroundStyle(.white.opacity(0.75))
                    .multilineTextAlignment(.center).frame(maxWidth: 460)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Compact title row used once results are on screen.
struct ModuleHeader<Trailing: View>: View {
    let module: Module
    let subtitle: String
    @ViewBuilder var trailing: Trailing
    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            Image(systemName: module.icon)
                .font(.system(size: 22, weight: .semibold))
                .frame(width: 46, height: 46)
                .background(Color.white.opacity(0.18), in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(module.title).font(.system(size: 22, weight: .bold, design: .rounded))
                Text(subtitle).font(.callout).foregroundStyle(.white.opacity(0.7))
            }
            Spacer()
            trailing
        }
    }
}

/// The big round button at the bottom centre of every module: spinning light ring,
/// ripple halo while ready, spring press. Animated without per-frame body updates.
struct RoundActionButton: View {
    let title: String
    var busy = false
    var disabled = false
    var caption: String? = nil
    let action: () -> Void
    @State private var hover = false
    @State private var ripple = false
    @State private var spin = false
    @ObservedObject private var motion = Motion.shared
    @Environment(\.currentModule) private var module

    var body: some View {
        let live = !disabled && !busy
        VStack(spacing: 8) {
            Button(action: action) {
                ZStack {
                    if live && motion.active {
                        ForEach(0..<2, id: \.self) { i in
                            Circle().stroke(Color.white.opacity(ripple ? 0 : 0.5), lineWidth: 1.5)
                                .scaleEffect(ripple ? 1.45 : 1)
                                .animation(.easeOut(duration: 1.8).repeatForever(autoreverses: false).delay(Double(i) * 0.9), value: ripple)
                        }
                        .onAppear { ripple = false; DispatchQueue.main.async { ripple = true } }
                        .onDisappear { ripple = false }
                    }
                    Circle().fill(LinearGradient(colors: [module.accent, module.tint, module.gradient[0]],
                                                 startPoint: .topLeading, endPoint: .bottomTrailing))
                    Circle().fill(RadialGradient(colors: [.white.opacity(hover && live ? 0.5 : 0.32), .clear],
                                                 center: UnitPoint(x: 0.35, y: 0.25), startRadius: 0, endRadius: 46))
                    Circle().strokeBorder(Color.white.opacity(0.18), lineWidth: 2)
                    Circle()
                        .trim(from: 0, to: busy ? 0.35 : 0.75)
                        .stroke(AngularGradient(colors: [.white.opacity(0), .white], center: .center),
                                style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                        .padding(1.25)
                        .rotationEffect(.degrees(spin ? 360 : 0))
                        .id("\(busy)\(motion.active)")
                        .onAppear { if motion.active || busy { withAnimation(.linear(duration: busy ? 0.9 : 5).repeatForever(autoreverses: false)) { spin = true } } }
                        .onDisappear { spin = false }
                    if busy {
                        Image(systemName: "sparkles").font(.system(size: 24, weight: .semibold)).symbolEffect(.pulse)
                    } else {
                        Text(title).font(.system(size: 15, weight: .semibold)).multilineTextAlignment(.center).padding(.horizontal, 6)
                    }
                }
                .foregroundStyle(.white)
                .frame(width: 96, height: 96)
                .background {
                    // soft glow, rendered once and kept out of the layout
                    Circle().fill(module.accent.opacity(live ? 0.55 : 0.25)).frame(width: 108, height: 108)
                        .padding(36).blur(radius: 18).drawingGroup().allowsHitTesting(false)
                }
                .shadow(color: .black.opacity(0.3), radius: 16, y: 6)
                .scaleEffect(hover && live ? 1.06 : 1)
                .opacity(disabled ? 0.45 : 1)
            }
            .buttonStyle(PressableStyle())
            .disabled(disabled || busy)
            .onHover { h in withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) { hover = h } }
            if let caption {
                Text(caption).font(.caption).foregroundStyle(.white.opacity(0.75))
                    .contentTransition(.numericText()).animation(.snappy, value: caption)
            }
        }
        .padding(.top, 8)
    }
}

/// Small pill button for secondary actions on the gradient background.
struct PillButton: View {
    let title: String
    var icon: String? = nil
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if let icon { Image(systemName: icon) }
                Text(title)
            }
            .font(.system(size: 12, weight: .semibold))
            .padding(.horizontal, 12).padding(.vertical, 6)
            .background(Color.white.opacity(0.16), in: Capsule())
            .overlay(Capsule().strokeBorder(Color.white.opacity(0.25)))
        }
        .buttonStyle(PressableStyle())
    }
}

struct SignBadge: View {
    let sign: SignStatus
    var body: some View {
        if sign.suspicious {
            Label(sign.label, systemImage: "exclamationmark.shield.fill")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 7).padding(.vertical, 3)
                .background(Theme.coral.opacity(0.85), in: Capsule())
        }
    }
}

struct EmptyState: View {
    let symbol: String
    let title: String
    let message: String
    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: symbol).font(.system(size: 42)).foregroundStyle(.white.opacity(0.7))
            Text(title).font(.title3.weight(.semibold))
            Text(message).font(.callout).foregroundStyle(.white.opacity(0.7)).multilineTextAlignment(.center).frame(maxWidth: 380)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Translucent list container that sits on the gradient.
extension View {
    func glassPanel() -> some View {
        self.scrollContentBackground(.hidden)
            .background(Theme.panel, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.stroke))
    }
}

private struct CurrentModuleKey: EnvironmentKey { static let defaultValue: Module = .dashboard }
extension EnvironmentValues {
    var currentModule: Module {
        get { self[CurrentModuleKey.self] }
        set { self[CurrentModuleKey.self] = newValue }
    }
}

// MARK: - Multi-select

/// One selection bar for every list that removes things: count + size, select all / none / invert,
/// plus optional quick picks ("older than a year", …). Shift-click ranges are handled by `RangeSelection`.
struct SelectionBar: View {
    let total: Int
    let selected: Int
    var size: String? = nil
    let all: () -> Void
    let none: () -> Void
    var invert: (() -> Void)? = nil
    var quick: [(title: String, action: () -> Void)] = []

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: selected == 0 ? "circle.dashed" : selected == total ? "checkmark.circle.fill" : "minus.circle.fill")
                .foregroundStyle(selected == 0 ? .white.opacity(0.5) : Theme.lime)
                .contentTransition(.symbolEffect(.replace))
            Text(L("{} dari {} dipilih", selected, total)).font(.system(size: 12, weight: .semibold))
                .contentTransition(.numericText())
            if let size, selected > 0 {
                Text("· \(size)").font(.system(size: 12)).foregroundStyle(.white.opacity(0.7)).contentTransition(.numericText())
            }
            Spacer(minLength: 8)
            ForEach(Array(quick.enumerated()), id: \.offset) { _, q in chip(q.title, q.action) }
            chip(L("Semua"), all)
            chip(L("Tidak ada"), none)
            if let invert { chip(L("Balik"), invert) }
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .background(Color.black.opacity(0.2), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.stroke))
        .animation(.snappy, value: selected)
    }

    private func chip(_ t: String, _ a: @escaping () -> Void) -> some View {
        Button(action: { withAnimation(.spring(response: 0.3)) { a() } }) {
            Text(t).font(.system(size: 11, weight: .semibold))
                .padding(.horizontal, 10).padding(.vertical, 5)
                .background(Color.white.opacity(0.12), in: Capsule())
        }
        .buttonStyle(PressableStyle())
    }
}

/// Click toggles one row; Shift-click selects everything between the last click and this one.
struct RangeSelection {
    var anchor: Int?
    mutating func click(_ index: Int, ids: [String], selection: inout Set<String>) {
        if NSEvent.modifierFlags.contains(.shift), let a = anchor, a < ids.count, index < ids.count {
            for i in min(a, index)...max(a, index) { selection.insert(ids[i]) }
        } else {
            let id = ids[index]
            if selection.contains(id) { selection.remove(id) } else { selection.insert(id) }
        }
        anchor = index
    }
}

/// Square checkbox used in all lists.
struct CheckBox: View {
    let on: Bool
    var body: some View {
        Image(systemName: on ? "checkmark.square.fill" : "square")
            .font(.system(size: 16, weight: .medium))
            .foregroundStyle(on ? Theme.lime : .white.opacity(0.5))
            .contentTransition(.symbolEffect(.replace))
    }
}
