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
    case dashboard, junk, deep, trash, large, uninstaller, startup

    var id: String { rawValue }
    var title: String {
        switch self {
        case .dashboard: "Pindai Cerdas"
        case .junk: "Sampah Sistem"
        case .deep: "Deep Clean"
        case .trash: "Tempat Sampah"
        case .large: "File Besar & Lama"
        case .uninstaller: "Uninstaller"
        case .startup: "Startup & Agen"
        }
    }
    var subtitle: String {
        switch self {
        case .dashboard: "Semua dalam sekali klik"
        case .junk: "Cache & log"
        case .deep: "Browser, backup, build lama"
        case .trash: "Kosongkan permanen"
        case .large: "Pemakan ruang terbesar"
        case .uninstaller: "Hapus app sampai bersih"
        case .startup: "Program latar belakang"
        }
    }
    var icon: String {
        switch self {
        case .dashboard: "wand.and.stars"
        case .junk: "bubbles.and.sparkles.fill"
        case .deep: "scope"
        case .trash: "trash.fill"
        case .large: "doc.text.magnifyingglass"
        case .uninstaller: "xmark.app.fill"
        case .startup: "power.circle.fill"
        }
    }
    var section: String {
        switch self {
        case .dashboard: ""
        case .junk, .deep, .trash: "Pembersihan"
        case .large: "File"
        case .uninstaller, .startup: "Aplikasi"
        }
    }
    var tint: Color { gradient[1] }
    /// Third colour used for drifting background light and glows.
    var accent: Color {
        switch self {
        case .dashboard: Color(red: 0.98, green: 0.40, blue: 0.86)
        case .junk: Color(red: 0.75, green: 1.0, blue: 0.45)
        case .deep: Color(red: 0.40, green: 1.0, blue: 0.85)
        case .trash: Color(red: 1.0, green: 0.62, blue: 0.35)
        case .large: Color(red: 0.35, green: 0.95, blue: 1.0)
        case .uninstaller: Color(red: 1.0, green: 0.50, blue: 0.85)
        case .startup: Color(red: 1.0, green: 0.90, blue: 0.35)
        }
    }
    var gradient: [Color] {
        switch self {
        case .dashboard: [Color(red: 0.24, green: 0.08, blue: 0.50), Color(red: 0.58, green: 0.16, blue: 0.70)]
        case .junk: [Color(red: 0.02, green: 0.30, blue: 0.32), Color(red: 0.10, green: 0.60, blue: 0.45)]
        case .deep: [Color(red: 0.02, green: 0.18, blue: 0.30), Color(red: 0.05, green: 0.50, blue: 0.58)]
        case .trash: [Color(red: 0.40, green: 0.06, blue: 0.16), Color(red: 0.86, green: 0.26, blue: 0.36)]
        case .large: [Color(red: 0.06, green: 0.16, blue: 0.45), Color(red: 0.16, green: 0.45, blue: 0.85)]
        case .uninstaller: [Color(red: 0.14, green: 0.12, blue: 0.48), Color(red: 0.42, green: 0.30, blue: 0.85)]
        case .startup: [Color(red: 0.42, green: 0.16, blue: 0.06), Color(red: 0.88, green: 0.50, blue: 0.14)]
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
struct Illustration: View {
    let module: Module
    var size: CGFloat = 180
    var working = false
    var done = false
    @State private var appeared = false

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 60)) { tl in
            let t = tl.date.timeIntervalSinceReferenceDate
            let spin = working ? 2.4 : 0.45
            ZStack {
                Circle().fill(module.accent.opacity(working ? 0.45 : 0.28))
                    .frame(width: size * 1.6, height: size * 1.6).blur(radius: 40)
                    .scaleEffect(1 + 0.06 * sin(t * (working ? 4 : 1.6)))
                Circle().fill(Color.white.opacity(0.07))
                    .frame(width: size * 1.4, height: size * 1.4)
                    .scaleEffect(1 + 0.035 * sin(t * 1.3 + 1))
                FloatingParticles(count: working ? 34 : 18, speed: working ? 2.2 : 1, color: .white)
                    .frame(width: size * 1.9, height: size * 1.9)
                    .mask(RadialGradient(colors: [.white, .clear], center: .center, startRadius: size * 0.4, endRadius: size * 0.95))
                // rotating light ring
                Circle()
                    .trim(from: 0, to: working ? 0.62 : 1)
                    .stroke(AngularGradient(colors: [.white.opacity(0), .white.opacity(0.95), module.accent, .white.opacity(0)], center: .center),
                            style: StrokeStyle(lineWidth: working ? 4 : 2.5, lineCap: .round))
                    .frame(width: size * 1.2, height: size * 1.2)
                    .rotationEffect(.radians(t * spin))
                if working {
                    ForEach(0..<3, id: \.self) { i in
                        Circle().fill(.white).frame(width: 9, height: 9)
                            .shadow(color: module.accent, radius: 6)
                            .offset(x: size * 0.6)
                            .rotationEffect(.radians(-t * 2.6 + Double(i) * 2.094))
                    }
                }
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
                    .scaleEffect(1 + (working ? 0.025 * sin(t * 6) : 0))
                Image(systemName: done ? "checkmark" : module.icon)
                    .font(.system(size: size * 0.42, weight: .semibold))
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.25), radius: 8, y: 4)
                    .offset(y: working ? 0 : 5 * sin(t * 1.4))
                    .rotationEffect(.degrees(working ? 7 * sin(t * 7) : 0))
                    .contentTransition(.symbolEffect(.replace))
                    .symbolEffect(.bounce, value: done)
            }
        }
        .frame(width: size * 1.9, height: size * 1.9)
        .scaleEffect(appeared ? 1 : 0.55)
        .opacity(appeared ? 1 : 0)
        .onAppear { withAnimation(.spring(response: 0.7, dampingFraction: 0.62)) { appeared = true } }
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
/// ripple halo while ready, spring press.
struct RoundActionButton: View {
    let title: String
    var busy = false
    var disabled = false
    var caption: String? = nil
    let action: () -> Void
    @State private var hover = false
    @Environment(\.currentModule) private var module

    var body: some View {
        VStack(spacing: 8) {
            Button(action: action) {
                TimelineView(.animation(minimumInterval: 1 / 60)) { tl in
                    let t = tl.date.timeIntervalSinceReferenceDate
                    let live = !disabled && !busy
                    ZStack {
                        ForEach(0..<2, id: \.self) { i in
                            let p = fract(t * 0.55 + Double(i) * 0.5)
                            Circle().stroke(Color.white.opacity(live ? 0.5 * (1 - p) : 0), lineWidth: 1.5)
                                .scaleEffect(1 + p * 0.45)
                        }
                        Circle().fill(module.accent.opacity(live ? 0.55 : 0.25)).blur(radius: 18)
                            .scaleEffect(1.15 + 0.06 * sin(t * 2.4))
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
                            .rotationEffect(.radians(t * (busy ? 5 : 1.1)))
                        if busy {
                            Image(systemName: "sparkles").font(.system(size: 24, weight: .semibold))
                                .symbolEffect(.pulse)
                        } else {
                            Text(title).font(.system(size: 15, weight: .semibold))
                        }
                    }
                    .foregroundStyle(.white)
                }
                .frame(width: 96, height: 96)
                .shadow(color: .black.opacity(0.3), radius: 16, y: 6)
                .scaleEffect(hover && !disabled && !busy ? 1.06 : 1)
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
