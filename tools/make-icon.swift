// Renders the Djie Clean app icon (1024×1024 PNG) with SwiftUI.
// Usage: swift tools/make-icon.swift <output.png>
import SwiftUI
import AppKit

struct IconArt: View {
    var body: some View {
        ZStack {
            // macOS icon grid: 824pt rounded square centred in 1024 canvas.
            RoundedRectangle(cornerRadius: 185, style: .continuous)
                .fill(LinearGradient(colors: [Color(red: 0.16, green: 0.08, blue: 0.40),
                                              Color(red: 0.55, green: 0.13, blue: 0.50),
                                              Color(red: 0.90, green: 0.33, blue: 0.48)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                .overlay(
                    RoundedRectangle(cornerRadius: 185, style: .continuous)
                        .fill(RadialGradient(colors: [.white.opacity(0.28), .clear], center: UnitPoint(x: 0.5, y: 0.30),
                                             startRadius: 10, endRadius: 420))
                )
                .overlay(RoundedRectangle(cornerRadius: 185, style: .continuous).strokeBorder(.white.opacity(0.18), lineWidth: 4))
                .frame(width: 824, height: 824)
                .shadow(color: .black.opacity(0.35), radius: 24, y: 14)

            // Glow + glossy orb
            Circle().fill(Color(red: 0.45, green: 0.95, blue: 0.75).opacity(0.45)).frame(width: 560, height: 560).blur(radius: 70)
            Circle()
                .fill(LinearGradient(colors: [Color(red: 0.55, green: 1.0, blue: 0.80), Color(red: 0.10, green: 0.70, blue: 0.62)],
                                     startPoint: .top, endPoint: .bottom))
                .frame(width: 470, height: 470)
                .overlay(Circle().strokeBorder(.white.opacity(0.55), lineWidth: 6))
                .overlay(
                    Ellipse().fill(LinearGradient(colors: [.white.opacity(0.65), .white.opacity(0)], startPoint: .top, endPoint: .bottom))
                        .frame(width: 330, height: 170).offset(y: -130)
                )
                .shadow(color: .black.opacity(0.25), radius: 20, y: 12)

            // Leaf mark
            Image(systemName: "leaf.fill")
                .font(.system(size: 250, weight: .bold))
                .foregroundStyle(.white)
                .shadow(color: Color(red: 0.0, green: 0.35, blue: 0.30).opacity(0.6), radius: 10, y: 8)
                .offset(x: -6, y: 10)

            // Sparkles
            Image(systemName: "sparkle").font(.system(size: 120, weight: .bold)).foregroundStyle(.white)
                .shadow(color: .white.opacity(0.8), radius: 16).offset(x: 230, y: -235)
            Image(systemName: "sparkle").font(.system(size: 64, weight: .bold)).foregroundStyle(.white.opacity(0.9))
                .offset(x: 300, y: -120)
        }
        .frame(width: 1024, height: 1024)
    }
}

let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "icon-1024.png"
MainActor.assumeIsolated {
    let r = ImageRenderer(content: IconArt())
    r.scale = 1
    guard let cg = r.cgImage else { fatalError("render failed") }
    let rep = NSBitmapImageRep(cgImage: cg)
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
    print("wrote \(out)")
}
