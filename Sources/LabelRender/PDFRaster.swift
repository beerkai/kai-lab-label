import Foundation
import CoreGraphics
import LabelCore

/// PDF sayfasının görünen ölçüsü. Crop box ve `/Rotate` uygulanmış hâlidir.
public struct PDFPageInfo: Equatable {
    public var pageCount: Int
    public var displayWidthPt: Double
    public var displayHeightPt: Double

    public var displayWidthMM: Double { PDFPlacement.millimeters(fromPDFPoints: displayWidthPt) }
    public var displayHeightMM: Double { PDFPlacement.millimeters(fromPDFPoints: displayHeightPt) }

    public init(pageCount: Int, displayWidthPt: Double, displayHeightPt: Double) {
        self.pageCount = pageCount
        self.displayWidthPt = displayWidthPt
        self.displayHeightPt = displayHeightPt
    }
}

public enum PDFPages {
    public static func pageCount(_ data: Data) -> Int {
        guard let doc = document(data) else { return 0 }
        return doc.numberOfPages
    }

    public static func info(_ data: Data, page index: Int = 0) -> PDFPageInfo? {
        guard let doc = document(data), doc.numberOfPages > 0 else { return nil }
        let pageIndex = min(max(0, index), doc.numberOfPages - 1)
        guard let page = doc.page(at: pageIndex + 1) else { return nil }
        let box = pageBox(page)
        let size = displayedSize(box: box.rect, rotation: page.rotationAngle)
        return PDFPageInfo(
            pageCount: doc.numberOfPages,
            displayWidthPt: size.width,
            displayHeightPt: size.height
        )
    }

    private static func document(_ data: Data) -> CGPDFDocument? {
        guard let provider = CGDataProvider(data: data as CFData) else { return nil }
        return CGPDFDocument(provider)
    }
}

/// Kırpılmış içerik kutusu. Kesirler görünen sayfaya göredir; satır 0 üsttedir.
public struct PDFContentBounds: Equatable {
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double
    public var widthMM: Double
    public var heightMM: Double

    public init(x: Double, y: Double, width: Double, height: Double, widthMM: Double, heightMM: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
        self.widthMM = widthMM
        self.heightMM = heightMM
    }

    public var sizeMM: PDFPlacement.Size { PDFPlacement.Size(width: widthMM, height: heightMM) }
}

/// PDF sayfasını hedef piksel ölçüsünde, vektörden, tek seferde çizer.
/// 72 dpi ara bitmap yoktur; ince çizgi yazıcı noktasında 1–2 dot kalır.
public enum PDFRaster {
    /// Gri, 0 = siyah, 255 = beyaz, satır 0 = üst. Uzunluk `pixelWidth * pixelHeight`.
    /// Sayfa kutuya oran korunarak ortalanır. `quarterTurn` sayfayı 90° sağa çevirir.
    /// `cropToContent` beyaz kenarı atıp kalanı aynı çözünürlükte yeniden çizer.
    public static func luminance(
        data: Data,
        pageIndex: Int,
        pixelWidth: Int,
        pixelHeight: Int,
        quarterTurn: Bool,
        cropToContent: Bool
    ) -> [UInt8]? {
        luminance(
            data: data,
            pageIndex: pageIndex,
            pixelWidth: pixelWidth,
            pixelHeight: pixelHeight,
            rotation: quarterTurn ? 90 : 0,
            cropToContent: cropToContent,
            marginPx: 0
        )
    }

    /// `rotation` ek dönüş: 90 görsel olarak sola, 270 sağa. `marginPx` her kenarda boşluk bırakır.
    public static func luminance(
        data: Data,
        pageIndex: Int,
        pixelWidth: Int,
        pixelHeight: Int,
        rotation: Int,
        cropToContent: Bool,
        marginPx: Int
    ) -> [UInt8]? {
        guard pixelWidth > 0, pixelHeight > 0,
              let provider = CGDataProvider(data: data as CFData),
              let doc = CGPDFDocument(provider),
              doc.numberOfPages > 0 else { return nil }
        let index = min(max(0, pageIndex), doc.numberOfPages - 1)
        guard let page = doc.page(at: index + 1) else { return nil }

        let box = pageBox(page)
        let extra = Int32(PDFPlacement.normalizedRotation(rotation))
        let displayed = displayedSize(box: box.rect, rotation: page.rotationAngle + extra)
        guard displayed.width > 0.5, displayed.height > 0.5 else { return nil }

        var fraction = Fraction(x: 0, y: 0, w: 1, h: 1)
        if cropToContent, let found = contentFraction(page: page, box: box.kind, displayed: displayed, extra: extra) {
            fraction = found
        }

        let content = PDFPlacement.Size(
            width: displayed.width * fraction.w,
            height: displayed.height * fraction.h
        )
        let inset = max(0, min(marginPx, min(pixelWidth, pixelHeight) / 4))
        let fitted = PDFPlacement.fit(
            source: content,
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

        let patch: [UInt8]
        if fraction.w > 0.995, fraction.h > 0.995 {
            guard let rendered = render(page: page, box: box.kind, width: destW, height: destH, extraRotate: extra) else {
                return nil
            }
            patch = rendered
        } else {
            guard let rendered = renderCrop(
                page: page, box: box.kind, fraction: fraction, extra: extra, destW: destW, destH: destH
            ) else { return nil }
            patch = rendered
        }

        var out = [UInt8](repeating: 255, count: pixelWidth * pixelHeight)
        let copyW = min(destW, pixelWidth - originX)
        let copyH = min(destH, pixelHeight - originY)
        if copyW > 0, copyH > 0, patch.count >= destW * destH {
            for y in 0..<copyH {
                let src = y * destW
                let dst = (originY + y) * pixelWidth + originX
                for x in 0..<copyW {
                    out[dst + x] = patch[src + x]
                }
            }
        }
        return out
    }

    /// Ek dönüş uygulamadan içerik kutusunu ölçer. Kargo yönü buna göre seçilir.
    public static func contentBounds(data: Data, pageIndex: Int) -> PDFContentBounds? {
        guard let provider = CGDataProvider(data: data as CFData),
              let doc = CGPDFDocument(provider),
              doc.numberOfPages > 0 else { return nil }
        let index = min(max(0, pageIndex), doc.numberOfPages - 1)
        guard let page = doc.page(at: index + 1) else { return nil }
        let box = pageBox(page)
        let displayed = displayedSize(box: box.rect, rotation: page.rotationAngle)
        guard displayed.width > 0.5, displayed.height > 0.5 else { return nil }
        let pageMM = PDFPlacement.Size(
            width: PDFPlacement.millimeters(fromPDFPoints: displayed.width),
            height: PDFPlacement.millimeters(fromPDFPoints: displayed.height)
        )
        if let found = contentFraction(page: page, box: box.kind, displayed: displayed, extra: 0) {
            return PDFContentBounds(
                x: found.x, y: found.y, width: found.w, height: found.h,
                widthMM: pageMM.width * found.w,
                heightMM: pageMM.height * found.h
            )
        }
        return PDFContentBounds(
            x: 0, y: 0, width: 1, height: 1,
            widthMM: pageMM.width, heightMM: pageMM.height
        )
    }

    private struct Fraction {
        var x: Double
        var y: Double
        var w: Double
        var h: Double
    }

    /// İçerik bölgesi hedef piksel ölçüsünde kalsın diye tam sayfayı o çözünürlükte çizer, sonra keser.
    /// Üst sınır 4096 px'tir; daha büyük sayfa aşağı örneklenir, 72 dpi'den büyütülmez.
    private static func renderCrop(
        page: CGPDFPage,
        box: CGPDFBox,
        fraction: Fraction,
        extra: Int32,
        destW: Int,
        destH: Int
    ) -> [UInt8]? {
        let fullW = max(destW, Int((Double(destW) / max(fraction.w, 0.001)).rounded()))
        let fullH = max(destH, Int((Double(destH) / max(fraction.h, 0.001)).rounded()))
        let cap = 4096.0
        let scale = min(1, cap / Double(max(fullW, fullH)))
        let renderW = max(1, Int((Double(fullW) * scale).rounded()))
        let renderH = max(1, Int((Double(fullH) * scale).rounded()))
        guard let full = render(page: page, box: box, width: renderW, height: renderH, extraRotate: extra) else {
            return nil
        }
        var x0 = Int((fraction.x * Double(renderW)).rounded(.down))
        var y0 = Int((fraction.y * Double(renderH)).rounded(.down))
        var cw = max(1, Int((fraction.w * Double(renderW)).rounded()))
        var ch = max(1, Int((fraction.h * Double(renderH)).rounded()))
        if x0 < 0 { x0 = 0 }
        if y0 < 0 { y0 = 0 }
        if x0 >= renderW { x0 = renderW - 1 }
        if y0 >= renderH { y0 = renderH - 1 }
        if x0 + cw > renderW { cw = renderW - x0 }
        if y0 + ch > renderH { ch = renderH - y0 }

        var patch = [UInt8](repeating: 255, count: destW * destH)
        for y in 0..<destH {
            let sy = min(ch - 1, y * ch / destH)
            for x in 0..<destW {
                let sx = min(cw - 1, x * cw / destW)
                patch[y * destW + x] = full[(y0 + sy) * renderW + (x0 + sx)]
            }
        }
        return patch
    }

    private static func contentFraction(
        page: CGPDFPage,
        box: CGPDFBox,
        displayed: (width: Double, height: Double),
        extra: Int32
    ) -> Fraction? {
        let longSide = 1024
        let aspect = displayed.width / displayed.height
        let aw: Int
        let ah: Int
        if aspect >= 1 {
            aw = longSide
            ah = max(1, Int((Double(longSide) / aspect).rounded()))
        } else {
            ah = longSide
            aw = max(1, Int((Double(longSide) * aspect).rounded()))
        }
        guard let pixels = render(page: page, box: box, width: aw, height: ah, extraRotate: extra) else { return nil }
        var minX = aw
        var minY = ah
        var maxX = -1
        var maxY = -1
        for y in 0..<ah {
            for x in 0..<aw where pixels[y * aw + x] < 250 {
                if x < minX { minX = x }
                if y < minY { minY = y }
                if x > maxX { maxX = x }
                if y > maxY { maxY = y }
            }
        }
        guard maxX >= minX, maxY >= minY else { return nil }
        minX = max(0, minX - 2)
        minY = max(0, minY - 2)
        maxX = min(aw - 1, maxX + 2)
        maxY = min(ah - 1, maxY + 2)
        let fraction = Fraction(
            x: Double(minX) / Double(aw),
            y: Double(minY) / Double(ah),
            w: Double(maxX - minX + 1) / Double(aw),
            h: Double(maxY - minY + 1) / Double(ah)
        )
        if fraction.w > 0.995, fraction.h > 0.995 { return nil }
        if fraction.w < 0.005 || fraction.h < 0.005 { return nil }
        return fraction
    }

    /// Sayfayı tam olarak `width`×`height` piksele çizer. Ara ölçek yok.
    private static func render(page: CGPDFPage, box: CGPDFBox, width: Int, height: Int, extraRotate: Int32) -> [UInt8]? {
        guard width > 0, height > 0 else { return nil }
        guard let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceGray(),
            bitmapInfo: CGImageAlphaInfo.none.rawValue
        ) else { return nil }
        ctx.setAllowsAntialiasing(false)
        ctx.setShouldAntialias(false)
        ctx.setShouldSmoothFonts(false)
        ctx.interpolationQuality = .none
        ctx.setFillColor(gray: 1, alpha: 1)
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let rect = page.getBoxRect(box)
        guard rect.width > 0.5, rect.height > 0.5 else { return nil }
        let angle = normalizedAngle(page.rotationAngle + extraRotate)
        ctx.saveGState()
        // Bağlamın orijini sol alt, y yukarı. Bu bitmap'te bellek satır 0 sayfanın üstüne denk gelir.
        switch angle {
        case 90:
            ctx.translateBy(x: CGFloat(width), y: 0)
            ctx.rotate(by: .pi / 2)
            ctx.scaleBy(x: CGFloat(width) / rect.height, y: CGFloat(height) / rect.width)
        case 180:
            ctx.translateBy(x: CGFloat(width), y: CGFloat(height))
            ctx.rotate(by: .pi)
            ctx.scaleBy(x: CGFloat(width) / rect.width, y: CGFloat(height) / rect.height)
        case 270:
            ctx.translateBy(x: 0, y: CGFloat(height))
            ctx.rotate(by: -.pi / 2)
            ctx.scaleBy(x: CGFloat(width) / rect.height, y: CGFloat(height) / rect.width)
        default:
            ctx.scaleBy(x: CGFloat(width) / rect.width, y: CGFloat(height) / rect.height)
        }
        ctx.translateBy(x: -rect.minX, y: -rect.minY)
        ctx.drawPDFPage(page)
        ctx.restoreGState()
        guard let raw = ctx.data else { return nil }
        let bytesPerRow = ctx.bytesPerRow
        let source = raw.assumingMemoryBound(to: UInt8.self)
        var out = [UInt8](repeating: 255, count: width * height)
        for y in 0..<height {
            let row = y * bytesPerRow
            for x in 0..<width {
                out[y * width + x] = source[row + x]
            }
        }
        return out
    }
}

private func normalizedAngle(_ value: Int32) -> Int {
    ((Int(value) % 360) + 360) % 360
}

private struct PageBox {
    var kind: CGPDFBox
    var rect: CGRect
}

private func pageBox(_ page: CGPDFPage) -> PageBox {
    let crop = page.getBoxRect(.cropBox)
    if crop.width >= 1, crop.height >= 1 {
        return PageBox(kind: .cropBox, rect: crop)
    }
    return PageBox(kind: .mediaBox, rect: page.getBoxRect(.mediaBox))
}

private func displayedSize(box: CGRect, rotation: Int32) -> (width: Double, height: Double) {
    let turns = ((Int(rotation) % 360) + 360) % 360
    let swap = turns == 90 || turns == 270
    let width = swap ? Double(box.height) : Double(box.width)
    let height = swap ? Double(box.width) : Double(box.height)
    return (width, height)
}
