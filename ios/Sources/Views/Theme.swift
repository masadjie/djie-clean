import SwiftUI

/// Colours follow the Mac app: every tool has its own gradient and glow.
enum Tool: String, CaseIterable, Identifiable, Hashable {
    case scan, duplicates, similar, screenshots, videos, whatsapp, chat, contacts
    case files, fileDuplicates, spaceMap
    case monitor, network, speedtest
    case guides, about, donate
    var id: String { rawValue }

    var title: String {
        switch self {
        case .scan: L("Pindai Cerdas")
        case .duplicates: L("Foto Kembar")
        case .similar: L("Foto Mirip")
        case .screenshots: L("Screenshot")
        case .videos: L("Video Besar")
        case .whatsapp: L("Pembersih WhatsApp")
        case .chat: L("Media Chat Lain")
        case .contacts: L("Kontak Ganda")
        case .files: L("File Besar")
        case .fileDuplicates: L("File Duplikat")
        case .spaceMap: L("Peta Ruang")
        case .monitor: L("Monitor")
        case .network: L("Jaringan")
        case .speedtest: L("Speedtest")
        case .guides: L("Panduan iPhone")
        case .about: L("Tentang")
        case .donate: L("Dukung")
        }
    }
    var subtitle: String {
        switch self {
        case .scan: L("Semua dalam sekali ketuk")
        case .duplicates: L("Salinan yang persis sama")
        case .similar: L("Jepretan beruntun & berulang")
        case .screenshots: L("Tangkapan layar lama")
        case .videos: L("Video di atas {}", PhotoScanner.largeVideo.bytes)
        case .whatsapp: L("Foto, video & penyimpanan WA")
        case .chat: L("Telegram, LINE, Instagram")
        case .contacts: L("Gabungkan nomor yang sama")
        case .files: L("Dari folder pilihanmu")
        case .fileDuplicates: L("Isi file persis sama")
        case .spaceMap: L("Folder paling boros")
        case .monitor: L("Penyimpanan, RAM, CPU, baterai")
        case .network: L("IP & perangkat di Wi-Fi")
        case .speedtest: L("Kecepatan internet")
        case .guides: L("Cache app, Safari, WhatsApp")
        case .about: L("Versi, bahasa, privasi")
        case .donate: L("Traktir kopi pembuatnya")
        }
    }
    var icon: String {
        switch self {
        case .scan: "wand.and.stars"
        case .duplicates: "square.on.square.fill"
        case .similar: "photo.stack.fill"
        case .screenshots: "iphone.gen3"
        case .videos: "video.fill"
        case .whatsapp: "phone.bubble.fill"
        case .chat: "message.fill"
        case .contacts: "person.2.fill"
        case .files: "doc.text.magnifyingglass"
        case .fileDuplicates: "doc.on.doc.fill"
        case .spaceMap: "chart.pie.fill"
        case .monitor: "gauge.with.dots.needle.67percent"
        case .network: "network"
        case .speedtest: "speedometer"
        case .guides: "book.fill"
        case .about: "info.circle.fill"
        case .donate: "heart.fill"
        }
    }
    private static func c(_ r: Double, _ g: Double, _ b: Double) -> Color { Color(red: r, green: g, blue: b) }
    var gradient: [Color] {
        let c = Self.c
        return switch self {
        case .scan: [c(0.24, 0.08, 0.50), c(0.58, 0.16, 0.70)]
        case .duplicates, .fileDuplicates: [c(0.16, 0.10, 0.42), c(0.40, 0.30, 0.80)]
        case .similar: [c(0.36, 0.16, 0.08), c(0.85, 0.45, 0.25)]
        case .screenshots: [c(0.02, 0.18, 0.30), c(0.05, 0.50, 0.58)]
        case .videos: [c(0.40, 0.06, 0.16), c(0.86, 0.26, 0.36)]
        case .whatsapp: [c(0.02, 0.25, 0.20), c(0.07, 0.55, 0.38)]
        case .chat: [c(0.03, 0.16, 0.36), c(0.10, 0.42, 0.72)]
        case .contacts: [c(0.36, 0.05, 0.30), c(0.80, 0.18, 0.55)]
        case .files: [c(0.06, 0.16, 0.45), c(0.16, 0.45, 0.85)]
        case .spaceMap: [c(0.28, 0.06, 0.40), c(0.70, 0.20, 0.70)]
        case .monitor: [c(0.05, 0.12, 0.32), c(0.12, 0.36, 0.70)]
        case .network: [c(0.02, 0.22, 0.28), c(0.05, 0.55, 0.55)]
        case .speedtest: [c(0.03, 0.18, 0.30), c(0.06, 0.48, 0.62)]
        case .guides: [c(0.40, 0.20, 0.04), c(0.85, 0.55, 0.12)]
        case .about: [c(0.07, 0.09, 0.16), c(0.16, 0.24, 0.45)]
        case .donate: [c(0.40, 0.12, 0.14), c(0.88, 0.42, 0.32)]
        }
    }
    var accent: Color {
        let c = Self.c
        return switch self {
        case .scan: c(0.98, 0.40, 0.86)
        case .duplicates, .fileDuplicates: c(0.75, 0.65, 1.0)
        case .similar: c(1.0, 0.75, 0.45)
        case .screenshots: c(0.40, 1.0, 0.85)
        case .videos: c(1.0, 0.62, 0.35)
        case .whatsapp: c(0.45, 1.0, 0.55)
        case .chat: c(0.45, 0.80, 1.0)
        case .contacts: c(1.0, 0.45, 0.75)
        case .files: c(0.35, 0.95, 1.0)
        case .spaceMap: c(1.0, 0.55, 0.95)
        case .monitor: c(0.45, 0.85, 1.0)
        case .network: c(0.35, 1.0, 0.80)
        case .speedtest: c(0.40, 1.0, 0.75)
        case .guides: c(1.0, 0.75, 0.35)
        case .about: c(0.55, 0.80, 1.0)
        case .donate: c(1.0, 0.62, 0.45)
        }
    }
}

enum Theme {
    static let panel = Color.black.opacity(0.24)
    static let stroke = Color.white.opacity(0.12)
    static let soft = Color.white.opacity(0.72)
    static let lime = Color(red: 0.72, green: 0.95, blue: 0.40)
    static let amber = Color(red: 1.00, green: 0.78, blue: 0.35)
    static let coral = Color(red: 1.00, green: 0.48, blue: 0.48)
}

struct ToolBackground: View {
    let tool: Tool
    var body: some View {
        ZStack {
            LinearGradient(colors: [tool.gradient[1], tool.gradient[0]], startPoint: .topTrailing, endPoint: .bottomLeading)
            RadialGradient(colors: [tool.accent.opacity(0.28), .clear], center: UnitPoint(x: 0.75, y: 0.08), startRadius: 0, endRadius: 380)
            Color.black.opacity(0.18)
        }
        .ignoresSafeArea()
    }
}

struct Panel: ViewModifier {
    var padding: CGFloat = 16
    func body(content: Content) -> some View {
        content.padding(padding)
            .background(Theme.panel, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Theme.stroke))
    }
}
extension View {
    func panel(_ padding: CGFloat = 16) -> some View { modifier(Panel(padding: padding)) }
    /// Keeps scrolled text from colliding with the clock on screens without a navigation bar.
    func statusBarBackdrop() -> some View {
        mask { Rectangle().ignoresSafeArea(edges: [.bottom, .horizontal]) }
    }
    /// Shared look of a pushed tool screen.
    func toolScreen(_ tool: Tool, title: String? = nil) -> some View {
        self.background(ToolBackground(tool: tool))
            .foregroundStyle(.white)
            .navigationTitle(title ?? tool.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.hidden, for: .navigationBar)
    }
}

struct ToolIcon: View {
    let tool: Tool
    var size: CGFloat = 46
    var body: some View {
        Image(systemName: tool.icon).font(.system(size: size * 0.43, weight: .semibold)).foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(LinearGradient(colors: [tool.accent.opacity(0.9), tool.gradient[1]], startPoint: .topLeading, endPoint: .bottomTrailing),
                        in: RoundedRectangle(cornerRadius: size * 0.28, style: .continuous))
            .accessibilityHidden(true)
    }
}

struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.scaleEffect(configuration.isPressed ? 0.96 : 1).animation(.snappy(duration: 0.2), value: configuration.isPressed)
    }
}

/// The app's round action button with a light ring.
struct RoundButton: View {
    let title: String
    let tool: Tool
    let action: () -> Void
    @State private var spin = false
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        Button(action: action) {
            Text(title).font(.headline).minimumScaleFactor(0.7).padding(8)
                .frame(width: 116, height: 116)
                .background(LinearGradient(colors: [tool.accent, tool.gradient[1], tool.gradient[0]], startPoint: .topLeading, endPoint: .bottomTrailing), in: Circle())
                .overlay {
                    Circle().trim(from: 0, to: 0.7)
                        .stroke(AngularGradient(colors: [.white.opacity(0), .white], center: .center, startAngle: .zero, endAngle: .degrees(252)), lineWidth: 3)
                        .rotationEffect(.degrees(spin ? 360 : 0))
                }
                .shadow(color: tool.accent.opacity(0.45), radius: 22)
        }
        .buttonStyle(PressStyle())
        .onAppear { if !still { withAnimation(.linear(duration: 5).repeatForever(autoreverses: false)) { spin = true } } }
    }
}

struct WideButton: View {
    let title: String
    var icon: String?
    var tint: Color = .white
    var disabled = false
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) { if let icon { Image(systemName: icon) }; Text(title) }
                .font(.headline).foregroundStyle(.black)
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(tint, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .opacity(disabled ? 0.4 : 1)
        }
        .buttonStyle(PressStyle()).disabled(disabled)
    }
}

/// Centred message for empty, blocked and intro states.
struct Notice<Actions: View>: View {
    let tool: Tool
    let title: String
    let text: String
    @ViewBuilder var actions: Actions
    var body: some View {
        VStack(spacing: 14) {
            Spacer()
            ToolIcon(tool: tool, size: 104).shadow(color: tool.accent.opacity(0.4), radius: 26)
            Text(title).font(.system(.title2, design: .rounded, weight: .bold)).multilineTextAlignment(.center)
            Text(text).font(.subheadline).foregroundStyle(Theme.soft).multilineTextAlignment(.center)
            Spacer()
            actions
        }
        .padding(24).frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
