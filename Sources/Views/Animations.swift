import SwiftUI

@inline(__always) func fract(_ v: Double) -> Double { v - floor(v) }
/// Deterministic pseudo-random in 0..<1 for particle seeds.
@inline(__always) func hash01(_ i: Int, _ salt: Double = 0) -> Double { fract(sin(Double(i) * 12.9898 + salt * 78.233) * 43758.5453) }

/// Full-window gradient with slowly drifting, blurred colour blobs.
struct AnimatedBackground: View {
    let module: Module

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30)) { tl in
            let t = tl.date.timeIntervalSinceReferenceDate
            GeometryReader { g in
                let w = g.size.width, h = g.size.height
                ZStack {
                    LinearGradient(colors: module.gradient, startPoint: .topLeading, endPoint: .bottomTrailing)
                    blob(module.accent.opacity(0.55), size: max(w, h) * 0.55,
                         x: w * (0.72 + 0.14 * sin(t * 0.11)), y: h * (0.22 + 0.10 * cos(t * 0.13)))
                    blob(module.gradient[0].opacity(0.9), size: max(w, h) * 0.6,
                         x: w * (0.18 + 0.10 * cos(t * 0.09)), y: h * (0.85 + 0.08 * sin(t * 0.12)))
                    blob(Color.white.opacity(0.16), size: max(w, h) * 0.35,
                         x: w * (0.45 + 0.18 * sin(t * 0.07 + 1)), y: h * (0.45 + 0.15 * cos(t * 0.08 + 2)))
                    LinearGradient(colors: [.clear, Color.black.opacity(0.32)], startPoint: .center, endPoint: .bottom)
                }
                .drawingGroup()
            }
        }
        .ignoresSafeArea()
    }

    private func blob(_ c: Color, size: CGFloat, x: CGFloat, y: CGFloat) -> some View {
        Circle().fill(c).frame(width: size, height: size).blur(radius: size * 0.28).position(x: x, y: y)
    }
}

/// Soft particles drifting upward.
struct FloatingParticles: View {
    var count = 22
    var speed = 1.0
    var color: Color = .white

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30)) { tl in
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
