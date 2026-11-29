import Foundation

public enum Units {
    /// mm → dot (203 dpi'de 1 mm ≈ 8 dot)
    public static func dots(_ mm: Double, dpi: Int) -> Int {
        Int((mm * Double(dpi) / 25.4).rounded())
    }

    public static func mm(_ dots: Int, dpi: Int) -> Double {
        Double(dots) * 25.4 / Double(dpi)
    }

    /// Punto → dot (1 pt = 1/72 inç)
    public static func dots(pt: Double, dpi: Int) -> Double {
        pt * Double(dpi) / 72.0
    }
}

public extension LabelDocument {
    var widthDots: Int { Units.dots(widthMM, dpi: dpi) }
    var heightDots: Int { Units.dots(heightMM, dpi: dpi) }
    var gapDots: Int { Units.dots(gapMM, dpi: dpi) }
}
