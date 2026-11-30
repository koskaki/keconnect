// Membuat ikon Mac (mac/Resources/AppIcon.icns). Ikon Android = res/drawable/ic_launcher_fg.xml dengan bentuk yang sama.
// Jalankan: swift scripts/make-icons.swift
import AppKit

// Bentuk di grid 24 satuan (sama dengan vektor Android): layar laptop, alas laptop, HP di depan kanan.
func glyph(_ ctx: CGContext, unit u: CGFloat, origin o: CGPoint) {
    func r(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect {
        CGRect(x: o.x + x * u, y: o.y + (24 - y - h) * u, width: w * u, height: h * u)  // y dari atas, seperti vektor
    }
    ctx.setStrokeColor(.white); ctx.setFillColor(.white); ctx.setLineWidth(1.6 * u)
    ctx.saveGState()
    // Celah di sekitar HP: potong garis laptop di area ini.
    ctx.addRect(CGRect(x: 0, y: 0, width: ctx.width, height: ctx.height)); ctx.addRect(r(13.2, 7.2, 9.6, 14.6))
    ctx.clip(using: .evenOdd)
    ctx.addPath(CGPath(roundedRect: r(2, 4, 15, 10), cornerWidth: 1.5 * u, cornerHeight: 1.5 * u, transform: nil)); ctx.strokePath()
    ctx.addPath(CGPath(roundedRect: r(0.5, 15, 18, 1.6), cornerWidth: 0.8 * u, cornerHeight: 0.8 * u, transform: nil)); ctx.fillPath()
    ctx.restoreGState()
    ctx.addPath(CGPath(roundedRect: r(14.5, 8.5, 7, 12), cornerWidth: 1.6 * u, cornerHeight: 1.6 * u, transform: nil)); ctx.strokePath()
    ctx.fillEllipse(in: r(17.3, 17.9, 1.4, 1.4))
}

func render(_ size: Int) -> Data {
    let s = CGFloat(size)
    let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let inset = s * 100 / 1024, box = CGRect(x: inset, y: inset, width: s - 2 * inset, height: s - 2 * inset)
    let shape = CGPath(roundedRect: box, cornerWidth: box.width * 0.225, cornerHeight: box.width * 0.225, transform: nil)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -s * 0.01), blur: s * 0.02, color: CGColor(gray: 0, alpha: 0.3))
    ctx.addPath(shape); ctx.setFillColor(.black); ctx.fillPath()
    ctx.restoreGState()
    ctx.addPath(shape); ctx.clip()
    let gradient = CGGradient(colorsSpace: nil, colors: [CGColor(srgbRed: 0.10, green: 0.76, blue: 0.90, alpha: 1),
                                                          CGColor(srgbRed: 0.18, green: 0.44, blue: 0.92, alpha: 1)] as CFArray, locations: nil)!
    ctx.drawLinearGradient(gradient, start: CGPoint(x: 0, y: box.maxY), end: CGPoint(x: 0, y: box.minY), options: [])
    let u = box.width * 0.62 / 24
    glyph(ctx, unit: u, origin: CGPoint(x: s / 2 - 12 * u + 0.35 * u, y: s / 2 - 12 * u - 0.9 * u))
    return NSBitmapImageRep(cgImage: ctx.makeImage()!).representation(using: .png, properties: [:])!
}

let set = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("AppIcon.iconset")
try? FileManager.default.removeItem(at: set)
try! FileManager.default.createDirectory(at: set, withIntermediateDirectories: true)
for base in [16, 32, 128, 256, 512] {
    try! render(base).write(to: set.appendingPathComponent("icon_\(base)x\(base).png"))
    try! render(base * 2).write(to: set.appendingPathComponent("icon_\(base)x\(base)@2x.png"))
}
let p = Process()
p.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
p.arguments = ["-c", "icns", set.path, "-o", "mac/Resources/AppIcon.icns"]
try! p.run(); p.waitUntilExit()
print(p.terminationStatus == 0 ? "AppIcon.icns dibuat" : "iconutil gagal")
