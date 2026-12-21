import XCTest
@testable import LabelCore

final class LabelCoreTests: XCTestCase {

    func testUnits203dpi() {
        XCTAssertEqual(Units.dots(25.4, dpi: 203), 203)
        XCTAssertEqual(Units.dots(100, dpi: 203), 799)
        XCTAssertEqual(Units.dots(1, dpi: 203), 8)
    }

    func testEAN13CheckDigit() {
        XCTAssertEqual(EAN13.checkDigit([5, 9, 0, 1, 2, 3, 4, 1, 2, 3, 4, 5]), 7)
        XCTAssertEqual(EAN13.normalize("590123412345"), [5, 9, 0, 1, 2, 3, 4, 1, 2, 3, 4, 5, 7])
        XCTAssertNil(EAN13.normalize("5901234123458")) // hatalı kontrol hanesi
        XCTAssertNil(EAN13.normalize("12345"))
    }

    func testEAN13Modules() throws {
        let m = try XCTUnwrap(EAN13.modules("5901234123457"))
        XCTAssertEqual(m.count, 95)
        XCTAssertEqual(Array(m.prefix(3)), [true, false, true])     // başlangıç koruması
        XCTAssertEqual(Array(m[45..<50]), [false, true, false, true, false]) // orta koruma
        XCTAssertEqual(Array(m.suffix(3)), [true, false, true])     // bitiş koruması
    }

    func testTemplateEngine() {
        let date = DateComponents(calendar: Calendar(identifier: .gregorian), timeZone: TimeZone(identifier: "Europe/Istanbul"),
                                  year: 2026, month: 11, day: 26, hour: 18, minute: 32).date!
        let ctx = TemplateContext(values: ["urun": "Kestane Balı"], counter: 7, date: date)
        XCTAssertEqual(TemplateEngine.resolve("{{urun}} #{{seri:0000}}", ctx), "Kestane Balı #0007")
        XCTAssertEqual(TemplateEngine.resolve("{{seri}}", ctx), "7")
        XCTAssertEqual(TemplateEngine.resolve("{{ tanimsiz }}", ctx), "{{ tanimsiz }}")
        XCTAssertEqual(TemplateEngine.variableNames(in: "{{urun}} {{seri}} {{lot}} {{urun}}"), ["urun", "lot"])
    }

    /// Gün ekleme takvimle. 2028 artık yıl: 29.11.2026 + 730 gün = 28.11.2028 (731 gün 29.11.2028 eder).
    func testDateOffsetsLeapYearAndFormat() {
        let tz = TimeZone(identifier: "Europe/Istanbul")!
        let date = DateComponents(calendar: Calendar(identifier: .gregorian), timeZone: tz,
                                  year: 2026, month: 11, day: 29, hour: 12).date!
        let ctx = TemplateContext(values: ["urun": "KESTANE IHLAMUR", "var": "850GR."], date: date, timeZone: tz)

        XCTAssertEqual(TemplateEngine.resolve("{{tarih}}", ctx), "29.11.2026")
        XCTAssertEqual(TemplateEngine.resolve("{{tarih+365}}", ctx), "29.11.2027")
        XCTAssertEqual(TemplateEngine.resolve("{{tarih+100}}", ctx), "09.03.2027")
        XCTAssertEqual(TemplateEngine.resolve("{{tarih+730}}", ctx), "28.11.2028")
        XCTAssertEqual(TemplateEngine.resolve("{{ tarih + 730 }}", ctx), "28.11.2028")
        XCTAssertEqual(TemplateEngine.resolve("{{tarih-1}}", ctx), "28.11.2026")
        XCTAssertEqual(TemplateEngine.resolve("{{tarih+2y}}", ctx), "29.11.2028")
        XCTAssertEqual(TemplateEngine.resolve("{{tarih+6m}}", ctx), "29.05.2027")
        XCTAssertEqual(TemplateEngine.resolve("{{tarih:dd/MM/yy}}", ctx), "29/11/26")
        XCTAssertEqual(TemplateEngine.resolve("{{tarih+100:dd/MM/yy}}", ctx), "09/03/27")
        XCTAssertEqual(TemplateEngine.resolve("{{tarih+}}", ctx), "{{tarih+}}")
        XCTAssertEqual(TemplateEngine.resolve("{{tarih+abc}}", ctx), "{{tarih+abc}}")
        XCTAssertEqual(TemplateEngine.invalidDateTokens(in: "T {{tarih+abc}} {{tarih+730}}"), ["{{tarih+abc}}"])

        let line = TemplateEngine.resolve("{{urun}} - {{var}}\nT.E.T.T.: {{tarih+730}}", ctx)
        XCTAssertEqual(line, "KESTANE IHLAMUR - 850GR.\nT.E.T.T.: 28.11.2028")

        var forced = ctx
        forced.dateOffsetDays = 100
        XCTAssertEqual(TemplateEngine.resolve("{{tarih+730}}", forced), "09.03.2027")
        XCTAssertEqual(TemplateEngine.resolve("{{tarih}}", forced), "09.03.2027")

        let doc = LabelDocument.chestnutLinden()
        XCTAssertEqual(doc.widthMM, 50)
        XCTAssertEqual(doc.heightMM, 50)
        XCTAssertEqual(doc.dateExpressions.map(\.key), ["tarih+730"])
        XCTAssertEqual(doc.suggestedFields.map(\.id), ["tarih+730"])
        XCTAssertEqual(doc.suggestedFields.first?.kind, .date)
        let form = doc.initialFormValues(today: date, timeZone: tz)
        XCTAssertEqual(form["urun"], "KESTANE IHLAMUR")
        XCTAssertNil(form["tarih+730"])
    }

    func testMonoBitmapThreshold() {
        // 10×2 gri: ilk satırın ilk 3 pikseli siyah
        var gray = [UInt8](repeating: 255, count: 10 * 2)
        gray[0] = 0; gray[1] = 0; gray[2] = 0
        let bmp = MonoBitmap(width: 10, height: 2, gray: gray, bytesPerRow: 10)
        XCTAssertEqual(bmp.rowBytes, 2)
        XCTAssertEqual(bmp.bytes, [0b1110_0000, 0, 0, 0])
        XCTAssertTrue(bmp.isBlack(x: 2, y: 0))
        XCTAssertFalse(bmp.isBlack(x: 3, y: 0))
    }

    func testPPLBLabelStructure() throws {
        var bmp = MonoBitmap(width: 16, height: 2)
        bmp.set(x: 0, y: 0, black: true)
        let setup = PPLBEncoder.Setup(widthDots: 16, heightDots: 2, gapDots: 24, density: 8, speed: 3)
        let data = PPLBEncoder(useCRLF: true, zeroBitIsBlack: true).label(bmp, setup: setup, copies: 2)

        let header = "N\r\nq16\r\nQ2,24\r\nS3\r\nD8\r\nZT\r\nR0,0\r\nGW0,0,2,2,"
        XCTAssertEqual(Array(data.prefix(header.utf8.count)), Array(header.utf8))

        // GW verisi: 0 = siyah → ilk bayt 0b0111_1111, diğerleri 0xFF
        let payload = Array(data.dropFirst(header.utf8.count).prefix(4))
        XCTAssertEqual(payload, [0x7F, 0xFF, 0xFF, 0xFF])

        XCTAssertTrue(String(decoding: data.suffix(4), as: UTF8.self).hasSuffix("P2\r\n"))
    }

    func testDocumentRoundTrip() throws {
        let doc = LabelDocument.sample()
        let decoded = try LabelFile.decode(LabelFile.encode(doc))
        XCTAssertEqual(decoded, doc)
        let json = String(decoding: try LabelFile.encode(doc), as: UTF8.self)
        XCTAssertTrue(json.contains("\"type\" : \"barcode\""))
    }
    // MARK: - Sanal yazıcı / test deseni (uçtan uca PPLB işi)

    /// `Samples.testPattern()` için render yerine (LabelCore'da CoreGraphics yok) aynı boyutta bir bitmap ile
    /// PPLB işinin baştan sona üretildiğini ve GW bayt sayısının rowBytes × height olduğunu doğrular.
    func testTestPatternPPLBJobIsComplete() throws {
        let doc = LabelDocument.testPattern()
        XCTAssertEqual(doc.name, "Test Deseni")
        XCTAssertFalse(doc.elements.isEmpty)

        var bmp = MonoBitmap(width: doc.widthDots, height: doc.heightDots)
        // çerçeve + sol üst köşe işareti (gerçek render'ın basit karşılığı)
        for x in 0..<bmp.width { bmp.set(x: x, y: 0, black: true); bmp.set(x: x, y: bmp.height - 1, black: true) }
        for y in 0..<bmp.height { bmp.set(x: 0, y: y, black: true); bmp.set(x: bmp.width - 1, y: y, black: true) }
        XCTAssertEqual(bmp.rowBytes, (doc.widthDots + 7) / 8)

        let setup = PPLBEncoder.Setup(document: doc)
        let enc = PPLBEncoder(settings: doc.printSettings)
        let job = enc.job([(bmp, 1)], setup: setup)
        let bytes = [UInt8](job)

        // iş boş satırla başlar, sonra N
        XCTAssertEqual(Array(bytes.prefix(2)), [13, 10])
        let head = "N\r\nq\(doc.widthDots)\r\nQ\(doc.heightDots),\(doc.gapDots)\r\nS3\r\nD8\r\nZT\r\nR0,0\r\n"
        let afterBlank = Array(bytes.dropFirst(2))
        XCTAssertEqual(Array(afterBlank.prefix(head.utf8.count)), Array(head.utf8))

        // GW başlığı ve tam bayt sayısı
        let gwHeader = "GW0,0,\(bmp.rowBytes),\(bmp.height),"
        let gwStart = afterBlank.prefix(head.utf8.count + gwHeader.utf8.count)
        XCTAssertEqual(Array(gwStart.suffix(gwHeader.utf8.count)), Array(gwHeader.utf8))

        let payloadStart = head.utf8.count + gwHeader.utf8.count
        let expectedPayload = bmp.rowBytes * bmp.height
        XCTAssertEqual(expectedPayload, 100 * 400)
        let tail = "\r\nP1\r\n"
        XCTAssertEqual(afterBlank.count, payloadStart + expectedPayload + tail.utf8.count)
        XCTAssertEqual(Array(afterBlank.suffix(tail.utf8.count)), Array(tail.utf8))

        // 0 = siyah varsayılanı: yük, bitmap'in tersi olmalı
        let payload = Array(afterBlank[payloadStart..<(payloadStart + expectedPayload)])
        XCTAssertEqual(payload, bmp.bytes.map { ~$0 })
    }

    func testOutputNaming() {
        let tz = TimeZone(identifier: "Europe/Istanbul")!
        let date = DateComponents(calendar: Calendar(identifier: .gregorian), timeZone: tz,
                                  year: 2026, month: 11, day: 28, hour: 20, minute: 30, second: 15).date!
        XCTAssertEqual(OutputNaming.fileBase(date: date, templateName: "Örnek Etiket", timeZone: tz),
                       "2026-11-28-203015-Örnek Etiket")
        XCTAssertEqual(OutputNaming.sanitize("a/b:c"), "a-b-c")
        XCTAssertEqual(OutputNaming.sanitize("   "), "etiket")
    }
    // MARK: - UI-3: veri modeli (formatVersion 2)

    func testFormatVersion2WritesFields() throws {
        var doc = LabelDocument.sample()
        doc.fields.append(TemplateField(id: "tip", label: "Tip", kind: .choice, options: ["A", "B"], remember: true, isRequired: true))
        XCTAssertEqual(doc.formatVersion, 3)
        let data = try LabelFile.encode(doc)
        let json = String(decoding: data, as: UTF8.self)
        XCTAssertTrue(json.contains("\"fields\""))
        XCTAssertTrue(json.contains("\"formatVersion\" : 3"))
        let back = try LabelFile.decode(data)
        XCTAssertEqual(back, doc)
        XCTAssertEqual(back.fields.last?.options, ["A", "B"])
    }

    func testV1FileMigratesFieldsFromVariables() throws {
        var doc = LabelDocument(
            name: "Eski",
            elements: [
                LabelElement(name: "T", frame: MMRect(x: 0, y: 0, width: 10, height: 5),
                             content: .text(TextContent(text: "{{urun}} / {{lot}} / {{seri}} / {{tarih}}"))),
                LabelElement(name: "Q", frame: MMRect(x: 0, y: 0, width: 10, height: 5),
                             content: .qr(QRContent(value: "{{urun}}")))
            ],
            variables: ["urun": "Bal", "kullanilmayan": "x"]
        )
        doc.fields = [TemplateField(id: "yok", label: "Yok")]
        // v1 dosyası: formatVersion 1, "fields" anahtarı yok
        var obj = try XCTUnwrap(JSONSerialization.jsonObject(with: LabelFile.encode(doc)) as? [String: Any])
        obj["formatVersion"] = 1
        obj.removeValue(forKey: "fields")
        let v1 = try JSONSerialization.data(withJSONObject: obj)

        let migrated = try LabelFile.decode(v1)
        XCTAssertEqual(migrated.formatVersion, 3)
        XCTAssertEqual(migrated.fields.map(\.id), ["urun", "lot"]) // yerleşikler ve kullanılmayanlar hariç, görünme sırası
        XCTAssertEqual(migrated.fields[0].defaultValue, "Bal")
        XCTAssertEqual(migrated.fields[0].label, "Urun")
        XCTAssertEqual(migrated.fields[1].defaultValue, "")
        XCTAssertEqual(migrated.fields.map(\.kind), [.text, .text])
        XCTAssertEqual(migrated.variables["kullanilmayan"], "x") // veri kaybı yok
    }

    func testV2FileWithEmptyFieldsIsNotRederived() throws {
        let doc = LabelDocument(
            name: "Alansız",
            elements: [LabelElement(name: "T", frame: MMRect(x: 0, y: 0, width: 10, height: 5),
                                    content: .text(TextContent(text: "{{urun}}")))],
            variables: ["urun": "x"], fields: []
        )
        let back = try LabelFile.decode(LabelFile.encode(doc))
        XCTAssertTrue(back.fields.isEmpty) // fields anahtarı var → kullanıcı kararı korunur
    }

    func testTemplateFieldLenientDecode() throws {
        let json = #"{"id":"lot"}"#.data(using: .utf8)!
        let f = try JSONDecoder().decode(TemplateField.self, from: json)
        XCTAssertEqual(f, TemplateField(id: "lot", label: "lot", kind: .text, defaultValue: "", options: [], remember: false, isRequired: false))
    }

    func testPrintRecordRoundTrip() throws {
        let rec = PrintRecord(templateName: "Örnek", templatePath: "/tmp/ornek.kailabel",
                              date: Date(timeIntervalSince1970: 1_800_000_000), count: 12,
                              values: ["urun": "Bal", "lot": "L7"], counterStart: 42)
        let data = try JSONEncoder().encode(rec)
        let back = try JSONDecoder().decode(PrintRecord.self, from: data)
        XCTAssertEqual(back, rec)
        let noCounter = PrintRecord(templateName: "A", templatePath: "p", count: 1)
        XCTAssertNil(try JSONDecoder().decode(PrintRecord.self, from: JSONEncoder().encode(noCounter)).counterStart)
    }

    func testTemplateValuesMerge() {
        var doc = LabelDocument.sample()
        doc.fields.append(TemplateField(id: "lot", label: "Lot", defaultValue: "L1"))
        let v = doc.templateValues(overrides: ["urun": "Bal"])
        XCTAssertEqual(v["urun"], "Bal")   // formdan gelen önceliklidir
        XCTAssertEqual(v["lot"], "L1")     // alan varsayılanı
        XCTAssertEqual(doc.templateValues()["urun"], "kai lab. label")
    }
    // MARK: - UI-4: kart özeti

    func testCardSubtitle() {
        // sample(): seri + barkod + QR, 100×50
        XCTAssertEqual(LabelDocument.sample().cardSubtitle, "100 × 50 mm · seri + barkod + QR")
        XCTAssertEqual(LabelDocument(name: "x", widthMM: 58, heightMM: 40.5).cardSubtitle, "58 × 40.5 mm · boş")
        let textOnly = LabelDocument(elements: [LabelElement(name: "T", frame: MMRect(x: 0, y: 0, width: 1, height: 1),
                                                             content: .text(TextContent(text: "a")))])
        XCTAssertEqual(textOnly.elementSummary, "metin")
        // test deseni: barkod var, seri yok
        XCTAssertEqual(LabelDocument.testPattern().elementSummary, "barkod")
    }
    // MARK: - UI-5: Bas formu mantığı

    func testInitialFormValues() {
        let tz = TimeZone(identifier: "Europe/Istanbul")!
        let today = DateComponents(calendar: Calendar(identifier: .gregorian), timeZone: tz, year: 2026, month: 11, day: 28, hour: 12).date!
        var doc = LabelDocument(name: "F")
        doc.fields = [
            TemplateField(id: "urun", label: "Ürün", kind: .text, defaultValue: "Bal", remember: true),
            TemplateField(id: "lot", label: "Lot", kind: .text, defaultValue: "L1", remember: false),
            TemplateField(id: "tarih", label: "Tarih", kind: .date),
            TemplateField(id: "tip", label: "Tip", kind: .choice, options: ["A", "B"]),
            TemplateField(id: "adet", label: "Adet", kind: .number)
        ]
        let v = doc.initialFormValues(today: today, remembered: ["urun": "Çam Balı", "lot": "X"], timeZone: tz)
        XCTAssertEqual(v["urun"], "Çam Balı")      // remember açık → hatırlanan
        XCTAssertEqual(v["lot"], "L1")             // remember kapalı → varsayılan
        XCTAssertEqual(v["tarih"], "28.11.2026")   // boş tarih → bugün
        XCTAssertEqual(v["tip"], "A")              // boş seçim → ilk seçenek
        XCTAssertEqual(v["adet"], "")
        XCTAssertEqual(TemplateField.parseDate("28.11.2026", timeZone: tz), TemplateField.parseDate(TemplateField.formatDate(today, timeZone: tz), timeZone: tz))
    }

    func testMissingRequiredFields() {
        var doc = LabelDocument(name: "F")
        doc.fields = [
            TemplateField(id: "urun", label: "Ürün", defaultValue: "", isRequired: true),
            TemplateField(id: "lot", label: "Lot", isRequired: false)
        ]
        XCTAssertEqual(doc.missingRequiredFields(values: [:]).map(\.id), ["urun"])
        XCTAssertEqual(doc.missingRequiredFields(values: ["urun": "  "]).map(\.id), ["urun"])
        XCTAssertTrue(doc.missingRequiredFields(values: ["urun": "Bal"]).isEmpty)
    }

    func testSerialLabel() {
        let doc = LabelDocument.sample() // barkod: KAI-{{seri:0000}}
        XCTAssertEqual(doc.serialLabel(counter: 42, values: [:]), "KAI-0042")
        XCTAssertEqual(doc.serialLabel(counter: 53, values: [:]), "KAI-0053")
        XCTAssertNil(LabelDocument.testPattern().serialLabel(counter: 1, values: [:]))
    }
    // MARK: - UI-6: geçmiş + seri sayacı (state.json)

    func testPrintStateHistoryTrimAndRecent() {
        var st = PrintState()
        for i in 0..<(PrintState.maxHistory + 5) {
            st.record(PrintRecord(templateName: "T\(i)", templatePath: "/p", count: i + 1))
        }
        XCTAssertEqual(st.history.count, PrintState.maxHistory)
        XCTAssertEqual(st.history.first?.templateName, "T\(PrintState.maxHistory + 4)") // en yeni başta
        XCTAssertEqual(st.recent().count, 5)
        XCTAssertEqual(st.recent(2).map(\.count), [PrintState.maxHistory + 5, PrintState.maxHistory + 4])
    }

    func testCounterPersistsAcrossRelaunch() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("kailabel-test-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("state.json")

        var st = PrintState.load(from: url)           // dosya yok → boş
        XCTAssertNil(st.counter(for: "/sablon-a.kailabel"))
        st.setCounter(54, for: "/sablon-a.kailabel")  // 42'den 12 adet basıldı
        st.setCounter(7, for: "/sablon-b.kailabel")
        st.record(PrintRecord(templateName: "A", templatePath: "/sablon-a.kailabel",
                              date: Date(timeIntervalSince1970: 1_800_000_000), count: 12, values: ["urun": "Bal"], counterStart: 42))
        try st.save(to: url)

        let reopened = PrintState.load(from: url)     // "bir sonraki açılış"
        XCTAssertEqual(reopened, st)
        XCTAssertEqual(reopened.counter(for: "/sablon-a.kailabel"), 54) // şablon başına, kaldığı yerden
        XCTAssertEqual(reopened.counter(for: "/sablon-b.kailabel"), 7)
        XCTAssertEqual(reopened.history.first?.counterStart, 42)
    }

    func testPrintStateCorruptFileIsMovedAside() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("kailabel-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("state.json")
        try Data("{bozuk".utf8).write(to: url)
        XCTAssertEqual(PrintState.load(from: url), PrintState())
        XCTAssertTrue(FileManager.default.fileExists(atPath: dir.appendingPathComponent("state.json.bak").path))
    }

    func testProductCatalogRoundTripAndSearch() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("urunler-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }
        var catalog = ProductCatalog()
        let added = try XCTUnwrap(catalog.add(name: "KESTANE IHLAMUR", variations: ["850GR.", "850GR.", " 450GR. "]))
        XCTAssertEqual(added.variationNames, ["850GR.", "450GR."])
        XCTAssertEqual(catalog.add(name: "kestane ihlamur")?.id, added.id)
        catalog.addVariation("250GR.", to: added.id)
        try catalog.save(to: url)
        let loaded = ProductCatalog.load(from: url)
        XCTAssertEqual(loaded, catalog)
        XCTAssertEqual(loaded.search("ihlamur").map(\.name), ["KESTANE IHLAMUR"])
        XCTAssertEqual(loaded.search("").count, 1)
        var empty = ProductCatalog()
        XCTAssertNil(empty.add(name: "   "))
    }

    func testQuickMemorySurvivesStateReload() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("kailabel-test-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("state.json")
        var st = PrintState()
        let id = UUID()
        st.rememberQuick(QuickMemory(templatePath: "/s/kestane.kailabel", productID: id, variation: "850GR.", offsetDays: 100))
        try st.save(to: url)
        var back = PrintState.load(from: url)
        XCTAssertEqual(back.quick?.offsetDays, 100)
        XCTAssertEqual(back.quick?.variation, "850GR.")
        XCTAssertEqual(back.quick?.productID, id)
        back.renamePath(from: "/s/kestane.kailabel", to: "/s/yeni.kailabel")
        XCTAssertEqual(back.quick?.templatePath, "/s/yeni.kailabel")
    }

    func testPrintStateRenameAndRemember() {
        var st = PrintState()
        st.setCounter(5, for: "/eski")
        st.record(PrintRecord(templateName: "X", templatePath: "/eski", count: 1))
        let fields = [TemplateField(id: "urun", label: "Ürün", remember: true), TemplateField(id: "lot", label: "Lot", remember: false)]
        st.remember(values: ["urun": "Bal", "lot": "L1"], fields: fields, for: "/eski")
        XCTAssertEqual(st.remembered["/eski"], ["urun": "Bal"]) // yalnızca remember açık olan
        st.renamePath(from: "/eski", to: "/yeni")
        XCTAssertEqual(st.counter(for: "/yeni"), 5)
        XCTAssertNil(st.counter(for: "/eski"))
        XCTAssertEqual(st.history.first?.templatePath, "/yeni")
        XCTAssertEqual(st.remembered["/yeni"], ["urun": "Bal"])
    }

    func testRelativeTime() {
        let tz = TimeZone(identifier: "Europe/Istanbul")!
        func d(_ y: Int, _ m: Int, _ day: Int, _ h: Int, _ min: Int, _ sec: Int = 0) -> Date {
            DateComponents(calendar: Calendar(identifier: .gregorian), timeZone: tz, year: y, month: m, day: day, hour: h, minute: min, second: sec).date!
        }
        let now = d(2026, 11, 28, 20, 30)
        XCTAssertEqual(RelativeTime.describe(d(2026, 11, 28, 20, 29, 30), now: now, timeZone: tz), "az önce")
        XCTAssertEqual(RelativeTime.describe(d(2026, 11, 28, 9, 5), now: now, timeZone: tz), "bugün 09:05")
        XCTAssertEqual(RelativeTime.describe(d(2026, 11, 27, 17, 40), now: now, timeZone: tz), "dün 17:40")
        XCTAssertEqual(RelativeTime.describe(d(2026, 11, 20, 8, 0), now: now, timeZone: tz), "20.11 08:00")
        XCTAssertEqual(RelativeTime.describe(d(2025, 12, 31, 23, 59), now: now, timeZone: tz), "31.12.2025 23:59")
    }
    // MARK: - UI-7: alan önerisi

    func testFieldSuggestions() {
        var doc = LabelDocument.sample() // {{urun}} için alan var
        XCTAssertTrue(doc.suggestedFields.isEmpty)
        XCTAssertTrue(doc.unusedFieldIDs.isEmpty)

        doc.elements.append(LabelElement(name: "Lot", frame: MMRect(x: 0, y: 0, width: 10, height: 5),
                                         content: .text(TextContent(text: "Lot: {{lot}} {{seri}} {{tarih}} {{tarih+100}}"))))
        doc.variables["lot"] = "L9"
        XCTAssertEqual(doc.suggestedFields.map(\.id), ["lot", "tarih+100"]) // yerleşik {{tarih}} değil, ofset önerilir
        XCTAssertEqual(doc.suggestedFields.first?.defaultValue, "L9")
        XCTAssertEqual(doc.suggestedFields.first?.label, "Lot")

        doc.addSuggestedFields()
        XCTAssertEqual(doc.fields.map(\.id), ["urun", "lot", "tarih+100"]) // mevcut sıra korunur, öneri sona eklenir
        doc.addSuggestedFields()
        XCTAssertEqual(doc.fields.count, 3)                              // tekrar eklemez

        doc.fields.append(TemplateField(id: "eski", label: "Eski"))
        XCTAssertEqual(doc.unusedFieldIDs, ["eski"])
    }
    // MARK: - UI-6: tekrar bas — seri seçimi

    func testReprintSkipsPromptWhenRecordHasNoSerial() {
        let rec = PrintRecord(templateName: "A", templatePath: "/a", count: 3, values: ["urun": "Bal"])
        XCTAssertEqual(Reprint.action(for: rec), .restoreOnly)
        XCTAssertFalse(rec.hasSerial)
        XCTAssertNil(rec.serialRange)
        XCTAssertNil(Reprint.counterStart(record: rec, choice: .continueSeries))
        XCTAssertNil(Reprint.counterStart(record: rec, choice: .reprintOriginal))
    }

    func testReprintAsksWhenRecordHasSerial() {
        let rec = PrintRecord(templateName: "A", templatePath: "/a", count: 12, values: ["urun": "Bal"], counterStart: 42)
        XCTAssertEqual(Reprint.action(for: rec), .ask(originalStart: 42))
        XCTAssertTrue(rec.hasSerial)
        XCTAssertEqual(rec.serialRange, 42...53)
        XCTAssertNil(Reprint.counterStart(record: rec, choice: .continueSeries)) // güncel sayaç korunur
        XCTAssertEqual(Reprint.counterStart(record: rec, choice: .reprintOriginal), 42)
    }

    func testReprintSerialRangeSingleLabel() {
        let rec = PrintRecord(templateName: "A", templatePath: "/a", count: 1, counterStart: 7)
        XCTAssertEqual(rec.serialRange, 7...7)
        let zero = PrintRecord(templateName: "A", templatePath: "/a", count: 0, counterStart: 7)
        XCTAssertEqual(zero.serialRange, 7...7) // count < 1 → tek etiket
    }

    // MARK: - 50 × 50 mm bobin

    func testNewTemplateDefaultsToBobin50() {
        let doc = LabelDocument()
        XCTAssertEqual(doc.widthMM, 50)
        XCTAssertEqual(doc.heightMM, 50)
        XCTAssertEqual(doc.gapMM, 3)
        XCTAssertEqual(LabelDocument.defaultGapMM, 3)
        XCTAssertEqual(LabelDocument.newTemplate().widthMM, LabelSizePreset.bobin50.widthMM)
        XCTAssertEqual(LabelDocument.newTemplate().heightMM, LabelSizePreset.bobin50.heightMM)
        XCTAssertEqual(LabelDocument.newTemplate().gapMM, LabelDocument.defaultGapMM)
        XCTAssertEqual(LabelSizePreset.bobin50.name, "50 × 50 mm (bobin)")
        XCTAssertEqual(LabelSizePreset.matching(widthMM: 50, heightMM: 50)?.id, "50x50-bobin")
        XCTAssertNil(LabelSizePreset.matching(widthMM: 50, heightMM: 40))
    }

    func testBobin50DotsRowBytesAndPPLBJob() throws {
        let doc = LabelDocument.newTemplate(name: "Kare")
        XCTAssertEqual(Units.dots(50, dpi: 203), 400)
        XCTAssertEqual(doc.widthDots, 400)
        XCTAssertEqual(doc.heightDots, 400)
        // 3 mm × 203 / 25.4 = 23.976 → 24 dot
        XCTAssertEqual(doc.gapDots, 24)

        let bmp = MonoBitmap(width: doc.widthDots, height: doc.heightDots)
        XCTAssertEqual(bmp.rowBytes, 50)
        XCTAssertEqual(bmp.bytes.count, 50 * 400)

        let setup = PPLBEncoder.Setup(document: doc)
        XCTAssertEqual(setup.widthDots, 400)
        XCTAssertEqual(setup.heightDots, 400)
        XCTAssertEqual(setup.gapDots, 24)

        let job = [UInt8](PPLBEncoder(settings: doc.printSettings).job([(bmp, 1)], setup: setup))
        let header = "\r\nN\r\nq400\r\nQ400,24\r\nS3\r\nD8\r\nZT\r\nR0,0\r\nGW0,0,50,400,"
        let headerBytes = Array(header.utf8)
        XCTAssertEqual(Array(job.prefix(headerBytes.count)), headerBytes)
        let payload = 50 * 400
        let tail = Array("\r\nP1\r\n".utf8)
        XCTAssertEqual(job.count, headerBytes.count + payload + tail.count)
        XCTAssertEqual(Array(job.suffix(tail.count)), tail)

        var custom = LabelDocument(widthMM: 100, heightMM: 40, gapMM: 2)
        custom.apply(LabelSizePreset.bobin50)
        XCTAssertEqual(custom.widthMM, 50)
        XCTAssertEqual(custom.heightMM, 50)
        XCTAssertEqual(custom.gapMM, 2)
    }

    func testSquare50Sample() throws {
        let doc = LabelDocument.square50()
        XCTAssertEqual(doc.name, "Kare 50×50")
        XCTAssertEqual(doc.widthMM, 50)
        XCTAssertEqual(doc.heightMM, 50)
        XCTAssertEqual(doc.gapMM, LabelDocument.defaultGapMM)
        XCTAssertEqual(doc.widthDots, 400)
        XCTAssertFalse(doc.elements.isEmpty)
        XCTAssertEqual(doc.cardSubtitle, "50 × 50 mm · QR")
        let back = try LabelFile.decode(LabelFile.encode(doc))
        XCTAssertEqual(back, doc)
    }

    func testQueueSelectionPrefersArgoxElseVirtual() {
        XCTAssertTrue(QueueSelection.isArgoxFamily("Argox_OS-214_plus"))
        XCTAssertTrue(QueueSelection.isArgoxFamily("OS 214 plus"))
        XCTAssertTrue(QueueSelection.isArgoxFamily("os214"))
        XCTAssertFalse(QueueSelection.isArgoxFamily("Canon MF460 Series"))

        XCTAssertEqual(
            QueueSelection.automatic(cupsNames: ["Canon_MF460_Series", "Argox_OS-214_plus"], virtualID: "v"),
            "Argox_OS-214_plus"
        )
        XCTAssertEqual(
            QueueSelection.automatic(cupsNames: ["Canon_MF460_Series"], virtualID: "v"),
            "v"
        )
        XCTAssertEqual(QueueSelection.automatic(cupsNames: [], virtualID: "v"), "v")
        XCTAssertTrue(QueueSelection.isAvailable("v", cupsNames: [], virtualID: "v"))
        XCTAssertFalse(QueueSelection.isAvailable("Canon_MF460_Series", cupsNames: [], virtualID: "v"))
        XCTAssertTrue(QueueSelection.warnsRawPPLB(queue: "Canon_MF460_Series", virtualID: "v"))
        XCTAssertFalse(QueueSelection.warnsRawPPLB(queue: "Argox_OS-214_plus", virtualID: "v"))
        XCTAssertFalse(QueueSelection.warnsRawPPLB(queue: "v", virtualID: "v"))
    }

    func testQueueResolveSwitchesAutoCanonToArgox() {
        let cups = ["Canon_MF460_Series", "Argox_OS-214_plus"]
        XCTAssertEqual(
            QueueSelection.resolve(cupsNames: cups, virtualID: "v", current: "Canon_MF460_Series", explicit: false),
            "Argox_OS-214_plus"
        )
        XCTAssertEqual(
            QueueSelection.resolve(cupsNames: cups, virtualID: "v", current: "Canon_MF460_Series", explicit: true),
            "Canon_MF460_Series"
        )
        XCTAssertEqual(
            QueueSelection.resolve(cupsNames: ["Canon_MF460_Series"], virtualID: "v", current: "Canon_MF460_Series", explicit: false),
            "v"
        )
        XCTAssertEqual(
            QueueSelection.resolve(cupsNames: ["Canon_MF460_Series"], virtualID: "v", current: nil, explicit: false),
            "v"
        )
        XCTAssertEqual(
            QueueSelection.resolve(cupsNames: cups, virtualID: "v", current: "Gone", explicit: true),
            "Argox_OS-214_plus"
        )
        XCTAssertEqual(
            QueueSelection.resolve(cupsNames: [], virtualID: "v", current: "v", explicit: true),
            "v"
        )
    }

    func testCUPSJobIDAndState() {
        XCTAssertEqual(
            CUPSJobStatus.jobID(in: "request id is Argox_OS-214_plus-42 (1 file(s))\n"),
            "Argox_OS-214_plus-42"
        )
        XCTAssertEqual(
            CUPSJobStatus.jobID(in: "REQUEST ID IS Canon_MF460_Series-7 (1 file(s))"),
            "Canon_MF460_Series-7"
        )
        XCTAssertEqual(
            CUPSJobStatus.jobID(in: "scheduler warning\nrequest id is Q-1 (1 file(s))\n"),
            "Q-1"
        )
        XCTAssertNil(CUPSJobStatus.jobID(in: "lp: The printer or class does not exist."))

        let id = "Argox_OS-214_plus-42"
        XCTAssertEqual(
            CUPSJobStatus.interpret(jobID: id, active: "\(id) kai 1024 Sat Nov 29\n", completed: "", detail: ""),
            .queued
        )
        XCTAssertEqual(
            CUPSJobStatus.interpret(jobID: id, active: "", completed: "\(id) kai 1024 Sat Nov 29\n", detail: ""),
            .completed
        )
        let aborted = "\(id) kai 1024\n\tStatus: aborted\n\tAlerts: job-aborted\n"
        XCTAssertEqual(CUPSJobStatus.interpret(jobID: id, active: aborted, completed: "", detail: aborted), .aborted)
        let stopped = "\(id) kai 1024\n\tStatus: held\n\tAlerts: job-stopped\n"
        XCTAssertEqual(CUPSJobStatus.interpret(jobID: id, active: stopped, completed: "", detail: stopped), .stopped)
        let done = "\(id) kai 1024\n\tStatus: completed\n\tAlerts: job-completed-successfully\n"
        XCTAssertEqual(CUPSJobStatus.interpret(jobID: id, active: "", completed: done, detail: done), .completed)
        XCTAssertEqual(
            CUPSJobStatus.interpret(jobID: "Q-1", active: "Q-12 kai 10\n", completed: "", detail: ""),
            .unknown
        )
        XCTAssertEqual(CUPSJobStatus.message(state: .queued, jobID: id), "Kuyruğa alındı (\(id))")
        XCTAssertEqual(CUPSJobStatus.message(state: .completed, jobID: id), "Tamamlandı (\(id))")
        XCTAssertEqual(CUPSJobStatus.message(state: .stopped, jobID: id), "Durduruldu (\(id))")
        XCTAssertEqual(CUPSJobStatus.message(state: .aborted, jobID: id), "İptal edildi (\(id))")
        XCTAssertEqual(CUPSJobStatus.message(state: .unknown, jobID: nil), "CUPS iş kimliği vermedi")
        XCTAssertEqual(
            CUPSJobStatus.message(state: .queued, jobID: id, queue: "Argox_OS-214_plus"),
            "Kuyruğa alındı (\(id)) — Argox_OS-214_plus"
        )
    }

    func testRawConsoleCommandBytes() {
        XCTAssertEqual(
            Array(RawConsoleCommands.pplbMerhaba.utf8),
            Array("N\nQ400,24\nq400\nA50,50,0,3,1,1,N,\"MERHABA\"\nP1\n".utf8)
        )
        var ppla = Array("L\rD22\r121100000200100MERHABA\rE\r".utf8)
        ppla.insert(0x02, at: 0)
        XCTAssertEqual(Array(RawConsoleCommands.pplaMerhaba.utf8), ppla)
        XCTAssertEqual(Array(RawConsoleCommands.configPPLBU.utf8), Array("U\n".utf8))
        XCTAssertEqual(Array(RawConsoleCommands.configPPLAZ.utf8), [UInt8(0x02), UInt8(0x5A), UInt8(0x0D)])
    }

    func testPrinterLanguageSuggestion() {
        XCTAssertEqual(PrinterLanguage.suggested(queueName: nil), .ppla)
        XCTAssertEqual(PrinterLanguage.suggested(queueName: "Argox_OS-214_plus"), .ppla)
        XCTAssertEqual(PrinterLanguage.suggested(queueName: "Ofis_PPLA"), .ppla)
        XCTAssertEqual(PrinterLanguage.suggested(queueName: "Ofis_PPLB"), .pplb)
        XCTAssertEqual(PrinterLanguage.suggested(queueName: "ppla-and-pplb"), .ppla)
    }

    func testPPLAHeatAndSpeed() {
        XCTAssertEqual(PPLAEncoder.heat(density: 8), 10)
        XCTAssertEqual(PPLAEncoder.heat(density: 0), 2)
        XCTAssertEqual(PPLAEncoder.heat(density: 15), 17)
        XCTAssertEqual(PPLAEncoder.heat(density: 40), 20)
        XCTAssertEqual(PPLAEncoder.speedLetter(speed: 1), "A")
        XCTAssertEqual(PPLAEncoder.speedLetter(speed: 3), "E")
        XCTAssertEqual(PPLAEncoder.speedLetter(speed: 6), "K")
        XCTAssertEqual(PPLAEncoder.speedLetter(speed: 9), "K")
    }

    /// 50×50 mm @ 203 dpi = 400×400, satır 50 bayt, 20 000 bayt. 3 kopya → tek `Q0003`.
    func testPPLAHeaderTerminatorBitmapSizeAndCopies() {
        XCTAssertEqual(Units.dots(50, dpi: 203), 400)
        XCTAssertEqual(Units.dots(3, dpi: 203), 24)
        let bitmap = MonoBitmap(width: 400, height: 400)
        XCTAssertEqual(bitmap.rowBytes, 50)
        XCTAssertEqual(bitmap.bytes.count, 20_000)

        let setup = PPLAEncoder.Setup(widthDots: 400, heightDots: 400, gapDots: 24, density: 8, speed: 3)
        let data = PPLAEncoder().job([(bitmap, 3)], setup: setup)
        let text = String(decoding: data, as: UTF8.self)

        XCTAssertEqual(Array(data.prefix(3)), [UInt8(0x02), UInt8(ascii: "I"), UInt8(ascii: "A")])
        XCTAssertTrue(text.hasPrefix("\u{02}IAFKLBL\r"))
        XCTAssertFalse(text.contains("\u{02}e\r"))
        XCTAssertFalse(text.contains("xAG"))
        XCTAssertTrue(text.contains("FFFF\r"))
        XCTAssertTrue(text.contains("\u{02}L\rD11\rH10\rPE\r1Y1100000000000KLBL\rQ0003\rE\r"))
        XCTAssertFalse(text.contains("\n"))
        XCTAssertFalse(text.contains("GW"))
        XCTAssertFalse(text.contains("Q400,24"))

        let records = packedHexRecords(in: text, name: "KLBL")
        XCTAssertEqual(records.count, 400)
        XCTAssertTrue(records.allSatisfy { $0.hasPrefix("8032") && $0.count == 104 })
        let payloadBytes = records.reduce(0) { sum, record in
            let countHex = record.dropFirst(2).prefix(2)
            return sum + (Int(countHex, radix: 16) ?? 0)
        }
        XCTAssertEqual(payloadBytes, 20_000)
    }

    /// Bit 1 = siyah, MSB solda. topFirst: ilk HEX satırı görüntünün altı.
    func testPPLABitPolarityAndRowOrder() {
        var bitmap = MonoBitmap(width: 16, height: 8)
        bitmap.set(x: 0, y: 0, black: true)
        let setup = PPLAEncoder.Setup(widthDots: 16, heightDots: 8, gapDots: 24, density: 8, speed: 3)
        let text = String(decoding: PPLAEncoder().job([(bitmap, 1)], setup: setup), as: UTF8.self)
        let records = packedHexRecords(in: text, name: "KLBL")
        XCTAssertEqual(records.count, 8)
        XCTAssertEqual(records[0], "80020000")
        XCTAssertEqual(records[7], "80028000")
        XCTAssertTrue(text.contains("Q0001\r"))

        let inverted = String(
            decoding: PPLAEncoder(oneBitIsBlack: false).job([(bitmap, 0)], setup: setup),
            as: UTF8.self
        )
        let invertedRows = packedHexRecords(in: inverted, name: "KLBL")
        XCTAssertEqual(invertedRows[7], "80027FFF")
        XCTAssertTrue(inverted.contains("Q0001\r"))
    }

    func testPPLAHexLinesKeepPerRecordCR() {
        var bitmap = MonoBitmap(width: 16, height: 8)
        bitmap.set(x: 0, y: 0, black: true)
        let setup = PPLAEncoder.Setup(widthDots: 16, heightDots: 8, gapDots: 24, density: 8, speed: 3)
        let text = String(
            decoding: PPLAEncoder(imageFormat: .hexLines).job([(bitmap, 1)], setup: setup),
            as: UTF8.self
        )
        let records = text.split(separator: "\r").filter { $0.hasPrefix("80") }
        XCTAssertEqual(records.count, 8)
        XCTAssertEqual(String(records[0]), "80020000")
        XCTAssertEqual(String(records[7]), "80028000")
    }

    func testPPLABitmapConsolePreset() {
        XCTAssertEqual(RawConsoleCommands.pplaBitmapTest, PPLAEncoder.fieldTestJob())
        let text = RawConsoleCommands.pplaBitmapTest
        XCTAssertTrue(text.hasPrefix("\u{02}IAFKLBL\r"))
        XCTAssertFalse(text.contains("\u{02}e\r"))
        XCTAssertTrue(text.contains("D11\r"))
        XCTAssertTrue(text.contains("FFFF\r"))
        XCTAssertTrue(text.contains("Q0001\rE\r"))
        let records = packedHexRecords(in: text, name: "KLBL")
        XCTAssertEqual(records.count, 16)
        XCTAssertEqual(records[0], "8002FFFF")
        XCTAssertEqual(records[15], "8002FFFF")
        XCTAssertEqual(records[13], "8002B001")
        XCTAssertEqual(records[12], "8002A001")
        XCTAssertEqual(text.utf8.count, text.utf8.filter { $0 < 128 }.count)
    }

    func testPPLADiagnosticsAreSeparateLabels() {
        let v1 = PPLAEncoder.diagnosticText(.v1)
        XCTAssertEqual(Data(v1.utf8), PPLAEncoder.diagnostic(.v1))
        XCTAssertTrue(v1.hasPrefix("\u{02}e\r\u{02}IAFV1IMG\r"))
        XCTAssertTrue(v1.contains("121100000200100V1\r"))
        XCTAssertTrue(v1.contains("D11\r"))
        XCTAssertTrue(v1.hasSuffix("\u{02}xAGV1IMG\r"))
        XCTAssertEqual(v1.split(separator: "\r").filter { $0.hasPrefix("80") }.count, 16)

        let v2 = PPLAEncoder.diagnosticText(.v2)
        XCTAssertEqual(Data(v2.utf8), PPLAEncoder.diagnostic(.v2))
        XCTAssertTrue(v2.contains("\u{02}IAbV2BMP\r"))
        XCTAssertTrue(v2.contains("BM"))
        XCTAssertTrue(v2.contains("D22\r"))
        XCTAssertTrue(v2.contains("121100000200100V2\r"))
        XCTAssertTrue(v2.contains("1Y1100000800100V2BMP\r"))
        XCTAssertFalse(v2.contains("IAF"))
        XCTAssertFalse(v2.contains("\u{02}e\r"))
        XCTAssertTrue(v2.utf8.allSatisfy { $0 < 128 })

        let v3 = PPLAEncoder.diagnosticText(.v3)
        XCTAssertTrue(v3.contains("\u{02}IAFV3IMG\r"))
        XCTAssertTrue(v3.contains("D22\r121100000200100V3\r1Y1100000800100V3IMG\rE\r"))
        XCTAssertFalse(v3.contains("\u{02}e\r"))
        if let header = v3.range(of: "IAFV3IMG\r"), let end = v3.range(of: "FFFF") {
            XCTAssertFalse(v3[header.upperBound..<end.lowerBound].contains("\r"))
        } else {
            XCTFail("V3 HEX gövdesi yok")
        }
        XCTAssertEqual(packedHexRecords(in: v3, name: "V3IMG").count, 16)

        let v4 = PPLAEncoder.diagnosticText(.v4)
        XCTAssertTrue(v4.hasPrefix("\u{02}L\rD22\r121100000200100V4\r"))
        XCTAssertTrue(v4.contains("1X1100000800100b0060006000040004\rE\r"))
        XCTAssertFalse(v4.contains("IAF"))
        XCTAssertFalse(v4.contains("IAb"))
        XCTAssertFalse(v4.contains("1Y"))
        XCTAssertEqual(RawConsoleCommands.pplaDiagV1, v1)
        XCTAssertEqual(RawConsoleCommands.pplaDiagV4, v4)
    }

    func testPrintShiftDotsCropAndAlignment() {
        XCTAssertEqual(Units.dots(1, dpi: 203), 8)
        XCTAssertEqual(Units.dots(-1.5, dpi: 203), -12)
        XCTAssertEqual(QueueShift(xMM: -1.5, yMM: 0).dots(dpi: 203).dx, -12)

        var bitmap = MonoBitmap(width: 8, height: 4)
        bitmap.set(x: 1, y: 1, black: true)
        let right = bitmap.shifted(dx: 2, dy: 1)
        XCTAssertTrue(right.isBlack(x: 3, y: 2))
        XCTAssertFalse(right.isBlack(x: 1, y: 1))
        XCTAssertEqual(bitmap.shifted(dx: -2, dy: 0).blackPixelCount, 0)
        XCTAssertEqual(bitmap.shifted(dx: 0, dy: 20).blackPixelCount, 0)
        XCTAssertEqual(bitmap.shifted(dx: 0, dy: 0), bitmap)

        let pattern = AlignmentPattern.bitmap()
        XCTAssertEqual(pattern.width, 400)
        XCTAssertEqual(pattern.height, 400)
        XCTAssertTrue(pattern.isBlack(x: 200, y: 200))
        XCTAssertTrue(pattern.isBlack(x: 200, y: 0))
        XCTAssertTrue(pattern.isBlack(x: 0, y: 0)) // 0 mm cetvel çentiği
        XCTAssertTrue(pattern.isBlack(x: 8, y: 8))
        let mm = Units.dots(1, dpi: 203)
        XCTAssertTrue(pattern.isBlack(x: mm * 2, y: 0))
        XCTAssertFalse(pattern.isBlack(x: mm * 2, y: mm + 2))
        XCTAssertTrue(pattern.isBlack(x: mm * 5, y: mm * 2))
        XCTAssertTrue(pattern.isBlack(x: 2, y: 25)) // "0" numarası
        let job = RawConsoleCommands.alignmentTest
        XCTAssertTrue(job.hasPrefix("\u{02}IAF"))
        XCTAssertFalse(job.contains("\u{02}e\r"))
        XCTAssertEqual(job, AlignmentPattern.pplaJob())
        XCTAssertTrue(job.contains("1Y1100000000000"))
    }

    func testPlacementColumnDoesNotCrop() throws {
        XCTAssertEqual(Units.dots(104, dpi: 203), 831)
        XCTAssertEqual(Units.dots(50, dpi: 203), 400)
        XCTAssertEqual(Units.dots(0.1, dpi: 203), 1)
        let center = QueueShift()
        let col = PrintPlacement.columnDots(labelWidthMM: 50, shift: center, dpi: 203)
        XCTAssertEqual(col, (831 - 400) / 2)
        var right = center
        right.horizontal = .right
        XCTAssertEqual(PrintPlacement.columnDots(labelWidthMM: 50, shift: right, dpi: 203), 831 - 400)
        var custom = center
        custom.horizontal = .custom
        custom.customStartMM = 10
        XCTAssertEqual(PrintPlacement.columnDots(labelWidthMM: 50, shift: custom, dpi: 203), Units.dots(10, dpi: 203))
        var fine = center
        fine.xMM = 10
        XCTAssertEqual(PrintPlacement.columnDots(labelWidthMM: 50, shift: fine, dpi: 203), col + Units.dots(10, dpi: 203))
        fine.xMM = -1.5
        XCTAssertEqual(PrintPlacement.columnDots(labelWidthMM: 50, shift: fine, dpi: 203), col - 12)
        XCTAssertEqual(PrintPlacement.pplaRowDots(templateYDots: 0, fineYMM: -1.5, dpi: 203), 12)
        XCTAssertEqual(PrintPlacement.pplbRowDots(templateYDots: 0, fineYMM: -1.5, dpi: 203), -12)

        let old = try JSONDecoder().decode(QueueShift.self, from: Data(#"{"xMM":23,"yMM":0}"#.utf8))
        XCTAssertEqual(old.xMM, 23)
        XCTAssertEqual(old.horizontal, .center)
        XCTAssertEqual(old.headWidthMM, 104)

        var bitmap = MonoBitmap(width: 40, height: 2)
        bitmap.set(x: 39, y: 0, black: true)
        let before = bitmap.blackPixelCount
        let setup = PPLAEncoder.Setup(
            widthDots: bitmap.width, heightDots: bitmap.height, gapDots: 24,
            density: 8, speed: 3, offsetXDots: 80, offsetYDots: -4
        )
        let text = String(decoding: PPLAEncoder().job([(bitmap, 1)], setup: setup), as: UTF8.self)
        XCTAssertEqual(bitmap.blackPixelCount, before)
        XCTAssertEqual(bitmap.width, 40)
        XCTAssertTrue(text.contains("1Y1100000000080KLBL"))
        XCTAssertEqual(text.components(separatedBy: "8005").count - 1, 2)
        XCTAssertFalse(text.contains("\u{02}e\r"))

        let placed = AlignmentPattern.pplaJob(shift: QueueShift(xMM: 0, yMM: 0, horizontal: .left))
        XCTAssertTrue(placed.contains("1Y1100000000000"))
        let centered = AlignmentPattern.pplaJob(shift: QueueShift())
        XCTAssertTrue(centered.contains(String(format: "1Y110000000%04dKLBL", col)))
        XCTAssertEqual(centered.components(separatedBy: "80").count, placed.components(separatedBy: "80").count)

        let head = HeadWidthPattern.bitmap()
        XCTAssertEqual(head.width, 831)
        let headJob = RawConsoleCommands.headWidthTest
        XCTAssertTrue(headJob.hasPrefix("\u{02}IAF"))
        XCTAssertTrue(headJob.contains("1Y1100000000000KLBL"))
        XCTAssertFalse(headJob.contains("\u{02}e\r"))
    }

    func testElementAlignLabelAndSelection() {
        let a = LabelElement(name: "A", frame: MMRect(x: 10, y: 4, width: 10, height: 6), content: .line(LineContent(thicknessMM: 0.3)))
        let b = LabelElement(name: "B", frame: MMRect(x: 20, y: 12, width: 8, height: 4), content: .line(LineContent(thicknessMM: 0.3)))
        var elements = [a, b]
        let ids: Set<UUID> = [a.id, b.id]
        ElementAlign.apply(elements: &elements, ids: ids, axis: .left, target: .selection, labelWidth: 50, labelHeight: 50)
        XCTAssertEqual(elements[0].frame.x, 10)
        XCTAssertEqual(elements[1].frame.x, 10)
        ElementAlign.apply(elements: &elements, ids: [a.id], axis: .centerX, target: .label, labelWidth: 50, labelHeight: 50)
        XCTAssertEqual(elements[0].frame.x, 20)
        ElementAlign.apply(elements: &elements, ids: ids, axis: .top, target: .label, labelWidth: 50, labelHeight: 50)
        XCTAssertEqual(elements[0].frame.y, 0)
        XCTAssertEqual(elements[1].frame.y, 0)
        ElementAlign.apply(elements: &elements, ids: [b.id], axis: .right, target: .label, labelWidth: 50, labelHeight: 50)
        XCTAssertEqual(elements[1].frame.x, 42)
        ElementAlign.apply(elements: &elements, ids: [b.id], axis: .bottom, target: .label, labelWidth: 50, labelHeight: 50)
        XCTAssertEqual(elements[1].frame.y, 46)
    }

    func testQueueShiftPersistsPerQueue() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("kailabel-test-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("state.json")
        var st = PrintState()
        st.setShift(QueueShift(xMM: -1.5, yMM: 0.5), for: "Argox")
        st.setShift(QueueShift(xMM: 0, yMM: 0), for: "Argox")
        XCTAssertNil(st.shift(for: "Argox"))
        st.setShift(QueueShift(xMM: -2, yMM: 1), for: "Argox")
        try st.save(to: url)
        let back = PrintState.load(from: url)
        XCTAssertEqual(back.shift(for: "Argox")?.xMM, -2)
        XCTAssertEqual(back.shift(for: "Argox")?.yMM, 1)
        XCTAssertEqual(back.shift(for: "Argox")?.horizontal, .center)
        XCTAssertNil(back.shift(for: "başka"))
        st.setShift(QueueShift(xMM: 0, yMM: 0, horizontal: .left), for: "Sol")
        XCTAssertEqual(st.shift(for: "Sol")?.horizontal, .left)
    }

    func testHexDump() {
        let dump = HexDump.text(Data([0x02, 0x4C, 0x0D, 0x41]))
        XCTAssertTrue(dump.contains("02 4C 0D 41"))
        XCTAssertTrue(dump.contains(".L.A"))
        XCTAssertEqual(HexDump.text(Data()), "")
    }

    /// `FFFF` veri içinde de geçebilir (siyah satır `FF`). Kayıt sınırı olarak okunur.
    private func packedHexRecords(in text: String, name: String) -> [String] {
        let header = "IAF\(name)\r"
        guard let start = text.range(of: header) else { return [] }
        let blob = text[start.upperBound...]
        var records: [String] = []
        var index = blob.startIndex
        while index < blob.endIndex {
            let rest = blob[index...]
            if rest.hasPrefix("FFFF") { break }
            guard rest.hasPrefix("80"), blob.distance(from: index, to: blob.endIndex) >= 4 else { break }
            let countStart = blob.index(index, offsetBy: 2)
            let countEnd = blob.index(countStart, offsetBy: 2)
            let count = Int(blob[countStart..<countEnd], radix: 16) ?? 0
            guard let recordEnd = blob.index(countEnd, offsetBy: count * 2, limitedBy: blob.endIndex) else { break }
            records.append(String(blob[index..<recordEnd]))
            index = recordEnd
        }
        return records
    }

    func testCode128AndModuleWidth() {
        let hi = Code128.symbols("HI")
        XCTAssertEqual(hi, [Code128.startB, 40, 41, 20])
        let mods = Code128.modules("HI")
        XCTAssertEqual(mods?.count, 11 * 4 + 13)
        XCTAssertEqual(Array(mods?.prefix(11) ?? []), [true, true, false, true, false, false, true, false, false, false, false])
        XCTAssertNil(Code128.modules("Ğ"))
        XCTAssertNil(Code128.modules(""))
        XCTAssertEqual(Code128.symbols("12")?.first, Code128.startC)
        XCTAssertEqual(BarcodeLayout.moduleWidth(requested: 0, boxDots: 400, moduleCount: 95), 4)
        XCTAssertEqual(BarcodeLayout.moduleWidth(requested: 3, boxDots: 400, moduleCount: 95), 3)
        XCTAssertEqual(BarcodeLayout.moduleWidth(requested: 0, boxDots: 10, moduleCount: 95), 1)
    }

    func testSnapToLabelCenterAndGrid() {
        let proposed = MMRect(x: 19.5, y: 4, width: 10, height: 6)
        let out = SnapMath.snap(proposed: proposed, others: [], labelWidth: 50, labelHeight: 50, gridMM: nil)
        XCTAssertEqual(out.frame.x, 20, accuracy: 0.001)
        XCTAssertEqual(out.vertical, [25])
        let grid = SnapMath.snap(proposed: MMRect(x: 1.2, y: 0, width: 4, height: 4), others: [], labelWidth: 50, labelHeight: 50, gridMM: 1, threshold: 0.4)
        XCTAssertEqual(grid.frame.x, 1, accuracy: 0.001)
    }

    func testBackupRoundTripAndStarterGuide() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("kailabel-bak-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let doc = LabelDocument.starterGuide()
        let tree = BackupLayout.Tree(templates: [(doc.name, try LabelFile.encode(doc))], catalog: Data("{}".utf8), state: Data("{\"history\":[]}".utf8))
        try BackupLayout.write(tree, to: dir)
        let back = try BackupLayout.read(from: dir)
        XCTAssertEqual(back.templates.count, 1)
        XCTAssertEqual(back.catalog, Data("{}".utf8))
        let decoded = try LabelFile.decode(back.templates[0].data)
        XCTAssertEqual(decoded.name, "Başlangıç rehberi")
        XCTAssertTrue(decoded.elements.contains { if case .barcode = $0.content { return true }; return false })
        XCTAssertTrue(decoded.elements.contains { if case .qr = $0.content { return true }; return false })
        let text = decoded.elements.compactMap { if case .text(let t) = $0.content { return t.text }; return nil }.joined(separator: " ")
        XCTAssertTrue(text.contains("{{urun}}"))
        XCTAssertTrue(text.contains("{{var}}"))
        XCTAssertTrue(text.contains("{{tarih+730}}"))
        XCTAssertTrue(text.contains("{{seri:0000}}"))
        let old = try JSONDecoder().decode(LabelElement.self, from: Data(#"{"id":"00000000-0000-0000-0000-000000000001","name":"A","frame":{"x":0,"y":0,"width":1,"height":1},"rotation":0,"content":{"type":"line","data":{"thicknessMM":0.4}}}"#.utf8))
        XCTAssertFalse(old.isHidden)
        XCTAssertFalse(old.isLocked)
    }

    func testBatchJobTotalsAndOldState() throws {
        let job = BatchJob(rows: [
            BatchRow(productName: "A", count: 2, offsetDays: 100),
            BatchRow(productName: "B", count: 3, offsetDays: 730)
        ])
        XCTAssertEqual(job.totalLabels, 5)
        var st = PrintState()
        st.rememberBatch(job)
        let data = try JSONEncoder().encode(st)
        let back = try JSONDecoder().decode(PrintState.self, from: data)
        XCTAssertEqual(back.batch?.totalLabels, 5)
        let legacy = try JSONDecoder().decode(PrintState.self, from: Data(#"{"history":[],"counters":{},"remembered":{},"shifts":{}}"#.utf8))
        XCTAssertNil(legacy.batch)
    }

    func testClearHistoryKeepsCountersAndBatch() {
        var st = PrintState()
        st.setCounter(54, for: "/sablon.kailabel")
        st.record(PrintRecord(templateName: "A", templatePath: "/sablon.kailabel", count: 2, counterStart: 52))
        st.remembered["/sablon.kailabel"] = ["urun": "Bal"]
        let job = BatchJob(rows: [BatchRow(productName: "Bal", count: 3)])
        st.rememberBatch(job)
        st.clearHistory()
        XCTAssertTrue(st.history.isEmpty)
        XCTAssertEqual(st.counter(for: "/sablon.kailabel"), 54)
        XCTAssertEqual(st.remembered["/sablon.kailabel"]?["urun"], "Bal")
        XCTAssertEqual(st.batch, job)
    }

    func testNewPlaceholders() {
        let tz = TimeZone(identifier: "Europe/Istanbul")!
        let date = DateComponents(calendar: Calendar(identifier: .gregorian), timeZone: tz,
                                  year: 2026, month: 11, day: 26, hour: 18, minute: 32).date!
        let ctx = TemplateContext(
            values: ["lot": "L1", "gram": "", "marka": "Kai"],
            counter: 7, date: date, timeZone: tz, sequence: 3, quantity: 12
        )
        XCTAssertEqual(TemplateEngine.resolve("{{saat}}", ctx), "18:32")
        XCTAssertEqual(TemplateEngine.resolve("{{tarih}}", ctx), "26.11.2026")
        XCTAssertEqual(TemplateEngine.resolve("{{skt}}", ctx), "26.11.2026")
        XCTAssertEqual(TemplateEngine.resolve("{{skt+365}}", ctx), "26.11.2027")
        XCTAssertEqual(TemplateEngine.resolve("{{uretim}}", ctx), "26.11.2026")
        XCTAssertEqual(TemplateEngine.resolve("{{uretim-1}}", ctx), "25.11.2026")
        XCTAssertEqual(TemplateEngine.resolve("{{seri:0000}}", ctx), "0007")
        XCTAssertEqual(TemplateEngine.resolve("{{sira}}", ctx), "3")
        XCTAssertEqual(TemplateEngine.resolve("{{sira:00}}", ctx), "03")
        XCTAssertEqual(TemplateEngine.resolve("{{adet}}", ctx), "12")
        let typed = TemplateContext(values: ["skt": "01.01.2030", "uretim": "01.06.2026", "sira": "9", "adet": "4", "agirlik": "850 g", "fiyat": "120", "barkod": "869", "not": "soğuk"], date: date, timeZone: tz)
        XCTAssertEqual(TemplateEngine.resolve("{{skt}}", typed), "01.01.2030")
        XCTAssertEqual(TemplateEngine.resolve("{{uretim}}", typed), "01.06.2026")
        XCTAssertEqual(TemplateEngine.resolve("{{sira}}", typed), "9")
        XCTAssertEqual(TemplateEngine.resolve("{{adet}}", typed), "4")
        XCTAssertEqual(TemplateEngine.resolve("{{agirlik}}", typed), "850 g")
        XCTAssertEqual(TemplateEngine.resolve("{{fiyat}}", typed), "120")
        XCTAssertEqual(TemplateEngine.resolve("{{barkod}}", typed), "869")
        XCTAssertEqual(TemplateEngine.resolve("{{not}}", typed), "soğuk")
        let fallback = TemplateContext(counter: 42, date: date, timeZone: tz)
        XCTAssertEqual(TemplateEngine.resolve("{{sira}}", fallback), "42")
        XCTAssertEqual(TemplateEngine.resolve("{{adet}}", fallback), "")
        XCTAssertEqual(TemplateEngine.resolve("{{lot}}", ctx), "L1")
        XCTAssertEqual(TemplateEngine.resolve("{{gram}}", ctx), "")
        XCTAssertEqual(TemplateEngine.resolve("{{agirlik}}", ctx), "")
        XCTAssertEqual(TemplateEngine.resolve("{{fiyat}}", ctx), "")
        XCTAssertEqual(TemplateEngine.resolve("{{barkod}}", ctx), "")
        XCTAssertEqual(TemplateEngine.resolve("{{marka}}", ctx), "Kai")
        XCTAssertEqual(TemplateEngine.resolve("{{not}}", ctx), "")
        XCTAssertEqual(TemplateEngine.resolve("{{tanimsiz}}", ctx), "{{tanimsiz}}")
        let forced = TemplateContext(date: date, timeZone: tz, dateOffsetDays: 100)
        XCTAssertEqual(TemplateEngine.resolve("{{tarih}}", forced), "06.03.2027")
        XCTAssertEqual(TemplateEngine.resolve("{{skt}}", forced), "26.11.2026")
        XCTAssertEqual(PlaceholderCatalog.tokens.map(\.name), [
            "tarih", "saat", "seri", "sira", "adet", "skt", "uretim",
            "urun", "var", "lot", "gram", "agirlik", "fiyat", "barkod", "marka", "not"
        ])
    }

    func testTextAlignmentOriginX() {
        XCTAssertEqual(TextLayout.originX(alignment: .left, boxWidth: 100, lineWidth: 40), 0)
        XCTAssertEqual(TextLayout.originX(alignment: .center, boxWidth: 100, lineWidth: 40), 30)
        XCTAssertEqual(TextLayout.originX(alignment: .right, boxWidth: 100, lineWidth: 40), 60)
        XCTAssertEqual(TextLayout.originX(alignment: .center, boxWidth: 100, lineWidth: 40) + 20, 50)
        XCTAssertEqual(TextLayout.originX(alignment: .right, boxWidth: 100, lineWidth: 40) + 40, 100)

        XCTAssertEqual(TextLayout.originX(alignment: .left, boxWidth: 100, lineWidth: 140), 0)
        XCTAssertEqual(TextLayout.originX(alignment: .center, boxWidth: 100, lineWidth: 140), -20)
        XCTAssertEqual(TextLayout.originX(alignment: .right, boxWidth: 100, lineWidth: 140), -40)
        XCTAssertEqual(TextLayout.originX(alignment: .center, boxWidth: 100, lineWidth: 140) + 70, 50)
        XCTAssertEqual(TextLayout.originX(alignment: .right, boxWidth: 100, lineWidth: 140) + 140, 100)

        XCTAssertEqual(TextLayout.originX(alignment: .center, boxWidth: 80, lineWidth: 0), 40)
        XCTAssertEqual(TextLayout.originX(alignment: .right, boxWidth: .infinity, lineWidth: 10), 0)
        XCTAssertEqual(TextLayout.originX(alignment: .center, boxWidth: .nan, lineWidth: .nan), 0)
    }

    func testPrintMediaDecodesMissingFieldAsRibbon() throws {
        let legacy = """
        {"density":8,"speed":3,"copies":1,"offsetXmm":0,"offsetYmm":0,"topFirst":true,"useCRLF":true,"gwZeroIsBlack":true,"threshold":128}
        """.data(using: .utf8)!
        let settings = try JSONDecoder().decode(PrintSettings.self, from: legacy)
        XCTAssertEqual(settings.media, .ribbon)
        XCTAssertEqual(settings.density, 8)

        var doc = LabelDocument.newTemplate(name: "Eski")
        let encoded = try LabelFile.encode(doc)
        var object = try JSONSerialization.jsonObject(with: encoded) as! [String: Any]
        var print = object["printSettings"] as! [String: Any]
        print.removeValue(forKey: "media")
        object["printSettings"] = print
        let stripped = try JSONSerialization.data(withJSONObject: object)
        let decoded = try LabelFile.decode(stripped)
        XCTAssertEqual(decoded.printSettings.media, .ribbon)

        doc.printSettings.media = .directThermal
        let round = try LabelFile.decode(LabelFile.encode(doc))
        XCTAssertEqual(round.printSettings.media, .directThermal)
    }

    func testPPLATransferCommandBytesAndOncePerChange() {
        XCTAssertEqual(Array(PrintMedia.directThermal.pplaCommand), [0x02, 0x4B, 0x49, 0x37, 0x30, 0x0D])
        XCTAssertEqual(Array(PrintMedia.ribbon.pplaCommand), [0x02, 0x4B, 0x49, 0x37, 0x31, 0x0D])
        XCTAssertEqual(Array(RawConsoleCommands.pplaDirectThermal.utf8), Array(PrintMedia.directThermal.pplaCommand))
        XCTAssertEqual(Array(RawConsoleCommands.pplaRibbon.utf8), Array(PrintMedia.ribbon.pplaCommand))

        var session = PPLATransferSession()
        let first = session.commandIfNeeded(printerID: "Argox", media: .ribbon)
        XCTAssertEqual(first, PrintMedia.ribbon.pplaCommand)
        XCTAssertEqual(session.commandIfNeeded(printerID: "Argox", media: .ribbon), PrintMedia.ribbon.pplaCommand)
        session.noteSent(printerID: "Argox", media: .ribbon)
        XCTAssertNil(session.commandIfNeeded(printerID: "Argox", media: .ribbon))
        XCTAssertEqual(session.commandIfNeeded(printerID: "Argox", media: .directThermal), PrintMedia.directThermal.pplaCommand)
        session.noteSent(printerID: "Argox", media: .directThermal)
        XCTAssertNil(session.commandIfNeeded(printerID: "Argox", media: .directThermal))
        XCTAssertEqual(session.commandIfNeeded(printerID: "Diger", media: .directThermal), PrintMedia.directThermal.pplaCommand)

        var bitmap = MonoBitmap(width: 16, height: 8)
        bitmap.set(x: 0, y: 0, black: true)
        let setup = PPLAEncoder.Setup(widthDots: 16, heightDots: 8, gapDots: 24, density: 8, speed: 3)
        let graphic = PPLAEncoder().job([(bitmap, 1)], setup: setup)
        XCTAssertEqual(graphic, goldenPPLA16x8())
        let prefixed = PPLATransferSession.prefix(graphic, with: PrintMedia.directThermal.pplaCommand)
        XCTAssertEqual(Data(prefixed.prefix(6)), PrintMedia.directThermal.pplaCommand)
        XCTAssertEqual(Data(prefixed.dropFirst(6)), graphic)
        XCTAssertFalse(graphic.starts(with: Data([0x02, 0x4B])))
    }

    func testPPLAStopPositionOffLeavesJobUnchangedAndOnPrefixesCommand() throws {
        var bitmap = MonoBitmap(width: 16, height: 8)
        bitmap.set(x: 0, y: 0, black: true)
        let setup = PPLAEncoder.Setup(widthDots: 16, heightDots: 8, gapDots: 24, density: 8, speed: 3)
        let graphic = PPLAEncoder().job([(bitmap, 1)], setup: setup)
        XCTAssertEqual(graphic, goldenPPLA16x8())

        let off = QueueShift()
        XCTAssertFalse(off.tearEnabled)
        XCTAssertNil(off.stopCommand)
        XCTAssertEqual(PPLAStopPosition.prefix(graphic, enabled: false, extraMM: 10, labelHeightMM: 30), graphic)
        XCTAssertEqual(PPLAStopPosition.prefix(graphic, enabled: off.tearEnabled, extraMM: off.tearMM, labelHeightMM: 30), graphic)
        XCTAssertEqual(PPLAStopPosition.setupBlock(enabled: false, extraMM: 10, labelHeightMM: 30), Data())

        let on = QueueShift(tearEnabled: true, tearMM: 25.4)
        let command = try XCTUnwrap(on.stopCommand)
        XCTAssertEqual(Array(command), [0x02, 0x66, 0x33, 0x32, 0x30, 0x0D])
        let heightMM = Units.mm(8, dpi: 203)
        let graphicTearSetup = PPLAStopPosition.setupBlock(enabled: true, extraMM: 25.4, labelHeightMM: heightMM)
        let prefixed = PPLAStopPosition.prefix(graphic, enabled: true, extraMM: 25.4, heightDots: 8, dpi: 203)
        XCTAssertEqual(graphic, goldenPPLA16x8())
        XCTAssertTrue(prefixed.starts(with: Data("\u{02}IAFKLBL\r".utf8)))
        XCTAssertFalse(prefixed.starts(with: command))
        let terminator = Data("FFFF\r".utf8)
        let labelStart = Data([0x02, 0x4C, 0x0D])
        let ffff = try XCTUnwrap(prefixed.range(of: terminator))
        let firstL = try XCTUnwrap(prefixed.range(of: labelStart))
        XCTAssertEqual(Data(prefixed[ffff.upperBound..<firstL.lowerBound]), graphicTearSetup)
        XCTAssertEqual(Data(prefixed.suffix(from: firstL.lowerBound)), Data(graphic.suffix(from: graphic.range(of: labelStart)!.lowerBound)))
        XCTAssertEqual(prefixed.count, graphic.count + graphicTearSetup.count)

        let withKI = PPLATransferSession.prefix(prefixed, with: PrintMedia.ribbon.pplaCommand)
        XCTAssertEqual(Data(withKI.prefix(6)), PrintMedia.ribbon.pplaCommand)
        XCTAssertEqual(Data(withKI.dropFirst(6)), prefixed)
        XCTAssertEqual(Data(withKI.dropFirst(6).prefix(Data("\u{02}IAFKLBL\r".utf8).count)), Data("\u{02}IAFKLBL\r".utf8))

        XCTAssertEqual(Array(RawConsoleCommands.pplaStopDefault.utf8), Array(PPLAStopPosition.consoleSetup(value: 220)))
        XCTAssertEqual(Array(RawConsoleCommands.pplaStopPlus1Inch.utf8), Array(PPLAStopPosition.consoleSetup(value: 320)))
        XCTAssertEqual(Array(RawConsoleCommands.pplaStopPlus10mm.utf8), Array(PPLAStopPosition.consoleSetup(extraMM: 10)))
        XCTAssertTrue(RawConsoleCommands.pplaStopDefault.contains("\u{02}n\r\u{02}O0220\r\u{02}f220\r"))
        XCTAssertTrue(RawConsoleCommands.pplaStopPlus10mm.contains("\u{02}n\r\u{02}O0220\r\u{02}f259\r"))
        XCTAssertTrue(RawConsoleCommands.pplaStopPlus1Inch.contains("\u{02}n\r\u{02}O0220\r\u{02}f320\r"))

        let tear = TearTestPattern.pplaJob(shift: on)
        XCTAssertFalse(tear.starts(with: command))
        XCTAssertTrue(tear.starts(with: Data("\u{02}IAFKLBL\r".utf8)))
        let tearSetup = PPLAStopPosition.setupBlock(enabled: true, extraMM: 25.4, heightDots: TearTestPattern.bitmap().height, dpi: 203)
        let tearFFFF = try XCTUnwrap(tear.range(of: terminator))
        let tearL = try XCTUnwrap(tear.range(of: labelStart))
        XCTAssertEqual(Data(tear[tearFFFF.upperBound..<tearL.lowerBound]), tearSetup)
        XCTAssertEqual(tear.range(of: tearSetup, in: tearL.upperBound..<tear.endIndex), nil)
        XCTAssertTrue(String(decoding: tear, as: UTF8.self).contains("Q0001"))
        XCTAssertEqual(String(decoding: tear, as: UTF8.self).components(separatedBy: "Q0001").count - 1, 2)
    }

    func testPPLAStopPositionMillimetreConversionAndLimits() throws {
        XCTAssertEqual(PPLAStopPosition.commandValue(extraMM: 0), 220)
        XCTAssertEqual(PPLAStopPosition.commandValue(extraMM: 25.4), 320)
        XCTAssertEqual(PPLAStopPosition.commandValue(extraMM: 10), 259)
        XCTAssertEqual(PPLAStopPosition.commandValue(extraMM: -4), 220)
        XCTAssertEqual(PPLAStopPosition.commandValue(extraMM: 80), PPLAStopPosition.commandValue(extraMM: 50))
        XCTAssertEqual(PPLAStopPosition.clampMM(80), 50, accuracy: 0.000_1)
        XCTAssertEqual(PPLAStopPosition.clampMM(-1), 0, accuracy: 0.000_1)
        XCTAssertEqual(PPLAStopPosition.clampMM(10.0), 10.0, accuracy: 0.000_1)
        XCTAssertEqual(PPLAStopPosition.clampMM(10.1), 10.1, accuracy: 0.000_1)
        XCTAssertEqual(PPLAStopPosition.clampMM(10.14), 10.1, accuracy: 0.000_1)
        XCTAssertEqual(PPLAStopPosition.clampMM(10.16), 10.2, accuracy: 0.000_1)
        XCTAssertEqual(PPLAStopPosition.commandValue(extraMM: 10.1), 260)
        XCTAssertLessThanOrEqual(PPLAStopPosition.commandValue(extraMM: 50), 999)
        XCTAssertGreaterThanOrEqual(PPLAStopPosition.commandValue(extraMM: 0), 220)

        XCTAssertEqual(Array(PPLAStopPosition.command(extraMM: 0)), [0x02, 0x66, 0x32, 0x32, 0x30, 0x0D])
        XCTAssertEqual(Array(PPLAStopPosition.command(extraMM: 10)), [0x02, 0x66, 0x32, 0x35, 0x39, 0x0D])

        let old = try JSONDecoder().decode(QueueShift.self, from: Data(#"{"xMM":23,"yMM":0}"#.utf8))
        XCTAssertFalse(old.tearEnabled)
        XCTAssertEqual(old.tearMM, 0, accuracy: 0.000_1)
        XCTAssertNil(old.stopCommand)

        var state = PrintState()
        state.setShift(QueueShift(tearEnabled: true, tearMM: 10), for: "Argox")
        XCTAssertEqual(state.shift(for: "Argox")?.tearEnabled, true)
        XCTAssertEqual(state.shift(for: "Argox")?.tearMM ?? -1, 10, accuracy: 0.000_1)
        state.setShift(QueueShift(), for: "Argox")
        XCTAssertNil(state.shift(for: "Argox"))
    }

    func testPPLATearOffDisabledLeavesGraphicJobByteIdentical() throws {
        var bitmap = MonoBitmap(width: 16, height: 8)
        bitmap.set(x: 0, y: 0, black: true)
        let setup = PPLAEncoder.Setup(widthDots: 16, heightDots: 8, gapDots: 24, density: 8, speed: 3)
        let graphic = PPLAEncoder().job([(bitmap, 1), (bitmap, 1)], setup: setup)
        let off = PPLAStopPosition.prefix(graphic, enabled: false, extraMM: 20, labelHeightMM: 140)
        XCTAssertEqual(off, graphic)
        XCTAssertEqual(PPLAStopPosition.setupBlock(enabled: false, extraMM: 20, labelHeightMM: 140), Data())
        XCTAssertNil(off.range(of: PPLAStopPosition.imperialUnitsCommand))
        XCTAssertNil(off.range(of: PPLAStopPosition.startOfPrintCommand))
        XCTAssertNil(off.range(of: PPLAStopPosition.tearOffModeCommand))
        XCTAssertNil(off.range(of: PPLAStopPosition.gapSensingCommand))
        XCTAssertFalse(String(decoding: off, as: UTF8.self).contains("M1200"))
        let placedOff = TearTestPattern.pplaJob(shift: QueueShift())
        XCTAssertEqual(placedOff, TearTestPattern.pplaJob(shift: QueueShift(tearEnabled: false, tearMM: 20)))
        XCTAssertNil(placedOff.range(of: PPLAStopPosition.imperialUnitsCommand))
        XCTAssertNil(placedOff.range(of: PPLAStopPosition.command(extraMM: 20)))
    }

    func testPPLATearOffSetupSitsOnceAfterDownloadBeforeFirstLabel() throws {
        let bitmap = TearTestPattern.bitmap(widthMM: 100, heightMM: 140, dpi: 203)
        let encoderSetup = PPLAEncoder.Setup(
            widthDots: bitmap.width,
            heightDots: bitmap.height,
            gapDots: Units.dots(3, dpi: 203),
            density: 8,
            speed: 3
        )
        let graphic = PPLAEncoder().job([(bitmap, 1), (bitmap, 1)], setup: encoderSetup)
        let extraMM = 5.0
        let applied = PPLAStopPosition.prefix(graphic, enabled: true, extraMM: extraMM, labelHeightMM: 140)
        let block = PPLAStopPosition.setupBlock(enabled: true, extraMM: extraMM, labelHeightMM: 140)
        XCTAssertEqual(
            Array(block),
            Array(PPLAStopPosition.imperialUnitsCommand)
                + Array(PPLAStopPosition.startOfPrintCommand)
                + Array(PPLAStopPosition.maximumLabelLengthCommand(labelHeightMM: 140))
                + Array(PPLAStopPosition.tearOffModeCommand)
                + Array(PPLAStopPosition.gapSensingCommand)
                + Array(PPLAStopPosition.command(extraMM: extraMM))
        )
        XCTAssertEqual(String(decoding: block, as: UTF8.self), "\u{02}n\r\u{02}O0220\r\u{02}M1654\r\u{02}V0\r\u{02}c0000\r\u{02}f240\r")

        let terminator = Data("FFFF\r".utf8)
        let labelStart = Data([0x02, 0x4C, 0x0D])
        let firstFFFF = try XCTUnwrap(applied.range(of: terminator))
        let firstL = try XCTUnwrap(applied.range(of: labelStart))
        XCTAssertLessThan(firstFFFF.upperBound, firstL.lowerBound)
        XCTAssertEqual(Data(applied[firstFFFF.upperBound..<firstL.lowerBound]), block)
        XCTAssertNil(applied.range(of: block, in: applied.startIndex..<firstFFFF.upperBound))
        XCTAssertNil(applied.range(of: block, in: firstL.upperBound..<applied.endIndex))
        XCTAssertEqual(countOccurrences(of: labelStart, in: applied), 2)
        XCTAssertEqual(countOccurrences(of: block, in: applied), 1)

        let withKI = PPLATransferSession.prefix(applied, with: PrintMedia.directThermal.pplaCommand)
        XCTAssertEqual(Data(withKI.prefix(6)), PrintMedia.directThermal.pplaCommand)
        XCTAssertEqual(Data(withKI.dropFirst(6)), applied)
        XCTAssertFalse(withKI.starts(with: PrintMedia.ribbon.pplaCommand))

        let tear = TearTestPattern.pplaJob(
            widthMM: 100,
            heightMM: 140,
            shift: QueueShift(tearEnabled: true, tearMM: extraMM)
        )
        let tearBlock = PPLAStopPosition.setupBlock(
            enabled: true,
            extraMM: extraMM,
            heightDots: bitmap.height,
            dpi: 203
        )
        let tearFFFF = try XCTUnwrap(tear.range(of: terminator))
        let tearL = try XCTUnwrap(tear.range(of: labelStart))
        XCTAssertEqual(Data(tear[tearFFFF.upperBound..<tearL.lowerBound]), tearBlock)
        XCTAssertEqual(countOccurrences(of: tearBlock, in: tear), 1)
        XCTAssertTrue(tear.starts(with: Data("\u{02}IAFKLBL\r".utf8)))
    }

    func testPPLAMaximumLabelLengthForFieldHeights() {
        XCTAssertEqual(PPLAStopPosition.maximumLabelLengthValue(labelHeightMM: 30), 1200)
        XCTAssertEqual(PPLAStopPosition.maximumLabelLengthValue(labelHeightMM: 100), 1200)
        XCTAssertEqual(PPLAStopPosition.maximumLabelLengthValue(labelHeightMM: 140), 1654)
        XCTAssertEqual(PPLAStopPosition.maximumLabelLengthValue(labelHeightMM: 150), 1772)
        XCTAssertEqual(PPLAStopPosition.maximumLabelLengthValue(labelHeightMM: 900), 9999)
        XCTAssertEqual(
            String(decoding: PPLAStopPosition.maximumLabelLengthCommand(labelHeightMM: 30), as: UTF8.self),
            "\u{02}M1200\r"
        )
        XCTAssertEqual(
            String(decoding: PPLAStopPosition.maximumLabelLengthCommand(labelHeightMM: 100), as: UTF8.self),
            "\u{02}M1200\r"
        )
        XCTAssertEqual(
            String(decoding: PPLAStopPosition.maximumLabelLengthCommand(labelHeightMM: 140), as: UTF8.self),
            "\u{02}M1654\r"
        )
        XCTAssertEqual(
            String(decoding: PPLAStopPosition.maximumLabelLengthCommand(labelHeightMM: 150), as: UTF8.self),
            "\u{02}M1772\r"
        )
        XCTAssertEqual(
            String(decoding: PPLAStopPosition.maximumLabelLengthCommand(labelHeightMM: 900), as: UTF8.self),
            "\u{02}M9999\r"
        )
        XCTAssertEqual(
            PPLAStopPosition.maximumLabelLengthValue(heightDots: Units.dots(150, dpi: 203), dpi: 203),
            1772
        )
        XCTAssertGreaterThan(PPLAStopPosition.commandValue(extraMM: 5), PPLAStopPosition.startOfPrintValue)
        XCTAssertEqual(PPLAStopPosition.commandValue(extraMM: 5), 240)
        XCTAssertEqual(PPLAStopPosition.commandValue(extraMM: 20), 299)
    }

    func testCargoTearTestUsesCargoDocumentNotSampleRibbon() throws {
        let sample = LabelDocument.sample()
        XCTAssertEqual(sample.printSettings.media, .ribbon)
        XCTAssertEqual(sample.widthMM, 100)
        XCTAssertEqual(sample.heightMM, 50)

        var cargo = CargoConverter.emptyDocument(preset: .shipping100x100)
        cargo.printSettings.media = .directThermal
        XCTAssertEqual(cargo.widthMM, 100)
        XCTAssertEqual(cargo.heightMM, 100)
        XCTAssertEqual(cargo.printSettings.media, .directThermal)

        let active = ActivePrintDocument.resolve(cargoMode: true, document: sample, cargoDocument: cargo)
        XCTAssertEqual(active.widthMM, cargo.widthMM)
        XCTAssertEqual(active.heightMM, cargo.heightMM)
        XCTAssertEqual(active.dpi, cargo.dpi)
        XCTAssertEqual(active.printSettings.media, .directThermal)
        XCTAssertNotEqual(active.printSettings.media, sample.printSettings.media)
        XCTAssertNotEqual(active.heightMM, sample.heightMM)

        let design = ActivePrintDocument.resolve(cargoMode: false, document: sample, cargoDocument: cargo)
        XCTAssertEqual(design.printSettings.media, .ribbon)
        XCTAssertEqual(design.heightMM, sample.heightMM)

        let cargo140 = CargoConverter.emptyDocument(preset: .shipping100x140)
        let active140 = ActivePrintDocument.resolve(cargoMode: true, document: sample, cargoDocument: cargo140)
        XCTAssertEqual(active140.heightMM, 140)
        XCTAssertEqual(active140.printSettings.media, .directThermal)

        let shift = QueueShift(tearEnabled: true, tearMM: 5)
        let bitmap = TearTestPattern.bitmap(widthMM: active.widthMM, heightMM: active.heightMM, dpi: active.dpi)
        XCTAssertEqual(bitmap.width, Units.dots(100, dpi: 203))
        XCTAssertEqual(bitmap.height, Units.dots(100, dpi: 203))
        XCTAssertNotEqual(bitmap.height, Units.dots(sample.heightMM, dpi: sample.dpi))

        var job = PPLAEncoder().job(
            [(bitmap, 1), (bitmap, 1)],
            setup: PPLAEncoder.Setup(
                widthDots: bitmap.width,
                heightDots: bitmap.height,
                gapDots: active.gapDots,
                density: active.printSettings.density,
                speed: active.printSettings.speed
            )
        )
        job = PPLAStopPosition.prefix(job, enabled: shift.tearEnabled, extraMM: shift.tearMM, labelHeightMM: active.heightMM)
        job = PPLATransferSession.prefix(job, with: active.printSettings.media.pplaCommand)

        XCTAssertEqual(Data(job.prefix(6)), PrintMedia.directThermal.pplaCommand)
        XCTAssertNotEqual(Data(job.prefix(6)), PrintMedia.ribbon.pplaCommand)
        XCTAssertEqual(Data(job.dropFirst(6).prefix(Data("\u{02}IAFKLBL\r".utf8).count)), Data("\u{02}IAFKLBL\r".utf8))

        let block = PPLAStopPosition.setupBlock(enabled: true, extraMM: 5, labelHeightMM: 100)
        XCTAssertTrue(String(decoding: block, as: UTF8.self).contains("M1200"))
        let terminator = Data("FFFF\r".utf8)
        let labelStart = Data([0x02, 0x4C, 0x0D])
        let firstFFFF = try XCTUnwrap(job.range(of: terminator))
        let firstL = try XCTUnwrap(job.range(of: labelStart))
        XCTAssertEqual(Data(job[firstFFFF.upperBound..<firstL.lowerBound]), block)

        let sampleWouldSend = PPLATransferSession.prefix(
            TearTestPattern.pplaJob(document: sample, shift: shift),
            with: sample.printSettings.media.pplaCommand
        )
        XCTAssertEqual(Data(sampleWouldSend.prefix(6)), PrintMedia.ribbon.pplaCommand)

        let cargoJob = PPLATransferSession.prefix(
            TearTestPattern.pplaJob(document: active140, shift: shift),
            with: active140.printSettings.media.pplaCommand
        )
        XCTAssertEqual(Data(cargoJob.prefix(6)), PrintMedia.directThermal.pplaCommand)
        XCTAssertTrue(String(decoding: cargoJob, as: UTF8.self).contains("M1654"))
        XCTAssertNil(cargoJob.range(of: PrintMedia.ribbon.pplaCommand))
    }

    private func countOccurrences(of needle: Data, in haystack: Data) -> Int {
        guard !needle.isEmpty else { return 0 }
        var count = 0
        var search = haystack.startIndex..<haystack.endIndex
        while let found = haystack.range(of: needle, in: search) {
            count += 1
            search = found.upperBound..<haystack.endIndex
        }
        return count
    }

    func testPDFImportDefaultsAndShippingFit() throws {
        let pdf = Data("%PDF-1.4\n".utf8)
        let imported = ImageContent.imported(pdf)
        XCTAssertEqual(imported.tone, .threshold)
        XCTAssertFalse(imported.printAllPages)
        XCTAssertFalse(imported.cropToContent)
        XCTAssertFalse(imported.quarterTurn)
        XCTAssertEqual(imported.pageIndex, 0)

        let legacy = #"{"data":"JVBERi0=","threshold":140}"#.data(using: .utf8)!
        let decoded = try JSONDecoder().decode(ImageContent.self, from: legacy)
        XCTAssertEqual(decoded.tone, .threshold)
        XCTAssertEqual(decoded.threshold, 140)
        XCTAssertEqual(decoded.pageIndex, 0)

        XCTAssertEqual(Units.dots(100, dpi: 203), 799)
        XCTAssertEqual(Units.dots(150, dpi: 203), 1199)
        let cargo = LabelDocument.cargoTemplate(.shipping100x150)
        XCTAssertEqual(cargo.name, "Kargo etiketi (PDF)")
        XCTAssertEqual(cargo.widthMM, 100)
        XCTAssertEqual(cargo.heightMM, 150)
        XCTAssertEqual(cargo.widthDots, 799)
        XCTAssertEqual(cargo.heightDots, 1199)
        XCTAssertEqual(cargo.printSettings.media, .ribbon)
        XCTAssertEqual(LabelDocument.cargoTemplate(.shipping100x100).widthDots, 799)
        XCTAssertEqual(LabelDocument.cargoTemplate(.shipping100x100).heightDots, 799)
        XCTAssertEqual(LabelSizePreset.matching(widthMM: 100, heightMM: 150)?.id, "100x150")
        XCTAssertEqual(LabelSizePreset.matching(widthMM: 100, heightMM: 100)?.id, "100x100")
        XCTAssertTrue(LabelSizePreset.shipping(widthMM: 100, heightMM: 150))
        XCTAssertFalse(LabelSizePreset.shipping(widthMM: 50, heightMM: 50))

        let landscape = PDFPlacement.prefersQuarterTurn(
            page: PDFPlacement.Size(width: 150, height: 100),
            label: PDFPlacement.Size(width: 100, height: 150)
        )
        XCTAssertTrue(landscape)
        XCTAssertFalse(PDFPlacement.prefersQuarterTurn(
            page: PDFPlacement.Size(width: 100, height: 150),
            label: PDFPlacement.Size(width: 100, height: 150)
        ))
        let fitted = PDFPlacement.fit(
            source: PDFPlacement.Size(width: 200, height: 100),
            into: PDFPlacement.Size(width: 100, height: 200)
        )
        XCTAssertEqual(fitted.width, 100, accuracy: 0.001)
        XCTAssertEqual(fitted.height, 50, accuracy: 0.001)
        XCTAssertEqual(fitted.x, 0, accuracy: 0.001)
        XCTAssertEqual(fitted.y, 75, accuracy: 0.001)

        let frame = PDFPlacement.frame(
            pageMM: PDFPlacement.Size(width: 210, height: 297),
            labelMM: PDFPlacement.Size(width: 100, height: 150),
            cargoLabel: true
        )
        XCTAssertEqual(frame, MMRect(x: 0, y: 0, width: 100, height: 150))
        XCTAssertEqual(PDFPlacement.pages(count: 3, selected: 9, allPages: false), [2])
        XCTAssertEqual(PDFPlacement.pages(count: 3, selected: 1, allPages: true), [0, 1, 2])
        XCTAssertEqual(PDFPlacement.pages(count: 1, selected: 0, allPages: true), [0])
    }

    /// 16×8, sol üst piksel siyah. Grafik gövdesi bu baytlardan sapmamalı.
    private func goldenPPLA16x8() -> Data {
        var text = "\u{02}IAFKLBL\r"
        text += String(repeating: "80020000", count: 7)
        text += "80028000"
        text += "FFFF\r"
        text += "\u{02}L\rD11\rH10\rPE\r1Y1100000000000KLBL\rQ0001\rE\r"
        return Data(text.utf8)
    }
}
