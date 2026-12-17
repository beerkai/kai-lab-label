import XCTest
import CoreGraphics
import LabelCore
import LabelRender

final class PDFRenderTests: XCTestCase {
    func testCargoPageIsPrinterDots() {
        XCTAssertEqual(Units.dots(100, dpi: 203), 799)
        XCTAssertEqual(Units.dots(150, dpi: 203), 1199)
        let doc = LabelDocument.cargoTemplate(.shipping100x150)
        XCTAssertEqual(doc.widthDots, 799)
        XCTAssertEqual(doc.heightDots, 1199)
        let square = LabelDocument.cargoTemplate(.shipping100x100)
        XCTAssertEqual(square.widthDots, 799)
        XCTAssertEqual(square.heightDots, 799)
    }

    /// İnce dolu dikdörtgen 203 dpi'de 1–2 dot kalır. 72 dpi'den büyütülseydi yaklaşık 3 dot olurdu.
    func testThinVectorLineStaysOneOrTwoDots() throws {
        let widthPt = 100.0 * 72.0 / 25.4
        let heightPt = 150.0 * 72.0 / 25.4
        let x = 200.0 * widthPt / 799.0
        let w = widthPt / 799.0
        let stream = String(format: "0 g %.6f 0 %.6f %.6f re f", x, w, heightPt)
        let pdf = PDFBuilder.make([PDFBuiltPage(width: widthPt, height: heightPt, stream: stream)])
        var doc = LabelDocument(name: "Kargo", widthMM: 100, heightMM: 150, dpi: 203)
        doc.elements = [
            LabelElement(
                name: "PDF",
                frame: MMRect(x: 0, y: 0, width: 100, height: 150),
                content: .image(ImageContent.imported(pdf))
            )
        ]
        XCTAssertEqual(doc.elements[0].content.imageTone, .threshold)
        let out = try LabelRenderer().render(doc, context: TemplateContext())
        XCTAssertEqual(out.mono.width, 799)
        XCTAssertEqual(out.mono.height, 1199)
        let run = try XCTUnwrap(verticalRun(out.mono))
        XCTAssertGreaterThanOrEqual(run.width, 1)
        XCTAssertLessThanOrEqual(run.width, 2, "çizgi 72 dpi'den büyütülmüş gibi yayılıyor")
        XCTAssertGreaterThan(run.x, 180)
        XCTAssertLessThan(run.x, 220)
    }

    func testPDFDefaultToneIsThresholdNotDither() throws {
        let pdf = PDFBuilder.make([
            PDFBuiltPage(width: 120, height: 120, stream: "0.82 g 10 10 100 100 re f")
        ])
        let threshold = try render(pdf, tone: ImageContent.imported(pdf).tone, size: 40)
        XCTAssertEqual(ImageContent.imported(pdf).tone, .threshold)
        XCTAssertEqual(interiorBlack(threshold), 0)

        let dithered = try render(pdf, tone: .dither, size: 40)
        XCTAssertGreaterThan(interiorBlack(dithered), 8)
    }

    func testCropBoxAndRotation() {
        let pdf = PDFBuilder.make([
            PDFBuiltPage(
                width: 500,
                height: 700,
                crop: CGRect(x: 50, y: 50, width: 200, height: 400),
                stream: "0 g 0 0 500 700 re f"
            ),
            PDFBuiltPage(width: 200, height: 400, rotate: 90, stream: "0 g 0 0 200 400 re f")
        ])
        let cropped = PDFPages.info(pdf, page: 0)
        XCTAssertEqual(cropped?.pageCount, 2)
        XCTAssertEqual(cropped?.displayWidthPt ?? 0, 200, accuracy: 0.2)
        XCTAssertEqual(cropped?.displayHeightPt ?? 0, 400, accuracy: 0.2)
        let turned = PDFPages.info(pdf, page: 1)
        XCTAssertEqual(turned?.displayWidthPt ?? 0, 400, accuracy: 0.2)
        XCTAssertEqual(turned?.displayHeightPt ?? 0, 200, accuracy: 0.2)
    }

    func testTopOfPageStaysAtTop() throws {
        let pdf = PDFBuilder.make([
            PDFBuiltPage(width: 200, height: 200, stream: "0 g 0 180 200 20 re f")
        ])
        let gray = try XCTUnwrap(PDFRaster.luminance(
            data: pdf, pageIndex: 0, pixelWidth: 200, pixelHeight: 200,
            quarterTurn: false, cropToContent: false
        ))
        XCTAssertLessThan(gray[5 * 200 + 100], 40)
        XCTAssertGreaterThan(gray[190 * 200 + 100], 200)
    }

    func testQuarterTurnFitsLandscapePage() throws {
        let pdf = PDFBuilder.make([
            PDFBuiltPage(width: 400, height: 200, stream: "0 g 0 0 400 200 re f")
        ])
        let plain = try XCTUnwrap(PDFRaster.luminance(
            data: pdf, pageIndex: 0, pixelWidth: 100, pixelHeight: 200,
            quarterTurn: false, cropToContent: false
        ))
        let turned = try XCTUnwrap(PDFRaster.luminance(
            data: pdf, pageIndex: 0, pixelWidth: 100, pixelHeight: 200,
            quarterTurn: true, cropToContent: false
        ))
        XCTAssertLessThan(blackFraction(plain), 0.4)
        XCTAssertGreaterThan(blackFraction(turned), 0.9)
    }

    func testCropToContentTrimsWhitespace() throws {
        let pdf = PDFBuilder.make([
            PDFBuiltPage(width: 400, height: 600, stream: "0 g 150 250 100 100 re f")
        ])
        let full = try XCTUnwrap(PDFRaster.luminance(
            data: pdf, pageIndex: 0, pixelWidth: 200, pixelHeight: 200,
            quarterTurn: false, cropToContent: false
        ))
        let cropped = try XCTUnwrap(PDFRaster.luminance(
            data: pdf, pageIndex: 0, pixelWidth: 200, pixelHeight: 200,
            quarterTurn: false, cropToContent: true
        ))
        XCTAssertLessThan(blackFraction(full), 0.15)
        XCTAssertGreaterThan(blackFraction(cropped), 0.7)
    }

    func testSelectedPageRenders() throws {
        let pdf = PDFBuilder.make([
            PDFBuiltPage(width: 80, height: 80, stream: ""),
            PDFBuiltPage(width: 80, height: 80, stream: "0 g 0 0 80 80 re f")
        ])
        let first = try XCTUnwrap(PDFRaster.luminance(
            data: pdf, pageIndex: 0, pixelWidth: 40, pixelHeight: 40,
            quarterTurn: false, cropToContent: false
        ))
        let second = try XCTUnwrap(PDFRaster.luminance(
            data: pdf, pageIndex: 1, pixelWidth: 40, pixelHeight: 40,
            quarterTurn: false, cropToContent: false
        ))
        XCTAssertEqual(blackFraction(first), 0, accuracy: 0.001)
        XCTAssertGreaterThan(blackFraction(second), 0.9)
    }

    private func render(_ pdf: Data, tone: ImageTone, size: Double) throws -> MonoBitmap {
        var image = ImageContent.imported(pdf)
        image.tone = tone
        var doc = LabelDocument(name: "PDF", widthMM: size, heightMM: size, dpi: 203)
        doc.elements = [
            LabelElement(name: "PDF", frame: MMRect(x: 0, y: 0, width: size, height: size), content: .image(image))
        ]
        return try LabelRenderer().render(doc, context: TemplateContext()).mono
    }

    private func interiorBlack(_ bitmap: MonoBitmap) -> Int {
        let inset = 4
        guard bitmap.width > inset * 2, bitmap.height > inset * 2 else { return bitmap.blackPixelCount }
        var count = 0
        for y in inset..<(bitmap.height - inset) {
            for x in inset..<(bitmap.width - inset) where bitmap.isBlack(x: x, y: y) {
                count += 1
            }
        }
        return count
    }

    private func blackFraction(_ pixels: [UInt8]) -> Double {
        guard !pixels.isEmpty else { return 0 }
        let black = pixels.reduce(0) { $0 + ($1 < 128 ? 1 : 0) }
        return Double(black) / Double(pixels.count)
    }

    private func verticalRun(_ bitmap: MonoBitmap) -> (x: Int, width: Int)? {
        let y0 = bitmap.height / 4
        let y1 = max(y0 + 1, bitmap.height * 3 / 4)
        let span = y1 - y0
        var columns = [Bool](repeating: false, count: bitmap.width)
        for x in 0..<bitmap.width {
            var black = 0
            for y in y0..<y1 where bitmap.isBlack(x: x, y: y) { black += 1 }
            columns[x] = black * 2 > span
        }
        var bestX = 0
        var bestW = 0
        var runX = 0
        var runW = 0
        for (x, on) in columns.enumerated() {
            if on {
                if runW == 0 { runX = x }
                runW += 1
            } else if runW > 0 {
                if runW > bestW { bestW = runW; bestX = runX }
                runW = 0
            }
        }
        if runW > bestW { bestW = runW; bestX = runX }
        guard bestW > 0 else { return nil }
        return (bestX, bestW)
    }
}

private extension ElementContent {
    var imageTone: ImageTone? {
        if case .image(let image) = self { return image.tone }
        return nil
    }
}
