import XCTest
@testable import LabelCore

final class CargoFitTests: XCTestCase {
    func testLandscapeContentOnPortraitCargoRotatesCounterClockwise() {
        let content = PDFPlacement.Size(width: 95.5, height: 74.3)
        let label = PDFPlacement.Size(width: 100, height: 150)
        XCTAssertEqual(PDFPlacement.cargoRotation(content: content, label: label), 90)
        let turned = PDFPlacement.rotated(content, degrees: 90)
        XCTAssertEqual(turned.width, 74.3, accuracy: 0.001)
        XCTAssertEqual(turned.height, 95.5, accuracy: 0.001)
        XCTAssertLessThan(turned.width / turned.height, 1)
    }

    func testPortraitContentOnPortraitCargoDoesNotRotate() {
        XCTAssertEqual(
            PDFPlacement.cargoRotation(
                content: PDFPlacement.Size(width: 100, height: 150),
                label: PDFPlacement.Size(width: 100, height: 150)
            ),
            0
        )
    }

    func testSquarePageWithoutCropDoesNotDecideFromPageAlone() {
        // 10×10 sayfa karedir; yön kırpılmış içerikten gelir.
        XCTAssertEqual(
            PDFPlacement.cargoRotation(
                content: PDFPlacement.Size(width: 100, height: 100),
                label: PDFPlacement.Size(width: 100, height: 150)
            ),
            0
        )
        XCTAssertFalse(PDFPlacement.prefersQuarterTurn(
            page: PDFPlacement.Size(width: 100, height: 100),
            label: PDFPlacement.Size(width: 100, height: 150)
        ))
    }

    func testSafeMarginInsetsTheFit() {
        let fitted = PDFPlacement.fit(
            source: PDFPlacement.Size(width: 74.3, height: 95.5),
            into: PDFPlacement.Size(width: 100, height: 150),
            marginMM: 2
        )
        XCTAssertGreaterThanOrEqual(fitted.x, 2 - 0.001)
        XCTAssertGreaterThanOrEqual(fitted.y, 2 - 0.001)
        XCTAssertLessThanOrEqual(fitted.x + fitted.width, 98.001)
        XCTAssertLessThanOrEqual(fitted.y + fitted.height, 148.001)
        XCTAssertEqual(fitted.width / fitted.height, 74.3 / 95.5, accuracy: 0.01)
    }

    func testCargoCanvasIsPrinterDots() {
        let canvas = PDFPlacement.cargoCanvasDots()
        XCTAssertEqual(canvas.width, 799)
        XCTAssertEqual(canvas.height, 1199)
        XCTAssertEqual(Units.dots(2, dpi: 203), 16)
        XCTAssertEqual(PDFPlacement.cargoMarginMM, 2)
    }

    func testCargoDropDefaultIsHundredByHundredForty() {
        XCTAssertEqual(CargoConverter.defaultPreset.id, "100x140")
        XCTAssertEqual(CargoConverter.defaultPreset.widthMM, 100)
        XCTAssertEqual(CargoConverter.defaultPreset.heightMM, 140)
        XCTAssertEqual(Units.dots(140, dpi: 203), 1119)
        let drop = PDFPlacement.cargoDropCanvasDots()
        XCTAssertEqual(drop.width, 799)
        XCTAssertEqual(drop.height, 1119)
        XCTAssertEqual(LabelSizePreset.matching(widthMM: 100, heightMM: 140)?.id, "100x140")
        XCTAssertTrue(LabelSizePreset.shipping(widthMM: 100, heightMM: 140))
        XCTAssertEqual(LabelSizePreset.matching(widthMM: 100, heightMM: 150)?.id, "100x150")
        XCTAssertTrue(LabelSizePreset.shipping(widthMM: 100, heightMM: 150))
    }

    func testCargoDropDefaultsToDirectThermalAndKeepsTemplateRibbon() {
        let fresh = LabelDocument.newTemplate()
        XCTAssertEqual(fresh.printSettings.media, .ribbon)
        XCTAssertEqual(PrintSettings().media, .ribbon)
        XCTAssertEqual(LabelDocument.cargoTemplate(.shipping100x150).printSettings.media, .ribbon)

        let empty = CargoConverter.emptyDocument()
        XCTAssertEqual(empty.widthMM, 100)
        XCTAssertEqual(empty.heightMM, 140)
        XCTAssertEqual(empty.widthDots, 799)
        XCTAssertEqual(empty.heightDots, 1119)
        XCTAssertEqual(empty.printSettings.media, .directThermal)
        XCTAssertEqual(CargoConverter.defaultMedia, .directThermal)

        let prepared = CargoConverter.prepare(
            data: Data("%PDF-1.4\n".utf8),
            name: "HepsiJet",
            content: PDFPlacement.Size(width: 95.5, height: 74.3),
            pageCount: 1
        )
        XCTAssertEqual(prepared.widthMM, 100)
        XCTAssertEqual(prepared.heightMM, 140)
        XCTAssertEqual(prepared.printSettings.media, .directThermal)
        XCTAssertEqual(prepared.elements.count, 1)
        guard case .image(let image) = prepared.elements[0].content else {
            return XCTFail("kargo görseli yok")
        }
        XCTAssertTrue(image.cropToContent)
        XCTAssertEqual(image.fitMarginMM, 2)
        XCTAssertEqual(image.tone, .threshold)
        XCTAssertEqual(image.effectivePDFRotation, 90)
        XCTAssertEqual(prepared.elements[0].frame, MMRect(x: 0, y: 0, width: 100, height: 140))
    }

    func testCargoDropFitUsesHundredByHundredFortyBox() {
        let turned = PDFPlacement.rotated(PDFPlacement.Size(width: 95.5, height: 74.3), degrees: 90)
        let fitted = PDFPlacement.fit(
            source: turned,
            into: PDFPlacement.Size(width: 100, height: 140),
            marginMM: 2
        )
        XCTAssertGreaterThanOrEqual(fitted.x, 2 - 0.001)
        XCTAssertGreaterThanOrEqual(fitted.y, 2 - 0.001)
        XCTAssertLessThanOrEqual(fitted.x + fitted.width, 98.001)
        XCTAssertLessThanOrEqual(fitted.y + fitted.height, 138.001)
        XCTAssertGreaterThan(fitted.height, fitted.width)
        XCTAssertEqual(
            PDFPlacement.cargoRotation(
                content: PDFPlacement.Size(width: 95.5, height: 74.3),
                label: PDFPlacement.Size(width: 100, height: 140)
            ),
            90
        )
    }

    func testCargoResizeKeepsDirectThermalAndHundredFiftyPreset() {
        let prepared = CargoConverter.prepare(
            data: Data("%PDF-1.4\n".utf8),
            name: "Kargo",
            content: PDFPlacement.Size(width: 100, height: 140),
            pageCount: 2
        )
        XCTAssertTrue({
            if case .image(let image) = prepared.elements[0].content { return image.printAllPages }
            return false
        }())
        let tall = CargoConverter.resize(prepared, to: .shipping100x150, content: PDFPlacement.Size(width: 100, height: 150))
        XCTAssertEqual(tall.heightMM, 150)
        XCTAssertEqual(tall.heightDots, 1199)
        XCTAssertEqual(tall.printSettings.media, .directThermal)
        XCTAssertEqual(LabelDocument.cargoTemplate(.shipping100x150).heightMM, 150)
        XCTAssertEqual(LabelDocument.newTemplate().printSettings.media, .ribbon)
    }

    func testMultiPagePlanStillPrintsEveryPage() {
        XCTAssertEqual(PDFPlacement.pages(count: 3, selected: 1, allPages: true), [0, 1, 2])
        XCTAssertEqual(PDFPlacement.pages(count: 3, selected: 1, allPages: false), [1])
        XCTAssertEqual(PDFPlacement.pages(count: 1, selected: 0, allPages: true), [0])
    }

    func testHundredByHundredFiftyFitUsesPortraitBox() {
        let turned = PDFPlacement.rotated(PDFPlacement.Size(width: 95.5, height: 74.3), degrees: 90)
        let fitted = PDFPlacement.fit(
            source: turned,
            into: PDFPlacement.Size(width: 100, height: 150),
            marginMM: 2
        )
        XCTAssertGreaterThan(fitted.height, fitted.width)
        XCTAssertEqual(fitted.width, 96, accuracy: 0.2)
        XCTAssertGreaterThan(fitted.height, 120)
    }

    func testImageContentKeepsLegacyQuarterTurnAndStoresCargoFields() throws {
        let legacy = #"{"data":"JVBERi0=","threshold":140,"quarterTurn":true}"#.data(using: .utf8)!
        let decoded = try JSONDecoder().decode(ImageContent.self, from: legacy)
        XCTAssertTrue(decoded.quarterTurn)
        XCTAssertEqual(decoded.effectivePDFRotation, 90)
        XCTAssertEqual(decoded.fitMarginMM, 0)
        XCTAssertFalse(decoded.cropToContent)

        var cargo = ImageContent.imported(Data("%PDF-1.4\n".utf8))
        cargo.cropToContent = true
        cargo.setPDFRotation(270)
        cargo.fitMarginMM = 2
        let back = try JSONDecoder().decode(ImageContent.self, from: JSONEncoder().encode(cargo))
        XCTAssertEqual(back.effectivePDFRotation, 270)
        XCTAssertFalse(back.quarterTurn)
        XCTAssertEqual(back.fitMarginMM, 2)
        XCTAssertTrue(back.cropToContent)
        XCTAssertEqual(back.tone, .threshold)

        cargo.turnPDF(by: 90)
        XCTAssertEqual(cargo.effectivePDFRotation, 0)
        cargo.turnPDF(by: 180)
        XCTAssertEqual(cargo.effectivePDFRotation, 180)
    }

    func testRasterMagicBytes() {
        XCTAssertTrue(ImageKind.isPNG(Data([0x89, 0x50, 0x4E, 0x47, 0x0D])))
        XCTAssertTrue(ImageKind.isJPEG(Data([0xFF, 0xD8, 0xFF, 0xE0])))
        XCTAssertTrue(ImageKind.isCargoSource(Data("%PDF-1.4".utf8)))
        XCTAssertFalse(ImageKind.isCargoSource(Data("not-an-image".utf8)))
    }
}
