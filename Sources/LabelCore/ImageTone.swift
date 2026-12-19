import Foundation

/// 8-bit gri (0 = siyah, 255 = beyaz) → 1-bit görünüm. Baskı yolu yine etiketin son eşiği; burada 0/255 üretilir.
public enum GrayTone {
    public static func threshold(_ pixels: [UInt8], level: UInt8) -> [UInt8] {
        pixels.map { $0 < level ? 0 : 255 }
    }

    /// Floyd–Steinberg. `level` altı siyah. Hata komşu piksellere yayılır.
    public static func floydSteinberg(_ pixels: [UInt8], width: Int, height: Int, level: UInt8) -> [UInt8] {
        guard width > 0, height > 0, pixels.count == width * height else { return pixels }
        var buf = pixels.map { Int($0) }
        var out = [UInt8](repeating: 255, count: pixels.count)
        for y in 0..<height {
            for x in 0..<width {
                let i = y * width + x
                let old = buf[i]
                let new = old < Int(level) ? 0 : 255
                out[i] = UInt8(new)
                let err = old - new
                spread(&buf, width: width, height: height, x: x + 1, y: y, err: err, num: 7)
                spread(&buf, width: width, height: height, x: x - 1, y: y + 1, err: err, num: 3)
                spread(&buf, width: width, height: height, x: x, y: y + 1, err: err, num: 5)
                spread(&buf, width: width, height: height, x: x + 1, y: y + 1, err: err, num: 1)
            }
        }
        return out
    }

    private static func spread(_ buf: inout [Int], width: Int, height: Int, x: Int, y: Int, err: Int, num: Int) {
        guard x >= 0, y >= 0, x < width, y < height else { return }
        let i = y * width + x
        buf[i] = min(255, max(0, buf[i] + err * num / 16))
    }
}

public enum ImageKind {
    public static func isPDF(_ data: Data) -> Bool {
        data.starts(with: Data("%PDF".utf8))
    }

    public static func isSVG(_ data: Data) -> Bool {
        let head = data.prefix(256)
        guard let text = String(data: head, encoding: .utf8)?.lowercased() else { return false }
        return text.contains("<svg")
    }

    public static func isPNG(_ data: Data) -> Bool {
        data.starts(with: Data([0x89, 0x50, 0x4E, 0x47]))
    }

    public static func isJPEG(_ data: Data) -> Bool {
        data.starts(with: Data([0xFF, 0xD8, 0xFF]))
    }

    public static func isTIFF(_ data: Data) -> Bool {
        data.starts(with: Data([0x49, 0x49, 0x2A, 0x00])) || data.starts(with: Data([0x4D, 0x4D, 0x00, 0x2A]))
    }

    public static func isRasterImage(_ data: Data) -> Bool {
        isPNG(data) || isJPEG(data) || isTIFF(data)
    }

    public static func isCargoSource(_ data: Data) -> Bool {
        isPDF(data) || isRasterImage(data)
    }
}

/// Sıkıştırmasız gri PNG. Test ve küçük logo üretimi için; macOS kodlayıcısına bağlı değil.
public enum PNGWriter {
    public static func encodeGray(pixels: [UInt8], width: Int, height: Int) -> Data? {
        guard width > 0, height > 0, pixels.count == width * height else { return nil }
        var raw = Data()
        raw.reserveCapacity((width + 1) * height)
        for y in 0..<height {
            raw.append(0)
            raw.append(contentsOf: pixels[(y * width)..<((y + 1) * width)])
        }
        let idat = zlibStore(raw)
        var png = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
        var ihdr = Data()
        ihdr.append(be(UInt32(width)))
        ihdr.append(be(UInt32(height)))
        ihdr.append(contentsOf: [8, 0, 0, 0, 0])
        png.append(chunk("IHDR", ihdr))
        png.append(chunk("IDAT", idat))
        png.append(chunk("IEND", Data()))
        return png
    }

    private static func zlibStore(_ data: Data) -> Data {
        let bytes = [UInt8](data)
        var out = Data([0x78, 0x01])
        var i = 0
        repeat {
            let n = min(65535, bytes.count - i)
            let last = i + n >= bytes.count
            out.append(last ? 1 : 0)
            out.append(UInt8(n & 0xFF))
            out.append(UInt8((n >> 8) & 0xFF))
            let nlen = UInt16(n) ^ 0xFFFF
            out.append(UInt8(nlen & 0xFF))
            out.append(UInt8((nlen >> 8) & 0xFF))
            if n > 0 { out.append(contentsOf: bytes[i..<(i + n)]) }
            i += n
        } while i < bytes.count
        out.append(be(adler32(bytes)))
        return out
    }

    private static func chunk(_ type: String, _ data: Data) -> Data {
        var body = be(UInt32(data.count))
        body.append(contentsOf: Data(type.utf8))
        body.append(data)
        let crc = crc32(Data(type.utf8) + data)
        body.append(be(crc))
        return body
    }

    private static func be(_ v: UInt32) -> Data {
        Data([UInt8((v >> 24) & 0xFF), UInt8((v >> 16) & 0xFF), UInt8((v >> 8) & 0xFF), UInt8(v & 0xFF)])
    }

    private static func adler32(_ bytes: [UInt8]) -> UInt32 {
        var a: UInt32 = 1
        var b: UInt32 = 0
        for byte in bytes {
            a = (a + UInt32(byte)) % 65521
            b = (b + a) % 65521
        }
        return (b << 16) | a
    }

    private static func crc32(_ data: Data) -> UInt32 {
        var c: UInt32 = 0xFFFF_FFFF
        for byte in data {
            c ^= UInt32(byte)
            for _ in 0..<8 {
                let mask: UInt32 = (c & 1) == 1 ? 0xEDB8_8320 : 0
                c = (c >> 1) ^ mask
            }
        }
        return c ^ 0xFFFF_FFFF
    }
}

/// Basit SVG: rect, circle, ellipse, line. Karmaşık path yok; o dosya PNG/PDF olarak eklenir.
public enum SVGRaster {
    public static func luminance(svg: String, width: Int, height: Int) -> [UInt8]? {
        guard width > 0, height > 0 else { return nil }
        guard svg.lowercased().contains("<svg") else { return nil }
        var box = (minX: 0.0, minY: 0.0, w: Double(width), h: Double(height))
        if let vb = attr(svg, "viewBox") {
            let n = numbers(vb)
            if n.count >= 4, n[2] > 0, n[3] > 0 {
                box = (n[0], n[1], n[2], n[3])
            }
        } else {
            if let w = attr(svg, "width").flatMap({ numbers($0).first }), w > 0 { box.w = w }
            if let h = attr(svg, "height").flatMap({ numbers($0).first }), h > 0 { box.h = h }
        }
        var px = [UInt8](repeating: 255, count: width * height)
        guard let re = try? NSRegularExpression(pattern: "<(rect|circle|ellipse|line)\\b([^>]*)/?>", options: [.caseInsensitive]) else {
            return px
        }
        let ns = svg as NSString
        for m in re.matches(in: svg, range: NSRange(location: 0, length: ns.length)) {
            let tag = ns.substring(with: m.range(at: 1)).lowercased()
            let attrs = ns.substring(with: m.range(at: 2))
            let fill = (attr(attrs, "fill") ?? "black").lowercased()
            if fill == "none" { continue }
            let ink: UInt8 = (fill == "white" || fill == "#fff" || fill == "#ffffff") ? 255 : 0
            func mx(_ x: Double) -> Int { Int(((x - box.minX) / box.w * Double(width)).rounded(.down)) }
            func my(_ y: Double) -> Int { Int(((y - box.minY) / box.h * Double(height)).rounded(.down)) }
            switch tag {
            case "rect":
                let x = num(attrs, "x"), y = num(attrs, "y")
                let w = num(attrs, "width"), h = num(attrs, "height")
                fillRect(&px, width: width, height: height, x0: mx(x), y0: my(y), x1: mx(x + w), y1: my(y + h), value: ink)
            case "circle":
                let cx = num(attrs, "cx"), cy = num(attrs, "cy"), r = num(attrs, "r")
                fillEllipse(&px, width: width, height: height, cx: mx(cx), cy: my(cy), rx: max(1, mx(cx + r) - mx(cx)), ry: max(1, my(cy + r) - my(cy)), value: ink)
            case "ellipse":
                let cx = num(attrs, "cx"), cy = num(attrs, "cy")
                let rx = num(attrs, "rx"), ry = num(attrs, "ry")
                fillEllipse(&px, width: width, height: height, cx: mx(cx), cy: my(cy), rx: max(1, mx(cx + rx) - mx(cx)), ry: max(1, my(cy + ry) - my(cy)), value: ink)
            case "line":
                let x1 = mx(num(attrs, "x1")), y1 = my(num(attrs, "y1"))
                let x2 = mx(num(attrs, "x2")), y2 = my(num(attrs, "y2"))
                stroke(&px, width: width, height: height, x0: x1, y0: y1, x1: x2, y1: y2, value: ink)
            default:
                break
            }
        }
        return px
    }

    private static func attr(_ source: String, _ name: String) -> String? {
        let pattern = "\\b\(name)\\s*=\\s*\"([^\"]*)\""
        guard let re = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return nil }
        let ns = source as NSString
        guard let m = re.firstMatch(in: source, range: NSRange(location: 0, length: ns.length)) else { return nil }
        return ns.substring(with: m.range(at: 1))
    }

    private static func num(_ attrs: String, _ name: String) -> Double {
        guard let raw = attr(attrs, name) else { return 0 }
        return numbers(raw).first ?? 0
    }

    private static func numbers(_ raw: String) -> [Double] {
        var out: [Double] = []
        var token = ""
        func flush() {
            let cleaned = token.replacingOccurrences(of: ",", with: ".")
            if let v = Double(cleaned.filter { $0.isNumber || $0 == "." || $0 == "-" }) { out.append(v) }
            token = ""
        }
        for ch in raw {
            if ch == " " || ch == "," || ch == ";" { flush() } else { token.append(ch) }
        }
        flush()
        return out
    }

    private static func fillRect(_ px: inout [UInt8], width: Int, height: Int, x0: Int, y0: Int, x1: Int, y1: Int, value: UInt8) {
        var a = min(x0, x1), b = max(x0, x1)
        var c = min(y0, y1), d = max(y0, y1)
        if b == a { b = a + 1 }
        if d == c { d = c + 1 }
        for y in c..<d where y >= 0 && y < height {
            for x in a..<b where x >= 0 && x < width {
                px[y * width + x] = value
            }
        }
    }

    private static func fillEllipse(_ px: inout [UInt8], width: Int, height: Int, cx: Int, cy: Int, rx: Int, ry: Int, value: UInt8) {
        let rx = max(rx, 1), ry = max(ry, 1)
        for y in (cy - ry)...(cy + ry) where y >= 0 && y < height {
            for x in (cx - rx)...(cx + rx) where x >= 0 && x < width {
                let dx = Double(x - cx) / Double(rx)
                let dy = Double(y - cy) / Double(ry)
                if dx * dx + dy * dy <= 1 { px[y * width + x] = value }
            }
        }
    }

    private static func stroke(_ px: inout [UInt8], width: Int, height: Int, x0: Int, y0: Int, x1: Int, y1: Int, value: UInt8) {
        let steps = max(abs(x1 - x0), abs(y1 - y0), 1)
        for i in 0...steps {
            let t = Double(i) / Double(steps)
            let x = Int((Double(x0) + (Double(x1 - x0) * t)).rounded())
            let y = Int((Double(y0) + (Double(y1 - y0) * t)).rounded())
            if x >= 0, y >= 0, x < width, y < height { px[y * width + x] = value }
        }
    }
}
