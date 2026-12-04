import AppKit
import SwiftUI

@inline(__always) func fract(_ v: Double) -> Double { v - floor(v) }
/// Deterministic pseudo-random in 0..<1 for particle seeds.
@inline(__always) func hash01(_ i: Int, _ salt: Double = 0) -> Double { fract(sin(Double(i) * 12.9898 + salt * 78.233) * 43758.5453) }

/// Full-window gradient with slowly drifting, blurred colour blobs.
/// The blobs move with long repeat-forever animations (no per-frame redraw of the blur).
struct AnimatedBackground: View {
    let module: Module
    @State private var drift = false

    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height, m = max(w, h)
            ZStack {
                LinearGradient(colors: module.gradient, startPoint: .topLeading, endPoint: .bottomTrailing)
                blob(module.accent.opacity(0.5), size: m * 0.55)
                    .position(x: w * (drift ? 0.84 : 0.62), y: h * (drift ? 0.14 : 0.32))
                blob(module.gradient[0].opacity(0.9), size: m * 0.6)
                    .position(x: w * (drift ? 0.10 : 0.28), y: h * (drift ? 0.92 : 0.78))
                blob(Color.white.opacity(0.14), size: m * 0.35)
                    .position(x: w * (drift ? 0.30 : 0.60), y: h * (drift ? 0.38 : 0.55))
                LinearGradient(colors: [.clear, Color.black.opacity(0.32)], startPoint: .center, endPoint: .bottom)
            }
            .animation(.easeInOut(duration: 3.0), value: module)
        }
        .ignoresSafeArea()

    }

    private func blob(_ c: Color, size: CGFloat) -> some View {
        // Rendered once into a bitmap; the drift animation then only moves it.
        Circle().fill(c).frame(width: size, height: size)
            .padding(size * 0.3).blur(radius: size * 0.28).drawingGroup()
    }
}

/// Decorative motion only runs while the Djie Clean window is in front and visible,
/// so the app costs (almost) nothing when you are working in another app.
@MainActor
final class Motion: ObservableObject {
    static let shared = Motion()
    @Published private(set) var active = true
    private init() {
        let nc = NotificationCenter.default
        let names: [Notification.Name] = [NSApplication.didBecomeActiveNotification, NSApplication.didResignActiveNotification,
                                          NSWindow.didChangeOcclusionStateNotification, NSWindow.didMiniaturizeNotification,
                                          NSWindow.didDeminiaturizeNotification]
        for n in names {
            nc.addObserver(forName: n, object: nil, queue: .main) { _ in MainActor.assumeIsolated { Motion.shared.update() } }
        }
    }
    func update() {
        let a = NSApp.isActive && NSApp.windows.contains { $0.isVisible && $0.canBecomeMain && $0.occlusionState.contains(.visible) }
        if a != active { active = a }
    }
}

/// Cached file / app icons (asking NSWorkspace on every frame is slow).
enum IconCache {
    private static let cache = NSCache<NSString, NSImage>()
    static func icon(_ path: String) -> NSImage {
        if let i = cache.object(forKey: path as NSString) { return i }
        let i = NSWorkspace.shared.icon(forFile: path)
        cache.setObject(i, forKey: path as NSString)
        return i
    }
}

/// Soft particles drifting upward.
struct FloatingParticles: View {
    var count = 22
    var speed = 1.0
    var color: Color = .white

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 20)) { tl in
            Canvas { ctx, size in
                let t = tl.date.timeIntervalSinceReferenceDate * speed
                for i in 0..<count {
                    let r1 = hash01(i, 1), r2 = hash01(i, 2), r3 = hash01(i, 3)
                    let p = fract(t * (0.04 + 0.05 * r2) + r1)
                    let x = size.width * r3 + sin(t * 0.9 + Double(i)) * 14
                    let y = size.height * (1 - p)
                    let r = 1.5 + 3.5 * r2
                    ctx.opacity = sin(p * .pi) * 0.75
                    ctx.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)), with: .color(color))
                }
            }
        }
        .allowsHitTesting(false)
    }
}

/// Confetti explosion whenever `trigger` changes.
struct ConfettiBurst: View {
    let trigger: Int
    @State private var start: Date?
    private let duration = 2.4
    private let colors: [Color] = [.white, Theme.lime, Theme.teal, Theme.amber, Theme.coral, Color(red: 0.7, green: 0.55, blue: 1)]

    var body: some View {
        TimelineView(.animation(paused: start == nil)) { tl in
            Canvas { ctx, size in
                guard let start else { return }
                let e = tl.date.timeIntervalSince(start)
                guard e < duration else { return }
                let origin = CGPoint(x: size.width / 2, y: size.height * 0.42)
                for i in 0..<120 {
                    let a = hash01(i, 4) * 2 * .pi
                    let v = 220 + hash01(i, 5) * 520
                    let x = origin.x + cos(a) * v * e
                    let y = origin.y + sin(a) * v * e * 0.8 + 420 * e * e
                    let w = 4 + hash01(i, 6) * 6, h = w * 0.55
                    var c = ctx
                    c.opacity = max(0, 1 - e / duration)
                    c.translateBy(x: x, y: y)
                    c.rotate(by: .radians(e * (4 + hash01(i, 7) * 8)))
                    c.fill(Path(roundedRect: CGRect(x: -w / 2, y: -h / 2, width: w, height: h), cornerRadius: 1.2),
                           with: .color(colors[i % colors.count]))
                }
            }
        }
        .allowsHitTesting(false)
        .onChange(of: trigger) {
            start = Date()
            Task { try? await Task.sleep(for: .seconds(duration + 0.1)); start = nil }
        }
    }
}

/// Slides + fades a view in, delayed by its index.
struct StaggerIn: ViewModifier {
    let index: Int
    @State private var shown = false
    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .offset(y: shown ? 0 : 24)
            .scaleEffect(shown ? 1 : 0.96)
            .onAppear {
                withAnimation(.spring(response: 0.55, dampingFraction: 0.78).delay(0.06 * Double(index))) { shown = true }
            }
    }
}
extension View {
    func staggerIn(_ index: Int) -> some View { modifier(StaggerIn(index: index)) }
}

/// Springy press feedback for custom buttons.
struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.92 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.6), value: configuration.isPressed)
    }
}
