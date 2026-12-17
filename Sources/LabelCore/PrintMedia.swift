import Foundation

/// Şablonun baskı türü. Eski dosyalarda alan yoktur; o kayıtlar ribonlu sayılır.
///
/// PPLA sistem ayarı `<STX>KI7n<CR>` (Argox PPLA Programmer's Manual, system setting
/// commands). `n`, `'0'` (direkt termal) veya `'1'` (termal transfer / ribon) ASCII
/// karakteridir. Aynı kılavuzdaki `KI83` örneği `n`'nin ham bayt değil rakam karakteri
/// olduğunu gösterir (`KI83` = 19200 baud). Çerçeve, bu uygulamanın diğer sistem
/// komutlarıyla aynıdır: STX + gövde + CR.
///
/// Direkt termal: `02 4B 49 37 30 0D` (`KI70`).
/// Ribonlu: `02 4B 49 37 31 0D` (`KI71`).
/// Komut yazıcının E2PROM'una yazılır. İş başına değil, bu oturumda o yazıcıya
/// son gönderilenden farklıysa bir kez gider.
public enum PrintMedia: String, Codable, CaseIterable, Sendable {
    case ribbon
    case directThermal

    public var title: String {
        switch self {
        case .ribbon: return "Ribonlu"
        case .directThermal: return "Direkt termal"
        }
    }

    /// `<STX>KI7n<CR>`. Grafik indirmesinden önce, işin en başına eklenir.
    public var pplaCommand: Data {
        let digit: UInt8 = self == .directThermal ? 0x30 : 0x31
        return Data([0x02, 0x4B, 0x49, 0x37, digit, 0x0D])
    }
}

/// Bu uygulama oturumunda, yazıcı kuyruğu başına son gönderilen baskı türü.
/// İlk iş her zaman komut döner. Aynı tür tekrar gönderilmez.
public struct PPLATransferSession: Equatable {
    private var sent: [String: PrintMedia] = [:]

    public init() {}

    /// `nil` ise bu yazıcıya bu tür zaten gitti. Kayıt `noteSent` ile düşer;
    /// başarısız iş bir sonraki denemede komutu yine alır.
    public func commandIfNeeded(printerID: String, media: PrintMedia) -> Data? {
        sent[printerID] == media ? nil : media.pplaCommand
    }

    public mutating func noteSent(printerID: String, media: PrintMedia) {
        sent[printerID] = media
    }

    /// Komutu işin başına koyar. Grafik baytlarına dokunmaz. `command` yoksa iş aynı kalır.
    public static func prefix(_ job: Data, with command: Data?) -> Data {
        guard let command, !command.isEmpty else { return job }
        var out = Data()
        out.reserveCapacity(command.count + job.count)
        out.append(command)
        out.append(job)
        return out
    }
}
