import XCTest
@testable import LabelCore

final class CargoFitTests: XCTestCase {
    func testLandscapeContentOnPortraitCargoRotatesCounterClockwise() {
        let content = PDFPlacement.Size(width: 95.5, height: 74.3)
        let label = PDFPlacement.Size(width: 100, height: 150)
        XCTAssertEqual(PDFPlacement.cargoRotation(content: content, label: label), 270)
        let turned = PDFPlacement.rotated(content, degrees: 270)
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

    func testMultiPagePlanStillPrintsEveryPage() {
        XCTAssertEqual(PDFPlacement.pages(count: 3, selected: 1, allPages: true), [0, 1, 2])
        XCTAssertEqual(PDFPlacement.pages(count: 3, selected: 1, allPages: false), [1])
        XCTAssertEqual(PDFPlacement.pages(count: 1, selected: 0, allPages: true), [0])
    }

    func testHundredByHundredFiftyFitUsesPortraitBox() {
        let turned = PDFPlacement.rotated(PDFPlacement.Size(width: 95.5, height: 74.3), degrees: 270)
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
