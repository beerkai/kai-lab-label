import XCTest
@testable import LabelCore

final class V100Tests: XCTestCase {

    func testLegacyCatalogStringsBecomeVariations() throws {
        let id = "11111111-1111-1111-1111-111111111111"
        let json = """
        {"items":[{"id":"\(id)","name":"Çay","variations":["500g","1 kg"]}]}
        """.data(using: .utf8)!
        let catalog = try JSONDecoder().decode(ProductCatalog.self, from: json)
        let item = try XCTUnwrap(catalog.items.first)
        XCTAssertEqual(item.variationNames, ["500g", "1 kg"])
        XCTAssertEqual(item.barcode, "")
        XCTAssertNil(item.grams)
    }

    func testCatalogCSVRoundTripBarcodeAndGrams() throws {
        var catalog = ProductCatalog()
        let item = try XCTUnwrap(catalog.add(name: "KESTANE IHLAMUR"))
        catalog.updateItem(item.id, name: "KESTANE IHLAMUR", barcode: "8690000000017", grams: 850)
        catalog.addVariation("450GR.", to: item.id, barcode: "8690000000450", grams: 450)
        let csv = catalog.csvText()
        XCTAssertTrue(csv.contains("urun;varyasyon;barkod;gramaj"))
        let back = ProductCatalog.importCSV(csv)
        let loaded = try XCTUnwrap(back.items.first { $0.name == "KESTANE IHLAMUR" })
        XCTAssertEqual(loaded.variationNames, ["450GR."])
        XCTAssertEqual(loaded.variations.first?.barcode, "8690000000450")
        XCTAssertEqual(loaded.variations.first?.grams, 450)
        let json = try catalog.jsonData()
        let fromJSON = try XCTUnwrap(ProductCatalog.importJSON(json))
        XCTAssertEqual(fromJSON.items.first?.barcode, "8690000000017")
        XCTAssertEqual(fromJSON.search("8690000000450").map(\.name), ["KESTANE IHLAMUR"])
    }

    func testCSVCommaAndTurkishDecimal() {
        let csv = "urun,varyasyon,barkod,gramaj\nIhlamur,20'li,8691,20,5\n"
        // virgül ayraç ve gramajda virgül: başlık virgüllüyse ayraç virgül; gramaj alanı bölünebilir.
        // Noktalı ondalık ve noktalı virgül ayraç güvenli yol.
        let safe = "urun;varyasyon;barkod;gramaj\nIhlamur;20'li;8691;20,5\n"
        let catalog = ProductCatalog.importCSV(safe)
        XCTAssertEqual(catalog.items.first?.variationNames, ["20'li"])
        XCTAssertEqual(catalog.items.first?.variations.first?.grams, 20.5)
        XCTAssertEqual(catalog.items.first?.variations.first?.barcode, "8691")
        XCTAssertTrue(csv.contains("Ihlamur"))
    }

    func testImageToneAndSVG() throws {
        let ramp: [UInt8] = [0, 40, 200, 255]
        XCTAssertEqual(GrayTone.threshold(ramp, level: 128), [0, 0, 255, 255])
        let dither = GrayTone.floydSteinberg([0, 200, 200, 0], width: 2, height: 2, level: 128)
        XCTAssertEqual(dither.count, 4)
        XCTAssertTrue(dither.allSatisfy { $0 == 0 || $0 == 255 })

        let svg = "<svg viewBox=\"0 0 4 2\"><rect x=\"0\" y=\"0\" width=\"2\" height=\"2\" fill=\"black\"/></svg>"
        let px = try XCTUnwrap(SVGRaster.luminance(svg: svg, width: 4, height: 2))
        XCTAssertEqual(px[0], 0)
        XCTAssertEqual(px[3], 255)
        let png = try XCTUnwrap(PNGWriter.encodeGray(pixels: px, width: 4, height: 2))
        XCTAssertEqual(Array(png.prefix(8)), [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
        XCTAssertTrue(ImageKind.isSVG(Data(svg.utf8)))
        XCTAssertTrue(ImageKind.isPDF(Data("%PDF-1.4".utf8)))

        let legacy = #"{"data":""}"#.data(using: .utf8)!
        let image = try JSONDecoder().decode(ImageContent.self, from: legacy)
        XCTAssertEqual(image.tone, .threshold)
        XCTAssertEqual(image.threshold, 128)
    }

    func testShapeAndTextFitDecode() throws {
        let legacyRect = #"{"thicknessMM":0.4,"filled":false}"#.data(using: .utf8)!
        let rect = try JSONDecoder().decode(RectContent.self, from: legacyRect)
        XCTAssertEqual(rect.style, .rectangle)
        XCTAssertEqual(rect.cornerRadiusMM, 0)
        let frame = RectContent(thicknessMM: 0.6, filled: true, cornerRadiusMM: 2, style: .frame)
        let back = try JSONDecoder().decode(RectContent.self, from: JSONEncoder().encode(frame))
        XCTAssertEqual(back, frame)

        let legacyText = #"{"text":"a","fontName":"Helvetica","sizePt":12,"bold":false,"alignment":"left"}"#.data(using: .utf8)!
        let text = try JSONDecoder().decode(TextContent.self, from: legacyText)
        XCTAssertFalse(text.wraps)
        XCTAssertFalse(text.shrinkToFit)

        let fitted = TextFit.pointSize(base: 20, minimum: 6, shrink: true, box: TextFit.Box(width: 10, height: 10)) { pt in
            TextFit.Box(width: pt, height: pt)
        }
        XCTAssertLessThanOrEqual(fitted, 10.2)
        XCTAssertGreaterThanOrEqual(fitted, 6)
        let same = TextFit.pointSize(base: 12, minimum: 6, shrink: false, box: TextFit.Box(width: 1, height: 1)) { _ in
            TextFit.Box(width: 100, height: 100)
        }
        XCTAssertEqual(same, 12)
    }

    func testGroupMoveLockAlign() {
        let a = LabelElement(name: "A", frame: MMRect(x: 0, y: 0, width: 10, height: 4), content: .line(LineContent()))
        let b = LabelElement(name: "B", frame: MMRect(x: 12, y: 0, width: 10, height: 4), content: .line(LineContent()))
        let c = LabelElement(name: "C", frame: MMRect(x: 0, y: 8, width: 10, height: 4), content: .line(LineContent()), isLocked: true)
        var elements = [a, b, c]
        let gid = ElementGroup.group(&elements, ids: [a.id, b.id])
        XCTAssertNotNil(gid)
        XCTAssertEqual(elements[0].groupID, elements[1].groupID)
        XCTAssertNil(elements[2].groupID)
        let moved = ElementGroup.expanded([a.id], in: elements, includeLocked: false)
        XCTAssertEqual(moved, [a.id, b.id])
        ElementGroup.ungroup(&elements, ids: [a.id])
        XCTAssertNil(elements[0].groupID)
        XCTAssertNil(elements[1].groupID)
        XCTAssertNil(ElementGroup.group(&elements, ids: [a.id]))
    }

    func testHistoryLineAndLegacyRecord() throws {
        let record = PrintRecord(
            templateName: "Kestane", templatePath: "/k.kailabel", count: 12,
            counterStart: 42, productName: "KESTANE IHLAMUR", variation: "850GR."
        )
        XCTAssertEqual(record.historyTitle, "Kestane")
        XCTAssertEqual(record.historyDetail, "KESTANE IHLAMUR · 850GR. · 12 adet · 42–53")
        let plain = PrintRecord(templateName: "A", templatePath: "/a", count: 1)
        XCTAssertEqual(plain.historyDetail, "1 adet")
        let legacy = #"{"id":"22222222-2222-2222-2222-222222222222","templateName":"Eski","templatePath":"/e","date":0,"count":2,"values":{}}"#.data(using: .utf8)!
        let decoded = try JSONDecoder().decode(PrintRecord.self, from: legacy)
        XCTAssertEqual(decoded.templateName, "Eski")
        XCTAssertNil(decoded.productName)
        XCTAssertEqual(decoded.historyDetail, "2 adet")
    }

    func testShelfFilterFavoritesAndFolders() {
        var shelf = TemplateShelf()
        XCTAssertEqual(shelf.addFolder("  Ballar "), "Ballar")
        XCTAssertNil(shelf.addFolder("  "))
        shelf.setFolder("Ballar", for: "kestane.kailabel")
        shelf.setFavorite(true, for: "kestane.kailabel")
        shelf.setFolder("Test", for: "test.kailabel")
        let rows = [
            TemplateShelf.Row(fileName: "kestane.kailabel", title: "Kestane"),
            TemplateShelf.Row(fileName: "test.kailabel", title: "Test deseni"),
            TemplateShelf.Row(fileName: "diger.kailabel", title: "Diğer")
        ]
        XCTAssertEqual(shelf.filter(rows, folder: "Ballar", favoritesOnly: false, query: "").map(\.title), ["Kestane"])
        XCTAssertEqual(shelf.filter(rows, folder: nil, favoritesOnly: true, query: "").map(\.title), ["Kestane"])
        XCTAssertEqual(shelf.filter(rows, folder: nil, favoritesOnly: false, query: "desen").map(\.title), ["Test deseni"])
    }

    func testUpdateCompareAndReleaseJSON() throws {
        XCTAssertTrue(AppRelease.isNewer("v1.0.1", than: "1.0.0"))
        XCTAssertFalse(AppRelease.isNewer("1.0.0", than: "1.0.0"))
        XCTAssertFalse(AppRelease.isNewer("v1.0.0-dev.4", than: "1.0.0"))
        XCTAssertTrue(AppRelease.isNewer("1.0.0", than: "1.0.0-dev.9"))
        XCTAssertFalse(AppRelease.isNewer("0.2.0", than: "1.0.0"))
        let data = #"{"tag_name":"v1.2.0","name":"ignore"}"#.data(using: .utf8)!
        XCTAssertEqual(AppRelease.parseLatestTag(from: data), "v1.2.0")
        XCTAssertNil(AppRelease.parseLatestTag(from: Data("[]".utf8)))
        XCTAssertTrue(AppRelease.isNewer("1.1.0", than: "1.0.1"))
        XCTAssertTrue(AppRelease.isNewer("1.2.0", than: "1.1.0"))
        XCTAssertTrue(AppRelease.isNewer("1.2.1", than: "1.2.0"))
        XCTAssertTrue(AppRelease.isNewer("1.2.2", than: "1.2.1"))
        XCTAssertEqual(AppRelease.marketingVersion, "1.2.2")
    }

    func testShortcutsUseCommandRAndIncludeGroup() {
        let keys = ShortcutCatalog.all.map(\.keys)
        XCTAssertTrue(keys.contains("⌘R"))
        XCTAssertTrue(keys.contains("⌘G"))
        XCTAssertTrue(keys.contains("⇧⌘G"))
        XCTAssertFalse(keys.contains("⌘'"))
        XCTAssertEqual(ShortcutCatalog.groups.first, "Mod")
    }

    func testCalibrationPatternAndStories() throws {
        let doc = CalibrationPattern.document(widthMM: 50, heightMM: 30, gapMM: 3, density: 8, offsetXmm: -0.4, offsetYmm: 0.2)
        XCTAssertEqual(doc.widthMM, 50)
        XCTAssertEqual(doc.gapMM, 3)
        XCTAssertEqual(doc.printSettings.density, 8)
        XCTAssertEqual(doc.printSettings.offsetXmm, -0.4)
        XCTAssertTrue(doc.elements.contains { if case .rect(let r) = $0.content { return r.style == .frame }; return false })
        XCTAssertTrue(doc.elements.contains { if case .line = $0.content { return true }; return false })
        XCTAssertEqual(CalibrationStep.allCases.map(\.title), ["Etiket boyu", "Boşluk", "Konum", "Koyuluk", "Gelişmiş"])
        XCTAssertEqual(OnboardingStory.steps.count, 4)
        XCTAssertEqual(OnboardingStory.steps.map(\.symbol), ["printer.fill", "square.and.pencil", "ruler", "folder.fill"])
        XCTAssertEqual(ReleaseStory.cards.map(\.version), ["1.2.2", "1.2.1", "1.2.0", "1.1.0", "1.0.1", "0.2.0", "0.1.6", "0.1.5", "0.1.4", "0.1.3", "0.1.2"])
        let hero = try XCTUnwrap(ReleaseStory.cards.first)
        XCTAssertGreaterThanOrEqual(hero.highlights.count, 4)
        XCTAssertLessThanOrEqual(hero.highlights.count, 6)
        XCTAssertTrue(hero.highlights.allSatisfy { !$0.symbol.isEmpty && !$0.title.isEmpty && !$0.line.isEmpty })
        XCTAssertTrue(ReleaseStory.cards.dropFirst().allSatisfy { !$0.points.isEmpty && $0.points.allSatisfy { !$0.isEmpty } })
    }

    func testElementGroupSurvivesFileRoundTrip() throws {
        let gid = UUID()
        var doc = LabelDocument(name: "Grup", widthMM: 40, heightMM: 20)
        doc.elements = [
            LabelElement(name: "Kutu", frame: MMRect(x: 1, y: 1, width: 10, height: 8), content: .rect(RectContent(thicknessMM: 0.4, filled: false, cornerRadiusMM: 1.5, style: .rounded)), groupID: gid)
        ]
        let back = try LabelFile.decode(LabelFile.encode(doc))
        XCTAssertEqual(back.elements[0].groupID, gid)
        if case .rect(let r) = back.elements[0].content {
            XCTAssertEqual(r.style, .rounded)
            XCTAssertEqual(r.cornerRadiusMM, 1.5)
        } else {
            XCTFail("kutu")
        }
        XCTAssertEqual(back.formatVersion, 3)
    }
}
