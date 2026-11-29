import AppKit
import CoreGraphics
import Foundation

/// 1024 kaynak ikonu Apple'ın macOS ızgarasına oturtur: ~824×824 süperelips,
/// tuvalin ortasında, köşeler saydam. Gölge eklenmez (Dock kendi gölgesini basar).
///
/// Kullanım: make-icon <kaynak.png> <maskeli.png> [kanıt.png]
@main
struct MakeIcon {
    static func main() {
        let args = CommandLine.arguments
        guard args.count >= 3 else {
            fputs("usage: make-icon <src.png> <masked.png> [proof.png]\n", stderr)
            exit(2)
        }
        do {
            let proof = args.count > 3 ? URL(fileURLWithPath: args[3]) : nil
            try run(
                src: URL(fileURLWithPath: args[1]),
                masked: URL(fileURLWithPath: args[2]),
                proof: proof
            )
        } catch {
            fputs("make-icon: \(error)\n", stderr)
            exit(1)
        }
    }

    static func run(src: URL, masked: URL, proof: URL?) throws {
        guard let image = NSImage(contentsOf: src) else { throw CocoaError(.fileReadCorruptFile) }
        var proposed = CGRect(origin: .zero, size: image.size)
        guard let cg = image.cgImage(forProposedRect: &proposed, context: nil, hints: nil) else {
            throw CocoaError(.fileReadCorruptFile)
        }

        let size = 1024
        let side: CGFloat = 824
        let origin = (CGFloat(size) - side) / 2
        let box = CGRect(x: origin, y: origin, width: side, height: side)
        // Kaynak süperelips tuvali doldurmuyor; beyaz kenar maskenin içinde halka kalmasın.
        let placed = placement(of: cg, canvas: CGFloat(size), maskSide: side)

        guard let ctx = CGContext(
            data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { throw CocoaError(.coderInvalidValue) }

        ctx.clear(CGRect(x: 0, y: 0, width: size, height: size))
        ctx.interpolationQuality = .high
        ctx.setAllowsAntialiasing(true)
        ctx.setShouldAntialias(true)
        ctx.addPath(superellipse(in: box, n: 5, samples: 128))
        ctx.clip()
        ctx.draw(cg, in: placed)
        guard let out = ctx.makeImage() else { throw CocoaError(.coderInvalidValue) }
        try writePNG(out, to: masked)

        if let proof {
            guard let proofCtx = CGContext(
                data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { throw CocoaError(.coderInvalidValue) }
            proofCtx.setFillColor(CGColor(red: 0.91, green: 0.91, blue: 0.89, alpha: 1))
            proofCtx.fill(CGRect(x: 0, y: 0, width: size, height: size))
            proofCtx.draw(out, in: CGRect(x: 0, y: 0, width: size, height: size))
            guard let proofImage = proofCtx.makeImage() else { throw CocoaError(.coderInvalidValue) }
            try writePNG(proofImage, to: proof)
        }
        fputs("make-icon: \(masked.path)\n", stderr)
    }

    /// Beyaz olmayan içeriği 824 süperelipsin kenarına oturtur. Köşe beyazı maskenin dışında kalır.
    static func placement(of image: CGImage, canvas: CGFloat, maskSide: CGFloat) -> CGRect {
        let w = image.width
        let h = image.height
        let bounds = contentBounds(image) ?? CGRect(x: 0, y: 0, width: w, height: h)
        let contentW = max(bounds.width, 1)
        let contentH = max(bounds.height, 1)
        let scale = maskSide / max(contentW, contentH)
        let drawW = CGFloat(w) * scale
        let drawH = CGFloat(h) * scale
        // CGImage çiziminde üst kenar rect.maxY'dedir. İçerik merkezi tuval ortasına gelsin.
        let midX = bounds.midX
        let midYFromTop = bounds.midY
        let minX = canvas / 2 - midX * scale
        let minY = canvas / 2 - (CGFloat(h) - midYFromTop) * scale
        return CGRect(x: minX, y: minY, width: drawW, height: drawH)
    }

    /// Üst-sol orijinli, beyaz olmayan piksel kutusu.
    static func contentBounds(_ image: CGImage) -> CGRect? {
        guard let data = image.dataProvider?.data, let ptr = CFDataGetBytePtr(data) else { return nil }
        let w = image.width
        let h = image.height
        let bpr = image.bytesPerRow
        let bpp = max(image.bitsPerPixel / 8, 1)
        func white(_ x: Int, _ y: Int) -> Bool {
            let i = y * bpr + x * bpp
            let r = ptr[i]
            let g = bpp > 1 ? ptr[i + 1] : r
            let b = bpp > 2 ? ptr[i + 2] : r
            let a = bpp > 3 ? ptr[i + 3] : 255
            if a < 16 { return true }
            return r > 245 && g > 245 && b > 245
        }
        var minX = w, minY = h, maxX = 0, maxY = 0
        var any = false
        for y in 0..<h {
            for x in 0..<w where !white(x, y) {
                any = true
                if x < minX { minX = x }
                if y < minY { minY = y }
                if x > maxX { maxX = x }
                if y > maxY { maxY = y }
            }
        }
        guard any else { return nil }
        return CGRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1)
    }

    /// |x/a|^n + |y/b|^n = 1. n = 5 → macOS squircle'a yakın.
    static func superellipse(in rect: CGRect, n: CGFloat, samples: Int) -> CGPath {
        let path = CGMutablePath()
        let a = rect.width / 2
        let b = rect.height / 2
        let cx = rect.midX
        let cy = rect.midY
        let exp = 2 / n
        let count = max(samples, 8) * 4
        for i in 0...count {
            let t = CGFloat(i) / CGFloat(count) * 2 * .pi
            let ct = cos(t)
            let st = sin(t)
            let x = cx + sgn(ct) * CGFloat(pow(Double(abs(ct)), Double(exp))) * a
            let y = cy + sgn(st) * CGFloat(pow(Double(abs(st)), Double(exp))) * b
            let p = CGPoint(x: x, y: y)
            if i == 0 { path.move(to: p) } else { path.addLine(to: p) }
        }
        path.closeSubpath()
        return path
    }

    static func sgn(_ v: CGFloat) -> CGFloat { v < 0 ? -1 : 1 }

    static func writePNG(_ image: CGImage, to url: URL) throws {
        let rep = NSBitmapImageRep(cgImage: image)
        guard let data = rep.representation(using: .png, properties: [:]) else {
            throw CocoaError(.coderInvalidValue)
        }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url, options: .atomic)
    }
}
