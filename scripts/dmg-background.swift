import AppKit
import Foundation

// İkon görünümü 640×480 pt. Pencere başlığı buna dahil değil (make-dmg.sh +28 pt).
// Çizim noktası sol alt. Finder ikon konumu sol üstten: KaiLabel {180,198}, Applications {460,198}.
let points = NSSize(width: 640, height: 480)
let scale: CGFloat = 2
let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "background.png"

guard let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil,
    pixelsWide: Int(points.width * scale),
    pixelsHigh: Int(points.height * scale),
    bitsPerSample: 8,
    samplesPerPixel: 4,
    hasAlpha: true,
    isPlanar: false,
    colorSpaceName: .deviceRGB,
    bytesPerRow: 0,
    bitsPerPixel: 0
) else {
    fputs("arka plan üretilemedi\n", stderr)
    exit(1)
}
rep.size = points

NSGraphicsContext.saveGraphicsState()
let graphics = NSGraphicsContext(bitmapImageRep: rep)
graphics?.imageInterpolation = .high
NSGraphicsContext.current = graphics

NSColor(srgbRed: 0xF6 / 255, green: 0xF6 / 255, blue: 0xF3 / 255, alpha: 1).setFill()
NSBezierPath(rect: NSRect(origin: .zero, size: points)).fill()

let accent = NSColor(srgbRed: 0x1F / 255, green: 0x4F / 255, blue: 0xD1 / 255, alpha: 1)
let iconCenterFromTop: CGFloat = 198
let arrowY = points.height - iconCenterFromTop
accent.setFill()
NSBezierPath(rect: NSRect(x: 300, y: arrowY - 1.5, width: 22, height: 3)).fill()
let head = NSBezierPath()
head.move(to: NSPoint(x: 318, y: arrowY - 7))
head.line(to: NSPoint(x: 332, y: arrowY))
head.line(to: NSPoint(x: 318, y: arrowY + 7))
head.close()
head.fill()

let title = "Uygulamalar klasörüne sürükle" as NSString
let attrs: [NSAttributedString.Key: Any] = [
    .font: NSFont.systemFont(ofSize: 18, weight: .semibold),
    .foregroundColor: NSColor(srgbRed: 0x14 / 255, green: 0x16 / 255, blue: 0x1C / 255, alpha: 1)
]
let box = title.size(withAttributes: attrs)
// Taban çizgisi alttan 156 pt. Yazının dibi ~150 pt içeride; güvenli alan ≥ 60 pt.
title.draw(at: NSPoint(x: (points.width - box.width) / 2, y: 156), withAttributes: attrs)

NSGraphicsContext.restoreGraphicsState()

guard let png = rep.representation(using: .png, properties: [:]) else {
    fputs("arka plan üretilemedi\n", stderr)
    exit(1)
}
try png.write(to: URL(fileURLWithPath: out))
