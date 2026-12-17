import Foundation
import CoreGraphics

/// Küçük PDF üretimi. Test ve kargo ekran görüntüsü için; dış bağımlılık yok.
public struct PDFBuiltPage {
    public var width: Double
    public var height: Double
    /// `nil` ise CropBox yazılmaz (MediaBox kullanılır).
    public var crop: CGRect?
    public var rotate: Int
    public var stream: String
    public var usesHelvetica: Bool

    public init(width: Double, height: Double, crop: CGRect? = nil, rotate: Int = 0, stream: String, usesHelvetica: Bool = false) {
        self.width = width
        self.height = height
        self.crop = crop
        self.rotate = rotate
        self.stream = stream
        self.usesHelvetica = usesHelvetica
    }
}

public enum PDFBuilder {
    public static func make(_ pages: [PDFBuiltPage]) -> Data {
        makePass(pages)
    }

    /// 100×150 mm kargo görüntüsü. Ekran görüntüsü tuvali için.
    public static func cargoSample() -> Data {
        let width = 100.0 * 72.0 / 25.4
        let height = 150.0 * 72.0 / 25.4
        let stream = """
        0 0 0 RG
        1.4 w
        8 8 \(fmt(width - 16)) \(fmt(height - 16)) re S
        0 0 0 rg
        BT
        /F1 18 Tf
        22 360 Td
        (KARGO) Tj
        /F1 11 Tf
        0 -20 Td
        (100 x 150 mm) Tj
        0 -16 Td
        (PDF) Tj
        ET
        22 78 3 88 re f
        28 78 1.6 88 re f
        33 78 4.5 88 re f
        40 78 1.6 88 re f
        45 78 3 88 re f
        51 78 1.6 88 re f
        56 78 5.5 88 re f
        64 78 1.6 88 re f
        69 78 3.2 88 re f
        75 78 1.6 88 re f
        80 78 4 88 re f
        """
        return make([PDFBuiltPage(width: width, height: height, stream: stream, usesHelvetica: true)])
    }

    private static func makePass(_ pages: [PDFBuiltPage]) -> Data {
        let pages = pages.isEmpty
            ? [PDFBuiltPage(width: 72, height: 72, stream: "")]
            : pages
        var objects: [Data] = []

        func object(_ text: String) -> Data { Data(text.utf8) }

        let kids = (0..<pages.count).map { 3 + $0 * 2 }
        let kidRefs = kids.map { "\($0) 0 R" }.joined(separator: " ")
        objects.append(object("1 0 obj\n<< /Type /Catalog /Pages 2 0 R >>\nendobj\n"))
        objects.append(object("2 0 obj\n<< /Type /Pages /Count \(pages.count) /Kids [\(kidRefs)] >>\nendobj\n"))
        for (index, page) in pages.enumerated() {
            let pageID = kids[index]
            let contentID = pageID + 1
            var payload = Data(page.stream.utf8)
            if payload.isEmpty || payload.last != 0x0A { payload.append(0x0A) }
            var dict = "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 \(fmt(page.width)) \(fmt(page.height))]"
            if let crop = page.crop {
                dict += " /CropBox [\(fmt(Double(crop.minX))) \(fmt(Double(crop.minY))) \(fmt(Double(crop.maxX))) \(fmt(Double(crop.maxY)))]"
            }
            if page.rotate != 0 { dict += " /Rotate \(page.rotate)" }
            dict += " /Contents \(contentID) 0 R"
            if page.usesHelvetica {
                dict += " /Resources << /Font << /F1 << /Type /Font /Subtype /Type1 /BaseFont /Helvetica >> >> >>"
            } else {
                dict += " /Resources << >>"
            }
            dict += " >>"
            objects.append(object("\(pageID) 0 obj\n\(dict)\nendobj\n"))
            var content = Data("\(contentID) 0 obj\n<< /Length \(payload.count) >>\nstream\n".utf8)
            content.append(payload)
            content.append(contentsOf: Data("endstream\nendobj\n".utf8))
            objects.append(content)
        }

        var body = Data("%PDF-1.4\n".utf8)
        var offsets = [0]
        for obj in objects {
            offsets.append(body.count)
            body.append(obj)
        }
        let xrefAt = body.count
        var xref = "xref\n0 \(objects.count + 1)\n0000000000 65535 f \n"
        for offset in offsets.dropFirst() {
            xref += String(format: "%010d 00000 n \n", offset)
        }
        xref += "trailer\n<< /Size \(objects.count + 1) /Root 1 0 R >>\nstartxref\n\(xrefAt)\n%%EOF\n"
        body.append(contentsOf: Data(xref.utf8))
        return body
    }

    private static func fmt(_ value: Double) -> String {
        String(format: "%.4f", value)
    }
}
