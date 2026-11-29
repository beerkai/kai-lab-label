import Foundation

public extension LabelDocument {
    /// Uygulama ilk açıldığında gelen örnek şablon.
    static func sample() -> LabelDocument {
        LabelDocument(
            name: "Örnek Etiket",
            widthMM: 100, heightMM: 50, gapMM: 3,
            elements: [
                LabelElement(
                    name: "Çerçeve",
                    frame: MMRect(x: 2, y: 2, width: 96, height: 46),
                    content: .rect(RectContent(thicknessMM: 0.5))
                ),
                LabelElement(
                    name: "Başlık",
                    frame: MMRect(x: 5, y: 5, width: 60, height: 9),
                    content: .text(TextContent(text: "{{urun}}", sizePt: 18, bold: true))
                ),
                LabelElement(
                    name: "Alt satır",
                    frame: MMRect(x: 5, y: 15, width: 60, height: 6),
                    content: .text(TextContent(text: "Üretim: {{tarih}} · ğüşıöçİ", sizePt: 9))
                ),
                LabelElement(
                    name: "Barkod",
                    frame: MMRect(x: 5, y: 24, width: 60, height: 20),
                    content: .barcode(BarcodeContent(value: "KAI-{{seri:0000}}", symbology: .code128))
                ),
                LabelElement(
                    name: "QR",
                    frame: MMRect(x: 70, y: 12, width: 25, height: 25),
                    content: .qr(QRContent(value: "https://kaidept.com"))
                )
            ],
            variables: ["urun": "kai lab. label"],
            fields: [TemplateField(id: "urun", label: "Ürün", kind: .text, defaultValue: "kai lab. label", remember: true, isRequired: true)]
        )
    }

    /// 50 × 50 mm kare bobin örneği. Kütüphane ilk açılışta bununla dolar.
    static func square50() -> LabelDocument {
        LabelDocument(
            name: "Kare 50×50",
            widthMM: 50, heightMM: 50, gapMM: defaultGapMM,
            elements: [
                LabelElement(
                    name: "Çerçeve",
                    frame: MMRect(x: 2, y: 2, width: 46, height: 46),
                    content: .rect(RectContent(thicknessMM: 0.4))
                ),
                LabelElement(
                    name: "Başlık",
                    frame: MMRect(x: 4, y: 5, width: 42, height: 8),
                    content: .text(TextContent(text: "Kare etiket", sizePt: 14, bold: true, alignment: .center))
                ),
                LabelElement(
                    name: "Ölçü",
                    frame: MMRect(x: 4, y: 14, width: 42, height: 5),
                    content: .text(TextContent(text: "50 × 50 mm", sizePt: 9, alignment: .center))
                ),
                LabelElement(
                    name: "QR",
                    frame: MMRect(x: 12.5, y: 22, width: 25, height: 25),
                    content: .qr(QRContent(value: "https://kaidept.com"))
                )
            ]
        )
    }

    /// 50×50 mm. `{{urun}} - {{var}}` ve `T.E.T.T.: {{tarih+730}}`.
    static func chestnutLinden() -> LabelDocument {
        LabelDocument(
            name: "Kestane Ihlamur",
            widthMM: 50, heightMM: 50, gapMM: defaultGapMM,
            elements: [
                LabelElement(
                    name: "Ürün",
                    frame: MMRect(x: 3, y: 8, width: 44, height: 14),
                    content: .text(TextContent(text: "{{urun}} - {{var}}", sizePt: 11, bold: true, alignment: .center))
                ),
                LabelElement(
                    name: "Son kullanma",
                    frame: MMRect(x: 3, y: 26, width: 44, height: 8),
                    content: .text(TextContent(text: "T.E.T.T.: {{tarih+730}}", sizePt: 10, alignment: .center))
                )
            ],
            variables: ["urun": "KESTANE IHLAMUR", "var": "850GR."],
            fields: [
                TemplateField(id: "urun", label: "Ürün", defaultValue: "KESTANE IHLAMUR", remember: true, isRequired: true),
                TemplateField(id: "var", label: "Varyasyon", defaultValue: "850GR.", remember: true)
            ]
        )
    }

    /// 50×50 öğretici. Kullanıcının şablonunun üzerine yazılmaz; yoksa menüden eklenir.
    static func starterGuide() -> LabelDocument {
        LabelDocument(
            name: "Başlangıç rehberi",
            widthMM: 50, heightMM: 50, gapMM: defaultGapMM,
            elements: [
                LabelElement(
                    name: "Başlık",
                    frame: MMRect(x: 2, y: 1.5, width: 46, height: 5),
                    content: .text(TextContent(text: "{{urun}}", sizePt: 11, bold: true, alignment: .center))
                ),
                LabelElement(
                    name: "Varyasyon",
                    frame: MMRect(x: 2, y: 7, width: 46, height: 4),
                    content: .text(TextContent(text: "{{var}}", sizePt: 8, alignment: .center))
                ),
                LabelElement(
                    name: "Son kullanma",
                    frame: MMRect(x: 2, y: 11.5, width: 28, height: 4),
                    content: .text(TextContent(text: "T.E.T.T. {{tarih+730}}", sizePt: 7, alignment: .left))
                ),
                LabelElement(
                    name: "Seri",
                    frame: MMRect(x: 30, y: 11.5, width: 18, height: 4),
                    content: .text(TextContent(text: "No {{seri:0000}}", sizePt: 7, alignment: .right))
                ),
                LabelElement(
                    name: "Barkod",
                    frame: MMRect(x: 3, y: 17, width: 28, height: 16),
                    content: .barcode(BarcodeContent(value: "869000000001", symbology: .ean13, showText: true, textSizePt: 7))
                ),
                LabelElement(
                    name: "QR",
                    frame: MMRect(x: 33, y: 17, width: 14, height: 14),
                    content: .qr(QRContent(value: "{{urun}}", correction: .M))
                ),
                LabelElement(
                    name: "Not",
                    frame: MMRect(x: 2, y: 35, width: 46, height: 12),
                    content: .text(TextContent(text: "Çift süslü parantez değişken olur. Seri her baskıda artar. Barkod ve QR aynı değeri okur.", sizePt: 6, alignment: .center))
                )
            ],
            variables: ["urun": "KESTANE IHLAMUR", "var": "850GR."],
            fields: [
                TemplateField(id: "urun", label: "Ürün", defaultValue: "KESTANE IHLAMUR", remember: true, isRequired: true),
                TemplateField(id: "var", label: "Varyasyon", defaultValue: "850GR.", remember: true)
            ]
        )
    }

    /// Kalibrasyon / ilk baskı testi: kenar çerçevesi + köşe işaretleri + metin.
    static func testPattern(widthMM: Double = 100, heightMM: Double = 50) -> LabelDocument {
        let s = 5.0
        return LabelDocument(
            name: "Test Deseni",
            widthMM: widthMM, heightMM: heightMM, gapMM: 3,
            elements: [
                LabelElement(name: "Kenar", frame: MMRect(x: 0.5, y: 0.5, width: widthMM - 1, height: heightMM - 1),
                             content: .rect(RectContent(thicknessMM: 0.4))),
                LabelElement(name: "Sol üst", frame: MMRect(x: 0, y: 0, width: s, height: s), content: .rect(RectContent(filled: true))),
                LabelElement(name: "Sağ alt", frame: MMRect(x: widthMM - s, y: heightMM - s, width: s, height: s), content: .rect(RectContent(filled: true))),
                LabelElement(name: "Metin", frame: MMRect(x: 8, y: 8, width: widthMM - 16, height: 10),
                             content: .text(TextContent(text: "kai lab. label 🧿 test", sizePt: 16, bold: true, alignment: .center))),
                LabelElement(name: "Türkçe", frame: MMRect(x: 8, y: 20, width: widthMM - 16, height: 7),
                             content: .text(TextContent(text: "ĞÜŞİÖÇ ğüşıöç · \(Int(widthMM))×\(Int(heightMM)) mm", sizePt: 10, alignment: .center))),
                LabelElement(name: "Barkod", frame: MMRect(x: 20, y: 29, width: widthMM - 40, height: heightMM - 35),
                             content: .barcode(BarcodeContent(value: "5901234123457", symbology: .ean13)))
            ]
        )
    }
}
