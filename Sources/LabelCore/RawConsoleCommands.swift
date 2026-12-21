import Foundation

/// Ham konsol hazır komutları. `PPLBEncoder` bunları üretmez; baytlar olduğu gibi gider.
public enum RawConsoleCommands {
    /// PPLB metin: N, Q, q, A, P. Satır sonu LF.
    public static let pplbMerhaba = "N\nQ400,24\nq400\nA50,50,0,3,1,1,N,\"MERHABA\"\nP1\n"

    /// PPLA: STX L, CR, D22, CR, metin alanı, CR, E, CR.
    public static let pplaMerhaba = "\u{02}L\rD22\r121100000200100MERHABA\rE\r"

    /// `<STX>KI70<CR>`. Direkt termal. Baytlar olduğu gibi gider.
    public static let pplaDirectThermal = String(decoding: PrintMedia.directThermal.pplaCommand, as: UTF8.self)

    /// `<STX>KI71<CR>`. Termal transfer (ribon). Baytlar olduğu gibi gider.
    public static let pplaRibbon = String(decoding: PrintMedia.ribbon.pplaCommand, as: UTF8.self)

    /// Küçük PPLA bitmap. Üretim kodlayıcısıyla aynı (HEX bitişik, `<STX>e` yok).
    public static let pplaBitmapTest = PPLAEncoder.fieldTestJob()

    public static let pplaDiagV1 = PPLAEncoder.diagnosticText(.v1)
    public static let pplaDiagV2 = PPLAEncoder.diagnosticText(.v2)
    public static let pplaDiagV3 = PPLAEncoder.diagnosticText(.v3)
    public static let pplaDiagV4 = PPLAEncoder.diagnosticText(.v4)

    /// 50×50 mm: artı, 1 mm çerçeve, kenar cetveli. Sütun 0; canlı hiza konsolda ayrıca uygulanır.
    public static let alignmentTest = AlignmentPattern.pplaJob()

    /// 104 mm kafa cetveli, sütun 0. Etiket hangi aralığı görüyorsa o numaralar çıkar.
    public static let headWidthTest = HeadWidthPattern.pplaJob()

    /// PPLB yapılandırma dökümü.
    public static let configPPLBU = "U\n"

    /// PPLA yapılandırma dökümü: STX Z CR.
    public static let configPPLAZ = "\u{02}Z\r"

    /// `<STX>n<CR><STX>O0220<CR><STX>f220<CR>`. İnç kipi, baskı tabanı, kılavuz varsayılanı.
    public static let pplaStopDefault = String(decoding: PPLAStopPosition.consoleSetup(value: PPLAStopPosition.baseValue), as: UTF8.self)

    /// `<STX>n<CR><STX>O0220<CR><STX>f259<CR>`. +10 mm (inç kipi, 0,01 inç).
    public static let pplaStopPlus10mm = String(decoding: PPLAStopPosition.consoleSetup(extraMM: 10), as: UTF8.self)

    /// `<STX>n<CR><STX>O0220<CR><STX>f320<CR>`. Kılavuz örneği: sonraki biçimden önce 1 inç geri besleme.
    public static let pplaStopPlus1Inch = String(decoding: PPLAStopPosition.consoleSetup(value: 320), as: UTF8.self)
}
