// Render ikon Djie Clean ke PNG — satu keluarga dengan Djie Shell (resep latar, gradien & bingkai sama),
// simbolnya kilau bersih.
// Pakai: swift tools/make-icon.swift icon <out.png> <size>
import AppKit

func hex(_ s: String, _ a: CGFloat = 1) -> NSColor {
    let v = UInt64(s.dropFirst(), radix: 16)!
    return NSColor(srgbRed: CGFloat((v >> 16) & 0xFF) / 255, green: CGFloat((v >> 8) & 0xFF) / 255, blue: CGFloat(v & 0xFF) / 255, alpha: a)
}

let teal = hex("#3FD0B4"), blue = hex("#5B9CF5"), violet = hex("#9D7CF2")

/// Squircle gaya macOS (superellipse) di dalam rect.
func squircle(_ r: CGRect) -> NSBezierPath {
    let p = NSBezierPath()
    let n: CGFloat = 5, steps = 360
    for i in 0...steps {
        let t = CGFloat(i) / CGFloat(steps) * 2 * .pi
        let c = cos(t), s = sin(t)
        let x = pow(abs(c), 2 / n) * (c < 0 ? -1 : 1), y = pow(abs(s), 2 / n) * (s < 0 ? -1 : 1)
        let pt = NSPoint(x: r.midX + x * r.width / 2, y: r.midY + y * r.height / 2)
        i == 0 ? p.move(to: pt) : p.line(to: pt)
    }
    p.close()
    return p
}

/// Gambar ikon di context saat ini, menempati `rect`.
func drawIcon(in rect: CGRect) {
    let ctx = NSGraphicsContext.current!.cgContext
    let s = rect.width
    let body = rect.insetBy(dx: s * 0.1, dy: s * 0.1) // margin standar ikon macOS
    let shape = squircle(body)

    // Bayangan lembut
    NSGraphicsContext.saveGraphicsState()
    let sh = NSShadow(); sh.shadowBlurRadius = s * 0.04; sh.shadowOffset = NSSize(width: 0, height: -s * 0.015)
    sh.shadowColor = NSColor.black.withAlphaComponent(0.45); sh.set()
    hex("#07090D").setFill(); shape.fill()
    NSGraphicsContext.restoreGraphicsState()

    // Latar: gelap dengan cahaya teal-ungu dari atas
    NSGraphicsContext.saveGraphicsState()
    shape.addClip()
    NSGradient(colors: [hex("#121826"), hex("#080A10")])!.draw(in: body, angle: -90)
    let glow = NSGradient(colors: [teal.withAlphaComponent(0.55), blue.withAlphaComponent(0.25), .clear])!
    glow.draw(fromCenter: NSPoint(x: body.midX - s * 0.12, y: body.maxY + s * 0.02), radius: 0,
              toCenter: NSPoint(x: body.midX - s * 0.12, y: body.maxY + s * 0.02), radius: s * 0.62, options: [])
    let glow2 = NSGradient(colors: [violet.withAlphaComponent(0.35), .clear])!
    glow2.draw(fromCenter: NSPoint(x: body.maxX, y: body.minY), radius: 0,
               toCenter: NSPoint(x: body.maxX, y: body.minY), radius: s * 0.5, options: [])

    // Grid titik halus
    let dot = s * 0.006, gap = s * 0.052
    var y = body.minY + gap / 2
    while y < body.maxY {
        var x = body.minX + gap / 2
        while x < body.maxX {
            NSColor.white.withAlphaComponent(0.05).setFill()
            NSBezierPath(ovalIn: CGRect(x: x - dot, y: y - dot, width: dot * 2, height: dot * 2)).fill()
            x += gap
        }
        y += gap
    }

    // Simbol: huruf "D" tebal membulat (seperti Djie Cast) berisi gradien, dengan kilau putih di sudutnya
    func sparkle(_ cx: CGFloat, _ cy: CGFloat, _ r: CGFloat) -> NSBezierPath {
        let p = NSBezierPath(), k = r * 0.18
        p.move(to: NSPoint(x: cx, y: cy + r))
        p.curve(to: NSPoint(x: cx + r, y: cy), controlPoint1: NSPoint(x: cx + k * 0.4, y: cy + k), controlPoint2: NSPoint(x: cx + k, y: cy + k * 0.4))
        p.curve(to: NSPoint(x: cx, y: cy - r), controlPoint1: NSPoint(x: cx + k, y: cy - k * 0.4), controlPoint2: NSPoint(x: cx + k * 0.4, y: cy - k))
        p.curve(to: NSPoint(x: cx - r, y: cy), controlPoint1: NSPoint(x: cx - k * 0.4, y: cy - k), controlPoint2: NSPoint(x: cx - k, y: cy - k * 0.4))
        p.curve(to: NSPoint(x: cx, y: cy + r), controlPoint1: NSPoint(x: cx - k, y: cy + k * 0.4), controlPoint2: NSPoint(x: cx - k * 0.4, y: cy + k))
        p.close()
        return p
    }
    // Huruf D dari font sistem Rounded Black
    let base = NSFont.systemFont(ofSize: s * 0.56, weight: .black)
    let font = NSFont(descriptor: base.fontDescriptor.withDesign(.rounded) ?? base.fontDescriptor, size: s * 0.56) ?? base
    var glyphs = [CGGlyph](repeating: 0, count: 1)
    let chars = Array("D".utf16)
    CTFontGetGlyphsForCharacters(font as CTFont, chars, &glyphs, 1)
    let gPath = CTFontCreatePathForGlyph(font as CTFont, glyphs[0], nil)!
    let gb = gPath.boundingBoxOfPath
    let ox = body.midX - gb.midX - s * 0.02, oy = body.midY - gb.midY - s * 0.01
    var tf = CGAffineTransform(translationX: ox, y: oy)
    let dPath = gPath.copy(using: &tf)!

    // Glow lembut di belakang huruf
    ctx.saveGState()
    ctx.setShadow(offset: .zero, blur: s * 0.07, color: teal.withAlphaComponent(0.75).cgColor)
    ctx.addPath(dPath); ctx.setFillColor(NSColor.white.cgColor); ctx.fillPath()
    ctx.restoreGState()
    // Isi gradien
    ctx.saveGState()
    ctx.addPath(dPath); ctx.clip()
    NSGradient(colors: [teal, blue, violet])!.draw(in: CGRect(x: ox + gb.minX, y: oy + gb.minY, width: gb.width, height: gb.height), angle: -50)
    // kilap kaca di separuh atas huruf
    NSGradient(colors: [NSColor.white.withAlphaComponent(0.35), NSColor.white.withAlphaComponent(0)])!
        .draw(in: CGRect(x: ox + gb.minX, y: oy + gb.midY, width: gb.width, height: gb.height / 2), angle: -90)
    ctx.restoreGState()

    // Kilau putih: satu besar menempel di sudut kanan atas huruf, satu kecil
    let spX = ox + gb.maxX - s * 0.02, spY = oy + gb.maxY - s * 0.02
    ctx.saveGState()
    ctx.setShadow(offset: .zero, blur: s * 0.035, color: NSColor.white.withAlphaComponent(0.9).cgColor)
    NSColor.white.setFill()
    sparkle(spX, spY, s * 0.11).fill()
    sparkle(spX + s * 0.075, spY - s * 0.15, s * 0.045).fill()
    ctx.restoreGState()

    // Kilau tepi atas & border gradien tipis
    NSGradient(colors: [NSColor.white.withAlphaComponent(0.10), .clear])!
        .draw(in: CGRect(x: body.minX, y: body.midY, width: body.width, height: body.height / 2), angle: -90)
    NSGraphicsContext.restoreGraphicsState()
    shape.lineWidth = s * 0.008
    NSGraphicsContext.saveGraphicsState()
    shape.addClip()
    ctx.saveGState()
    ctx.setLineWidth(s * 0.012)
    ctx.addPath(shape.cgPathCompat); ctx.replacePathWithStrokedPath(); ctx.clip()
    NSGradient(colors: [teal.withAlphaComponent(0.9), blue.withAlphaComponent(0.5), violet.withAlphaComponent(0.8)])!.draw(in: body, angle: -45)
    ctx.restoreGState()
    NSGraphicsContext.restoreGraphicsState()
}

extension NSBezierPath {
    var cgPathCompat: CGPath {
        let path = CGMutablePath()
        var pts = [NSPoint](repeating: .zero, count: 3)
        for i in 0..<elementCount {
            switch element(at: i, associatedPoints: &pts) {
            case .moveTo: path.move(to: pts[0])
            case .lineTo: path.addLine(to: pts[0])
            case .curveTo, .cubicCurveTo: path.addCurve(to: pts[2], control1: pts[0], control2: pts[1])
            case .quadraticCurveTo: path.addQuadCurve(to: pts[1], control: pts[0])
            case .closePath: path.closeSubpath()
            @unknown default: break
            }
        }
        return path
    }
}

func render(_ size: NSSize, _ draw: () -> Void) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width), pixelsHigh: Int(size.height),
                               bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    draw()
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

let args = CommandLine.arguments
let out = URL(fileURLWithPath: args[2])
switch args[1] {
case "icon":
    let n = CGFloat(Int(args[3]) ?? 1024)
    try! render(NSSize(width: n, height: n)) { drawIcon(in: CGRect(x: 0, y: 0, width: n, height: n)) }.write(to: out)
default: break
}
