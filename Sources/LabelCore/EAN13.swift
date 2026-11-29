import Foundation

/// EAN-13 kodlayıcı (CoreImage'da EAN-13 üretici yok, o yüzden kendimiz yapıyoruz).
public enum EAN13 {
    private static let L = ["0001101", "0011001", "0010011", "0111101", "0100011",
                            "0110001", "0101111", "0111011", "0110111", "0001011"]
    private static let G = ["0100111", "0110011", "0011011", "0100001", "0011101",
                            "0111001", "0000101", "0010001", "0001001", "0010111"]
    private static let R = ["1110010", "1100110", "1101100", "1000010", "1011100",
                            "1001110", "1010000", "1000100", "1001000", "1110100"]
    /// İlk haneye göre sol 6 hanenin L/G deseni
    private static let parity = ["LLLLLL", "LLGLGG", "LLGGLG", "LLGGGL", "LGLLGG",
                                 "LGGLLG", "LGGGLL", "LGLGLG", "LGLGGL", "LGGLGL"]

    public static func checkDigit(_ digits12: [Int]) -> Int {
        precondition(digits12.count == 12)
        let sum = digits12.enumerated().reduce(0) { acc, p in acc + p.element * (p.offset % 2 == 0 ? 1 : 3) }
        return (10 - sum % 10) % 10
    }

    /// 12 hane verilirse kontrol hanesi eklenir; 13 hane verilirse doğrulanır.
    public static func normalize(_ value: String) -> [Int]? {
        let digits = value.compactMap { $0.wholeNumberValue }
        guard digits.count == value.count else { return nil }
        switch digits.count {
        case 12: return digits + [checkDigit(digits)]
        case 13: return checkDigit(Array(digits.prefix(12))) == digits[12] ? digits : nil
        default: return nil
        }
    }

    /// 95 modül; true = siyah çubuk.
    public static func modules(_ value: String) -> [Bool]? {
        guard let d = normalize(value) else { return nil }
        var s = "101"
        let p = Array(parity[d[0]])
        for i in 1...6 {
            s += p[i - 1] == "L" ? L[d[i]] : G[d[i]]
        }
        s += "01010"
        for i in 7...12 { s += R[d[i]] }
        s += "101"
        return s.map { $0 == "1" }
    }
}
