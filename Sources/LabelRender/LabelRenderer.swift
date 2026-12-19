import Foundation
import CoreGraphics
import CoreText
import CoreImage
import CoreImage.CIFilterBuiltins
import ImageIO
import LabelCore

public enum RenderError: LocalizedError {
    case contextFailed
    case invalidBarcode(String, BarcodeSymbology)
    case barcodeFailed(String)
    case imageDecodeFailed(String)

    public var errorDescription: String? {
        switch self {
        case .contextFailed: return "Çizim alanı oluşturulamadı."
        case .invalidBarcode(let v, let s):
            switch s {
            case .ean13: return "EAN-13 için 12 veya 13 rakam gerekli (geçerli kontrol hanesiyle): \"\(v)\""
            case .code128: return "Code128 yalnızca ASCII karakter kabul eder: \"\(v)\""
            }
        case .barcodeFailed(let v): return "Kod üretilemedi: \"\(v)\""
        case .imageDecodeFailed(let n): return "Görsel okunamadı: \(n)"
        }
    }
}

public struct RenderOutput {
    /// Kenar yumuşatmalı gri önizleme
    public let gray: CGImage
    /// Yazıcıya gidecek 1-bit görüntü
    public let mono: MonoBitmap
    /// `mono`nun ekranda gösterilebilir hali
    public let monoImage: CGImage
    /// Çizilemeyen öğeler (etiketin geri kalanı yine çizilir)
    public let warnings: [String]
}

/// Etiketi yazıcının gerçek çözünürlüğünde (dot) çizer.
/// Koordinat sistemi: sol üst (0,0), y aşağı doğru artar — belge modeliyle aynı.
public final class LabelRenderer {
    private let ciContext = CIContext(options: [.useSoftwareRenderer: false])

    public init() {}

    public func render(_ doc: LabelDocument, context tctx: TemplateContext, pdfPage: Int? = nil) throws -> RenderOutput {
        let w = max(1, doc.widthDots)
        let h = max(1, doc.heightDots)

        guard let ctx = CGContext(
            data: nil, width: w, height: h,
            bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceGray(),
            bitmapInfo: CGImageAlphaInfo.none.rawValue
        ) else { throw RenderError.contextFailed }

        ctx.setFillColor(gray: 1, alpha: 1)
        ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))

        // y ekseni aşağı: (0,0) sol üst
        ctx.translateBy(x: 0, y: CGFloat(h))
        ctx.scaleBy(x: 1, y: -1)

        var warnings: [String] = []
        for el in doc.elements {
            do {
                try draw(el, doc: doc, ctx: ctx, tctx: tctx, pdfPage: pdfPage)
            } catch {
                warnings.append("\(el.name): \(error.localizedDescription)")
            }
        }

        guard let gray = ctx.makeImage(), let raw = ctx.data else { throw RenderError.contextFailed }
        let bpr = ctx.bytesPerRow
        let buffer = Array(UnsafeBufferPointer(start: raw.assumingMemoryBound(to: UInt8.self), count: bpr * h))
        let threshold = UInt8(min(max(doc.printSettings.threshold, 1), 255))
        let mono = MonoBitmap(width: w, height: h, gray: buffer, bytesPerRow: bpr, threshold: threshold)
        guard let monoImage = mono.makeCGImage() else { throw RenderError.contextFailed }

        return RenderOutput(gray: gray, mono: mono, monoImage: monoImage, warnings: warnings)
    }

    // MARK: - Öğeler

    private func draw(_ el: LabelElement, doc: LabelDocument, ctx: CGContext, tctx: TemplateContext, pdfPage: Int?) throws {
        if el.isHidden { return }
        let dpi = doc.dpi
        let r = CGRect(
            x: d(el.frame.x, dpi), y: d(el.frame.y, dpi),
            width: d(el.frame.width, dpi), height: d(el.frame.height, dpi)
        )

        ctx.saveGState()
        defer { ctx.restoreGState() }

        if el.rotation != .r0 {
            ctx.translateBy(x: r.midX, y: r.midY)
            ctx.rotate(by: CGFloat(el.rotation.rawValue) * .pi / 180)
            ctx.translateBy(x: -r.midX, y: -r.midY)
        }

        ctx.setFillColor(gray: 0, alpha: 1)
        ctx.setStrokeColor(gray: 0, alpha: 1)

        switch el.content {
        case .text(let t):
            drawText(TemplateEngine.resolve(t.text, tctx), style: t, in: r, dpi: dpi, ctx: ctx)

        case .barcode(let b):
            try drawBarcode(b, value: TemplateEngine.resolve(b.value, tctx), in: r, dpi: dpi, ctx: ctx)

        case .qr(let q):
            try drawQR(q, value: TemplateEngine.resolve(q.value, tctx), in: r, ctx: ctx)

        case .image(let img):
            try drawImage(img, name: el.name, in: r, ctx: ctx, pdfPage: pdfPage, dpi: dpi)

        case .line(let l):
            let t = max(1, d(l.thicknessMM, dpi))
            if r.width >= r.height {
                ctx.fill(CGRect(x: r.minX, y: (r.midY - t / 2).rounded(), width: r.width, height: t))
            } else {
                ctx.fill(CGRect(x: (r.midX - t / 2).rounded(), y: r.minY, width: t, height: r.height))
            }

        case .rect(let rc):
            drawShape(rc, in: r, dpi: dpi, ctx: ctx)
        }
    }

    private func drawShape(_ rc: RectContent, in r: CGRect, dpi: Int, ctx: CGContext) {
        let strokeOnly = rc.style == .frame || !rc.filled
        let t = max(1, d(rc.thicknessMM, dpi))
        let rect = strokeOnly ? r.insetBy(dx: t / 2, dy: t / 2) : r
        let radius = min(CGFloat(Units.dots(rc.cornerRadiusMM, dpi: dpi)), min(rect.width, rect.height) / 2)
        let path = CGPath(roundedRect: rect, cornerWidth: max(0, radius), cornerHeight: max(0, radius), transform: nil)
        ctx.addPath(path)
        if strokeOnly {
            ctx.setLineWidth(t)
            ctx.strokePath()
        } else {
            ctx.fillPath()
        }
    }

    private func drawText(_ text: String, style t: TextContent, in r: CGRect, dpi: Int, ctx: CGContext) {
        let fitted = TextFit.pointSize(
            base: t.sizePt,
            minimum: t.minSizePt,
            shrink: t.shrinkToFit,
            box: TextFit.Box(width: Double(r.width), height: Double(r.height))
        ) { pt in
            let size = measureText(text, style: t, pointSize: pt, wrapWidth: r.width, dpi: dpi)
            return TextFit.Box(width: size.width, height: size.height)
        }
        let size = CGFloat(Units.dots(pt: fitted, dpi: dpi))
        var font = CTFontCreateWithName(t.fontName as CFString, size, nil)
        if t.bold, let bold = CTFontCreateCopyWithSymbolicTraits(font, size, nil, .traitBold, .traitBold) {
            font = bold
        }

        // CoreText y-yukarı ister: kutu içinde yerel olarak tekrar çevir.
        // Kırpma kutu kadardır. Kaydırma kapalıyken çerçeveyi kutudan genişletmek
        // orta/sağ hizayı bu kırpmanın dışına taşırır; ofset kutunun içinde kalır.
        ctx.saveGState()
        ctx.translateBy(x: r.minX, y: r.maxY)
        ctx.scaleBy(x: 1, y: -1)
        ctx.textMatrix = .identity
        ctx.clip(to: CGRect(origin: .zero, size: r.size))

        let frameRect: CGRect
        let alignment: CTTextAlignment
        if t.wraps {
            frameRect = CGRect(origin: .zero, size: CGSize(width: max(1, r.width), height: max(1, r.height)))
            alignment = ctAlignment(t.alignment)
        } else {
            let natural = measureText(text, style: t, pointSize: fitted, wrapWidth: r.width, dpi: dpi)
            let lineWidth = natural.width.isFinite ? natural.width : 0
            let x = TextLayout.originX(
                alignment: t.alignment,
                boxWidth: Double(r.width),
                lineWidth: Double(lineWidth)
            )
            frameRect = CGRect(x: x, y: 0, width: max(1, lineWidth + 2), height: max(1, r.height))
            alignment = .left
        }
        drawFrame(text, font: font, alignment: alignment, wraps: t.wraps, in: frameRect, ctx: ctx)
        ctx.restoreGState()
    }

    private func ctAlignment(_ alignment: LabelTextAlignment) -> CTTextAlignment {
        switch alignment {
        case .left: return .left
        case .center: return .center
        case .right: return .right
        }
    }

    private func drawFrame(_ text: String, font: CTFont, alignment: CTTextAlignment, wraps: Bool, in frameRect: CGRect, ctx: CGContext) {
        var align = alignment
        var lineBreak: CTLineBreakMode = wraps ? .byWordWrapping : .byClipping
        let paragraph: CTParagraphStyle = withUnsafePointer(to: &align) { alignPtr in
            withUnsafePointer(to: &lineBreak) { breakPtr in
                let settings = [
                    CTParagraphStyleSetting(
                        spec: .alignment,
                        valueSize: MemoryLayout<CTTextAlignment>.size,
                        value: alignPtr
                    ),
                    CTParagraphStyleSetting(
                        spec: .lineBreakMode,
                        valueSize: MemoryLayout<CTLineBreakMode>.size,
                        value: breakPtr
                    )
                ]
                return settings.withUnsafeBufferPointer { buffer in
                    CTParagraphStyleCreate(buffer.baseAddress, buffer.count)
                }
            }
        }
        let attrs: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTParagraphStyleAttributeName as String): paragraph,
            NSAttributedString.Key(kCTForegroundColorFromContextAttributeName as String): true
        ]
        let str = NSAttributedString(string: text, attributes: attrs)
        let framesetter = CTFramesetterCreateWithAttributedString(str as CFAttributedString)
        let path = CGPath(rect: frameRect, transform: nil)
        let frame = CTFramesetterCreateFrame(framesetter, CFRange(location: 0, length: 0), path, nil)
        CTFrameDraw(frame, ctx)
    }

    private func measureText(_ text: String, style t: TextContent, pointSize: Double, wrapWidth: CGFloat, dpi: Int) -> CGSize {
        let size = CGFloat(Units.dots(pt: pointSize, dpi: dpi))
        var font = CTFontCreateWithName(t.fontName as CFString, max(1, size), nil)
        if t.bold, let bold = CTFontCreateCopyWithSymbolicTraits(font, size, nil, .traitBold, .traitBold) {
            font = bold
        }
        let attrs: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): font
        ]
        let str = NSAttributedString(string: text.isEmpty ? " " : text, attributes: attrs)
        let framesetter = CTFramesetterCreateWithAttributedString(str as CFAttributedString)
        var fit = CFRange()
        let width = t.wraps ? max(1, wrapWidth) : CGFloat.greatestFiniteMagnitude
        return CTFramesetterSuggestFrameSizeWithConstraints(
            framesetter,
            CFRange(location: 0, length: 0),
            nil,
            CGSize(width: width, height: CGFloat.greatestFiniteMagnitude),
            &fit
        )
    }

    private func drawBarcode(_ b: BarcodeContent, value: String, in r: CGRect, dpi: Int, ctx: CGContext) throws {
        let modules: [Bool]
        switch b.symbology {
        case .ean13:
            guard let m = EAN13.modules(value) else { throw RenderError.invalidBarcode(value, .ean13) }
            modules = m
        case .code128:
            guard let m = Code128.modules(value) else { throw RenderError.invalidBarcode(value, .code128) }
            modules = m
        }
        guard !modules.isEmpty else { throw RenderError.barcodeFailed(value) }

        // Modül genişliği tam sayı dot olmalı → keskin çubuklar
        let mw = BarcodeLayout.moduleWidth(requested: b.moduleDots, boxDots: Int(r.width), moduleCount: modules.count)
        let totalW = CGFloat(mw * modules.count)
        let textH: CGFloat = b.showText ? (CGFloat(Units.dots(pt: b.textSizePt, dpi: dpi)) * 1.25).rounded() : 0
        let barH = max(1, r.height - textH)
        let x0 = (r.minX + max(0, (r.width - totalW) / 2)).rounded(.down)

        for (i, on) in modules.enumerated() where on {
            ctx.fill(CGRect(x: x0 + CGFloat(i * mw), y: r.minY, width: CGFloat(mw), height: barH))
        }

        if b.showText {
            var display = value
            if b.symbology == .ean13, let digits = EAN13.normalize(value) {
                display = digits.map(String.init).joined()
            }
            drawText(
                display,
                style: TextContent(text: display, sizePt: b.textSizePt, alignment: .center),
                in: CGRect(x: r.minX, y: r.minY + barH, width: r.width, height: textH),
                dpi: dpi, ctx: ctx
            )
        }
    }

    private func drawQR(_ q: QRContent, value: String, in r: CGRect, ctx: CGContext) throws {
        let f = CIFilter.qrCodeGenerator()
        f.message = Data(value.utf8)
        f.correctionLevel = q.correction.rawValue
        guard let out = f.outputImage,
              let cg = ciContext.createCGImage(out, from: out.extent) else { throw RenderError.barcodeFailed(value) }

        let grid = try readGrid(cg) // satır 0 = üst
        let n = grid.count
        guard n > 0, let row = grid.first, !row.isEmpty else { throw RenderError.barcodeFailed(value) }
        let md = BarcodeLayout.moduleWidth(requested: q.moduleDots, boxDots: Int(min(r.width, r.height)), moduleCount: n)

        for (y, row) in grid.enumerated() {
            for (x, on) in row.enumerated() where on {
                ctx.fill(CGRect(x: r.minX + CGFloat(x * md), y: r.minY + CGFloat(y * md), width: CGFloat(md), height: CGFloat(md)))
            }
        }
    }

    private func drawImage(_ img: ImageContent, name: String, in r: CGRect, ctx: CGContext, pdfPage: Int?, dpi: Int) throws {
        let pixelsWide = max(1, Int(r.width.rounded()))
        let pixelsHigh = max(1, Int(r.height.rounded()))
        let marginPx = img.fitMarginMM > 0 ? max(0, Units.dots(img.fitMarginMM, dpi: dpi)) : 0
        let rotation = img.effectivePDFRotation
        let gray: [UInt8]
        if ImageKind.isPDF(img.data) {
            // Sayfa, öğenin yazıcı noktası ölçüsünde vektörden çizilir. 72 dpi ara görüntü yok.
            guard let raster = PDFRaster.luminance(
                data: img.data,
                pageIndex: pdfPage ?? img.pageIndex,
                pixelWidth: pixelsWide,
                pixelHeight: pixelsHigh,
                rotation: rotation,
                cropToContent: img.cropToContent,
                marginPx: marginPx
            ) else { throw RenderError.imageDecodeFailed(name) }
            gray = raster
        } else if ImageKind.isSVG(img.data), let svg = String(data: img.data, encoding: .utf8),
           let raster = SVGRaster.luminance(svg: svg, width: pixelsWide, height: pixelsHigh) {
            gray = raster
        } else if img.cropToContent || rotation != 0 || marginPx > 0,
                  let raster = ImageRaster.luminance(
                    data: img.data,
                    pixelWidth: pixelsWide,
                    pixelHeight: pixelsHigh,
                    rotation: rotation,
                    cropToContent: img.cropToContent,
                    marginPx: marginPx
                  ) {
            gray = raster
        } else if let cg = decodeBitmap(img.data, name: name) {
            gray = grayscale(cg, width: pixelsWide, height: pixelsHigh)
        } else {
            throw RenderError.imageDecodeFailed(name)
        }
        let level = UInt8(min(max(img.threshold, 1), 255))
        let bits: [UInt8]
        switch img.tone {
        case .threshold:
            bits = GrayTone.threshold(gray, level: level)
        case .dither:
            bits = GrayTone.floydSteinberg(gray, width: pixelsWide, height: pixelsHigh, level: level)
        }
        guard let mono = grayCGImage(bits, width: pixelsWide, height: pixelsHigh) else {
            throw RenderError.imageDecodeFailed(name)
        }
        ctx.saveGState()
        ctx.interpolationQuality = .none
        ctx.translateBy(x: r.minX, y: r.maxY)
        ctx.scaleBy(x: 1, y: -1)
        ctx.draw(mono, in: CGRect(origin: .zero, size: r.size))
        ctx.restoreGState()
    }

    private func decodeBitmap(_ data: Data, name: String) -> CGImage? {
        guard let src = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(src, 0, nil)
    }

    private func grayscale(_ image: CGImage, width: Int, height: Int) -> [UInt8] {
        guard let c = CGContext(
            data: nil, width: width, height: height,
            bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceGray(),
            bitmapInfo: CGImageAlphaInfo.none.rawValue
        ) else { return [UInt8](repeating: 255, count: width * height) }
        c.setFillColor(gray: 1, alpha: 1)
        c.fill(CGRect(x: 0, y: 0, width: width, height: height))
        c.interpolationQuality = .none
        c.translateBy(x: 0, y: CGFloat(height))
        c.scaleBy(x: 1, y: -1)
        c.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        guard let raw = c.data else { return [UInt8](repeating: 255, count: width * height) }
        let p = raw.assumingMemoryBound(to: UInt8.self)
        let bpr = c.bytesPerRow
        var out = [UInt8](repeating: 255, count: width * height)
        for y in 0..<height {
            for x in 0..<width {
                out[y * width + x] = p[y * bpr + x]
            }
        }
        return out
    }

    private func grayCGImage(_ pixels: [UInt8], width: Int, height: Int) -> CGImage? {
        let data = Data(pixels)
        guard let provider = CGDataProvider(data: data as CFData) else { return nil }
        return CGImage(
            width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: width,
            space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue),
            provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent
        )
    }

    /// CGImage → [[Bool]] (true = koyu). Satır 0 = görüntünün üstü.
    private func readGrid(_ img: CGImage) throws -> [[Bool]] {
        let w = img.width, h = img.height
        guard let c = CGContext(
            data: nil, width: w, height: h,
            bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceGray(),
            bitmapInfo: CGImageAlphaInfo.none.rawValue
        ) else { throw RenderError.contextFailed }
        c.interpolationQuality = .none
        c.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
        guard let raw = c.data else { throw RenderError.contextFailed }
        let p = raw.assumingMemoryBound(to: UInt8.self)
        let bpr = c.bytesPerRow
        return (0..<h).map { y in (0..<w).map { x in p[y * bpr + x] < 128 } }
    }

    private func d(_ mm: Double, _ dpi: Int) -> CGFloat {
        CGFloat(Units.dots(mm, dpi: dpi))
    }
}

public extension MonoBitmap {
    /// Ekranda göstermek için 8-bit gri CGImage.
    func makeCGImage() -> CGImage? {
        var gray = [UInt8](repeating: 255, count: width * height)
        for y in 0..<height {
            for x in 0..<width where isBlack(x: x, y: y) {
                gray[y * width + x] = 0
            }
        }
        guard let provider = CGDataProvider(data: Data(gray) as CFData) else { return nil }
        return CGImage(
            width: width, height: height,
            bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: width,
            space: CGColorSpaceCreateDeviceGray(),
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue),
            provider: provider, decode: nil,
            shouldInterpolate: false, intent: .defaultIntent
        )
    }
}
