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
        XCTAssertEqual(Units.dots(140, dpi: 203), 1119)
        let drop = CargoConverter.emptyDocument()
        XCTAssertEqual(drop.widthDots, 799)
        XCTAssertEqual(drop.heightDots, 1119)
        XCTAssertEqual(drop.printSettings.media, .directThermal)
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

    func testCounterClockwisePutsTopEdgeOnTheLeft() throws {
        let pdf = PDFBuilder.make([
            PDFBuiltPage(width: 400, height: 200, stream: "0 g 0 180 400 20 re f")
        ])
        let ccw = try XCTUnwrap(PDFRaster.luminance(
            data: pdf, pageIndex: 0, pixelWidth: 100, pixelHeight: 200,
            rotation: 90, cropToContent: false, marginPx: 0
        ))
        let cw = try XCTUnwrap(PDFRaster.luminance(
            data: pdf, pageIndex: 0, pixelWidth: 100, pixelHeight: 200,
            rotation: 270, cropToContent: false, marginPx: 0
        ))
        XCTAssertLessThan(ccw[100 * 100 + 8], 40, "90° sola: üst kenar sola gelir")
        XCTAssertGreaterThan(ccw[100 * 100 + 90], 200)
        XCTAssertLessThan(cw[100 * 100 + 90], 40, "90° sağa: üst kenar sağa gelir")
        XCTAssertGreaterThan(cw[100 * 100 + 8], 200)
    }

    func testLabelZoomSquareCropsRotatesAndFitsHundredByHundredFifty() throws {
        let pdf = PDFBuilder.labelZoomSquareSample()
        let info = try XCTUnwrap(PDFPages.info(pdf))
        XCTAssertEqual(info.displayWidthPt, 283.744, accuracy: 0.05)
        XCTAssertEqual(info.displayHeightPt, 283.744, accuracy: 0.05)

        let bounds = try XCTUnwrap(PDFRaster.contentBounds(data: pdf, pageIndex: 0))
        XCTAssertGreaterThan(bounds.widthMM, bounds.heightMM)
        XCTAssertEqual(bounds.widthMM / bounds.heightMM, 268.0 / 210.0, accuracy: 0.08)
        XCTAssertGreaterThan(bounds.y, 0.01)
        XCTAssertLessThan(bounds.y + bounds.height, 0.82)

        let rotation = PDFPlacement.cargoRotation(content: bounds.sizeMM, label: PDFPlacement.Size(width: 100, height: 150))
        XCTAssertEqual(rotation, 90)

        let gray = try XCTUnwrap(PDFRaster.luminance(
            data: pdf, pageIndex: 0, pixelWidth: 799, pixelHeight: 1199,
            rotation: rotation, cropToContent: true, marginPx: 16
        ))
        XCTAssertEqual(gray.count, 799 * 1199)
        XCTAssertGreaterThan(blackFraction(gray), 0.04)
        XCTAssertTrue(edgeIsWhite(gray, width: 799, height: 1199, inset: 10), "2 mm kenar boşluğu kırpılmamalı")

        let box = try XCTUnwrap(inkBox(gray, width: 799, height: 1199))
        XCTAssertGreaterThan(box.height, box.width, "90° sola sonrası içerik dik olmalı")
        XCTAssertGreaterThan(box.width, 700)
        XCTAssertGreaterThan(box.y, 16)
    }

    func testA4CornerLabelCropsToContent() throws {
        let pdf = PDFBuilder.a4CornerSample()
        let bounds = try XCTUnwrap(PDFRaster.contentBounds(data: pdf, pageIndex: 0))
        XCTAssertLessThan(bounds.width, 0.55)
        XCTAssertLessThan(bounds.height, 0.35)
        XCTAssertGreaterThan(bounds.widthMM, bounds.heightMM)
        XCTAssertEqual(
            PDFPlacement.cargoRotation(content: bounds.sizeMM, label: PDFPlacement.Size(width: 100, height: 150)),
            90
        )
        let gray = try XCTUnwrap(PDFRaster.luminance(
            data: pdf, pageIndex: 0, pixelWidth: 799, pixelHeight: 1199,
            rotation: 90, cropToContent: true, marginPx: 16
        ))
        XCTAssertGreaterThan(blackFraction(gray), 0.03)
        XCTAssertTrue(edgeIsWhite(gray, width: 799, height: 1199, inset: 10))
    }

    func testPortraitCargoPDFStaysUpright() throws {
        let pdf = PDFBuilder.portraitCargoSample()
        let bounds = try XCTUnwrap(PDFRaster.contentBounds(data: pdf, pageIndex: 0))
        XCTAssertGreaterThan(bounds.heightMM, bounds.widthMM)
        XCTAssertEqual(
            PDFPlacement.cargoRotation(content: bounds.sizeMM, label: PDFPlacement.Size(width: 100, height: 150)),
            0
        )
        let gray = try XCTUnwrap(PDFRaster.luminance(
            data: pdf, pageIndex: 0, pixelWidth: 799, pixelHeight: 1199,
            rotation: 0, cropToContent: true, marginPx: 16
        ))
        XCTAssertGreaterThan(blackFraction(gray), 0.02)
        XCTAssertTrue(edgeIsWhite(gray, width: 799, height: 1199, inset: 10))
    }

    func testMultiPageCargoSampleKeepsPagesSeparate() throws {
        let pdf = PDFBuilder.multiPageCargoSample()
        XCTAssertEqual(PDFPages.pageCount(pdf), 2)
        XCTAssertEqual(PDFPlacement.pages(count: 2, selected: 0, allPages: true), [0, 1])
        let first = try XCTUnwrap(PDFRaster.luminance(
            data: pdf, pageIndex: 0, pixelWidth: 200, pixelHeight: 300,
            rotation: 90, cropToContent: true, marginPx: 4
        ))
        let second = try XCTUnwrap(PDFRaster.luminance(
            data: pdf, pageIndex: 1, pixelWidth: 200, pixelHeight: 300,
            rotation: 90, cropToContent: true, marginPx: 4
        ))
        XCTAssertNotEqual(first, second)
        XCTAssertGreaterThan(blackFraction(first), 0.02)
        XCTAssertGreaterThan(blackFraction(second), 0.01)
    }

    func testCargoRasterImageCropsAndRotates() throws {
        let width = 400
        let height = 400
        var pixels = [UInt8](repeating: 255, count: width * height)
        // Üstte yatay içerik, sol kenarda yön işareti. Alt %24 boş.
        for y in 8..<300 {
            for x in 10..<390 {
                pixels[y * width + x] = 0
            }
        }
        for y in 140..<170 {
            for x in 16..<46 {
                pixels[y * width + x] = 255
            }
        }
        let png = try XCTUnwrap(PNGWriter.encodeGray(pixels: pixels, width: width, height: height))
        let bounds = try XCTUnwrap(ImageRaster.contentBounds(data: png))
        XCTAssertGreaterThan(bounds.widthMM, bounds.heightMM)
        XCTAssertEqual(
            PDFPlacement.cargoRotation(
                content: PDFPlacement.Size(width: bounds.widthMM, height: bounds.heightMM),
                label: PDFPlacement.Size(width: 100, height: 150)
            ),
            90
        )
        let gray = try XCTUnwrap(ImageRaster.luminance(
            data: png, pixelWidth: 799, pixelHeight: 1199,
            rotation: 90, cropToContent: true, marginPx: 16
        ))
        XCTAssertTrue(edgeIsWhite(gray, width: 799, height: 1199, inset: 10))
        XCTAssertGreaterThan(blackFraction(gray), 0.2)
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

    private func inkBox(_ pixels: [UInt8], width: Int, height: Int) -> (x: Int, y: Int, width: Int, height: Int)? {
        var minX = width
        var minY = height
        var maxX = -1
        var maxY = -1
        for y in 0..<height {
            for x in 0..<width where pixels[y * width + x] < 128 {
                if x < minX { minX = x }
                if y < minY { minY = y }
                if x > maxX { maxX = x }
                if y > maxY { maxY = y }
            }
        }
        guard maxX >= minX, maxY >= minY else { return nil }
        return (minX, minY, maxX - minX + 1, maxY - minY + 1)
    }

    private func edgeIsWhite(_ pixels: [UInt8], width: Int, height: Int, inset: Int) -> Bool {
        for y in 0..<height {
            for x in 0..<width where x < inset || y < inset || x >= width - inset || y >= height - inset {
                if pixels[y * width + x] < 250 { return false }
            }
        }
        return true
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
