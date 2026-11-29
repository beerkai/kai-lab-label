import Foundation

/// "Son baskılar" satırından tekrar basıldığında seri numarası kararı.
/// UI bu tipi kullanır; seçim mantığı burada, test edilebilir.
public enum Reprint {
    /// Kayıtta seri yoksa sorulmaz; varsa kullanıcı her seferinde seçer.
    public enum Action: Equatable {
        /// Alanlar ve adet geri yüklenir, sayaca dokunulmaz.
        case restoreOnly
        /// Kullanıcıya sor: seriye devam mı, aynı serileri bas mı?
        case ask(originalStart: Int)
    }

    public enum SerialChoice: Equatable {
        /// Değerler + adet; seri şablonun güncel sayacından devam eder.
        case continueSeries
        /// Değerler + adet; seri kayıttaki orijinal başlangıçtan başlar.
        case reprintOriginal
    }

    public static func action(for record: PrintRecord) -> Action {
        if let start = record.counterStart { return .ask(originalStart: start) }
        return .restoreOnly
    }

    /// Uygulanacak seri başlangıcı. `nil` = şablonun o anki sayacı kalsın (devam et / seri yok).
    public static func counterStart(record: PrintRecord, choice: SerialChoice) -> Int? {
        switch action(for: record) {
        case .restoreOnly:
            return nil
        case .ask(let original):
            switch choice {
            case .continueSeries: return nil
            case .reprintOriginal: return original
            }
        }
    }
}

public extension PrintRecord {
    /// Bu kayıt bir seri numarasıyla mı basıldı?
    var hasSerial: Bool { counterStart != nil }

    /// Orijinal seri aralığı (`42...53`). Seri yoksa `nil`.
    var serialRange: ClosedRange<Int>? {
        guard let start = counterStart else { return nil }
        return start...(start + max(count, 1) - 1)
    }
}
