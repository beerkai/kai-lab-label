import Foundation
import CoreGraphics
import ImageIO
import LabelCore

/// PNG / JPEG kargo görselini kırpar, döndürür ve kenar boşluğuyla sığdırır.
public enum ImageRaster {
    public static func contentBounds(data: Data) -> PDFContentBounds? {
        guard let image = decode(data) else { return nil }
        let width = image.width
        let height = image.height
        guard width > 0, height > 0 else { return nil }
        let pixels = grayscale(image, width: width, height: height)
        let box = inkBounds(pixels, width: width, height: height) ?? (0, 0, width - 1, height - 1)
        let w = Double(box.2 - box.0 + 1)
        let h = Double(box.3 - box.1 + 1)
        return PDFContentBounds(
            x: Double(box.0) / Double(width),
            y: Double(box.1) / Double(height),
            width: w / Double(width),
            height: h / Double(height),
            widthMM: w,
            heightMM: h
        )
    }

    public static func luminance(
        data: Data,
        pixelWidth: Int,
        pixelHeight: Int,
        rotation: Int,
        cropToContent: Bool,
        marginPx: Int
    ) -> [UInt8]? {
        guard pixelWidth > 0, pixelHeight > 0, let image = decode(data) else { return nil }
        let srcW = image.width
        let srcH = image.height
        guard srcW > 0, srcH > 0 else { return nil }
        var pixels = grayscale(image, width: srcW, height: srcH)
        var workW = srcW
        var workH = srcH
        if cropToContent, let box = inkBounds(pixels, width: srcW, height: srcH) {
            let cropped = crop(pixels, width: srcW, box: box)
            pixels = cropped.pixels
            workW = cropped.width
            workH = cropped.height
        }
        let turns = PDFPlacement.normalizedRotation(rotation)
        if turns != 0 {
            let turned = rotate(pixels, width: workW, height: workH, clockwise: turns)
            pixels = turned.pixels
            workW = turned.width
            workH = turned.height
        }
        let inset = max(0, min(marginPx, min(pixelWidth, pixelHeight) / 4))
        let fitted = PDFPlacement.fit(
            source: PDFPlacement.Size(width: Double(workW), height: Double(workH)),
            into: PDFPlacement.Size(width: Double(pixelWidth), height: Double(pixelHeight)),
            marginMM: Double(inset)
        )
        let destW = max(1, Int(fitted.width.rounded()))
        let destH = max(1, Int(fitted.height.rounded()))
        var originX = Int(fitted.x.rounded())
        var originY = Int(fitted.y.rounded())
        if originX < 0 { originX = 0 }
        if originY < 0 { originY = 0 }
        if originX + destW > pixelWidth { originX = max(0, pixelWidth - destW) }
        if originY + destH > pixelHeight { originY = max(0, pixelHeight - destH) }

        var out = [UInt8](repeating: 255, count: pixelWidth * pixelHeight)
        for y in 0..<destH {
            let sy = min(workH - 1, y * workH / destH)
            let dstY = originY + y
            if dstY < 0 || dstY >= pixelHeight { continue }
            for x in 0..<destW {
                let sx = min(workW - 1, x * workW / destW)
                let dstX = originX + x
                if dstX < 0 || dstX >= pixelWidth { continue }
                out[dstY * pixelWidth + dstX] = pixels[sy * workW + sx]
            }
        }
        return out
    }

    private static func decode(_ data: Data) -> CGImage? {
        guard let src = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(src, 0, nil)
    }

    private static func grayscale(_ image: CGImage, width: Int, height: Int) -> [UInt8] {
        guard let ctx = CGContext(
            data: nil, width: width, height: height,
            bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceGray(),
            bitmapInfo: CGImageAlphaInfo.none.rawValue
        ) else { return [UInt8](repeating: 255, count: width * height) }
        ctx.setFillColor(gray: 1, alpha: 1)
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        ctx.interpolationQuality = .none
        ctx.translateBy(x: 0, y: CGFloat(height))
        ctx.scaleBy(x: 1, y: -1)
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        guard let raw = ctx.data else { return [UInt8](repeating: 255, count: width * height) }
        let p = raw.assumingMemoryBound(to: UInt8.self)
        let bpr = ctx.bytesPerRow
        var out = [UInt8](repeating: 255, count: width * height)
        for y in 0..<height {
            for x in 0..<width {
                out[y * width + x] = p[y * bpr + x]
            }
        }
        return out
    }

    private static func inkBounds(_ pixels: [UInt8], width: Int, height: Int) -> (Int, Int, Int, Int)? {
        var minX = width
        var minY = height
        var maxX = -1
        var maxY = -1
        for y in 0..<height {
            for x in 0..<width where pixels[y * width + x] < 250 {
                if x < minX { minX = x }
                if y < minY { minY = y }
                if x > maxX { maxX = x }
                if y > maxY { maxY = y }
            }
        }
        guard maxX >= minX, maxY >= minY else { return nil }
        minX = max(0, minX - 2)
        minY = max(0, minY - 2)
        maxX = min(width - 1, maxX + 2)
        maxY = min(height - 1, maxY + 2)
        return (minX, minY, maxX, maxY)
    }

    private static func crop(_ pixels: [UInt8], width: Int, box: (Int, Int, Int, Int)) -> (pixels: [UInt8], width: Int, height: Int) {
        let cw = box.2 - box.0 + 1
        let ch = box.3 - box.1 + 1
        var out = [UInt8](repeating: 255, count: cw * ch)
        for y in 0..<ch {
            for x in 0..<cw {
                out[y * cw + x] = pixels[(box.1 + y) * width + (box.0 + x)]
            }
        }
        return (out, cw, ch)
    }

    /// PDFRaster ile aynı görsel yön: 90 sola, 270 sağa. Satır 0 üsttedir.
    private static func rotate(_ pixels: [UInt8], width: Int, height: Int, clockwise: Int) -> (pixels: [UInt8], width: Int, height: Int) {
        switch clockwise {
        case 90:
            var out = [UInt8](repeating: 255, count: width * height)
            for y in 0..<height {
                for x in 0..<width {
                    let nx = y
                    let ny = width - 1 - x
                    out[ny * height + nx] = pixels[y * width + x]
                }
            }
            return (out, height, width)
        case 270:
            var out = [UInt8](repeating: 255, count: width * height)
            for y in 0..<height {
                for x in 0..<width {
                    let nx = height - 1 - y
                    let ny = x
                    out[ny * height + nx] = pixels[y * width + x]
                }
            }
            return (out, height, width)
        case 180:
            var out = [UInt8](repeating: 255, count: width * height)
            for y in 0..<height {
                for x in 0..<width {
                    out[(height - 1 - y) * width + (width - 1 - x)] = pixels[y * width + x]
                }
            }
            return (out, width, height)
        default:
            return (pixels, width, height)
        }
    }
}
