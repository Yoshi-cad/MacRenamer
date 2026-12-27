// アプリアイコンを描画して iconset を書き出す: swift icon.swift <出力.iconset>
import AppKit
let out = URL(fileURLWithPath: CommandLine.arguments[1])
try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
func draw(_ px: Int) -> Data {
    let r = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: r)
    let t = NSAffineTransform(); t.scale(by: CGFloat(px) / 1024); t.concat()
    func c(_ h: Int) -> NSColor { NSColor(srgbRed: CGFloat(h >> 16) / 255, green: CGFloat(h >> 8 & 255) / 255, blue: CGFloat(h & 255) / 255, alpha: 1) }
    func rr(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ q: CGFloat) -> NSBezierPath { NSBezierPath(roundedRect: NSRect(x: x, y: y, width: w, height: h), xRadius: q, yRadius: q) }
    NSGradient(starting: c(0x35C08E), ending: c(0x12805F))!.draw(in: rr(100, 100, 824, 824, 185), angle: -90)
    // 3 枚の名札。左の四角が番号、右の線が名前
    for (i, y) in [CGFloat(640), 442, 244].enumerated() {
        c(0xFFFFFF).setFill(); rr(222, y, 580, 150, 34).fill()
        c(0xF5A623).setFill(); rr(250, y + 28, 94, 94, 22).fill()
        let n = NSAttributedString(string: "\(i + 1)", attributes: [.font: NSFont.systemFont(ofSize: 76, weight: .heavy), .foregroundColor: c(0xFFFFFF)])
        let z = n.size(); n.draw(at: NSPoint(x: 297 - z.width / 2, y: y + 75 - z.height / 2))
        c(0x9CCFBC).setFill(); rr(380, y + 58, [360, 270, 320][i], 34, 17).fill()
    }
    NSGraphicsContext.restoreGraphicsState()
    return r.representation(using: .png, properties: [:])!
}
for s in [16, 32, 128, 256, 512] {
    try draw(s).write(to: out.appendingPathComponent("icon_\(s)x\(s).png"))
    try draw(s * 2).write(to: out.appendingPathComponent("icon_\(s)x\(s)@2x.png"))
}
