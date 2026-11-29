import Foundation

/// Ham yazıcı baytlarını satır satır hex olarak yazar. Sanal yazıcı `.hex.txt` için.
public enum HexDump {
    public static func text(_ data: Data, bytesPerLine: Int = 16) -> String {
        let width = max(1, bytesPerLine)
        var lines: [String] = []
        var offset = 0
        while offset < data.count {
            let end = min(offset + width, data.count)
            let chunk = data[offset..<end]
            var hex = ""
            var ascii = ""
            for byte in chunk {
                if !hex.isEmpty { hex += " " }
                hex += byteHex(byte)
                if byte >= 32 && byte < 127 {
                    ascii.append(Character(UnicodeScalar(byte)))
                } else {
                    ascii.append(".")
                }
            }
            let pad = String(repeating: " ", count: (width - chunk.count) * 3)
            lines.append(offsetHex(offset) + "  " + hex + pad + "  " + ascii)
            offset = end
        }
        if lines.isEmpty { return "" }
        return lines.joined(separator: "\n") + "\n"
    }

    private static func byteHex(_ byte: UInt8) -> String {
        let digits = Array("0123456789ABCDEF")
        return String([digits[Int(byte >> 4)], digits[Int(byte & 0x0F)]])
    }

    private static func offsetHex(_ value: Int) -> String {
        var hex = ""
        var rest = value
        for _ in 0..<8 {
            let digits = Array("0123456789ABCDEF")
            hex = String(digits[rest & 0xF]) + hex
            rest >>= 4
        }
        return hex
    }
}
