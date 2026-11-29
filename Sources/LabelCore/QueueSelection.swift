import Foundation

/// Yazıcı kuyruğu seçim kuralı. UI bunu çağırır; CUPS'a dokunmaz (test edilebilir).
public enum QueueSelection {
    /// Argox / OS-214 ailesi. Boşluk, alt çizgi ve tire yok sayılır.
    public static func isArgoxFamily(_ name: String) -> Bool {
        let folded = name.lowercased().filter { $0.isLetter || $0.isNumber }
        return folded.contains("argox") || folded.contains("os214")
    }

    /// Açık kullanıcı seçimi yoksa: Argox/OS-214 varsa o, yoksa sanal yazıcı.
    /// Sistem varsayılanı veya listedeki ilk CUPS kuyruğu seçilmez.
    public static func automatic(cupsNames: [String], virtualID: String) -> String {
        if let hit = cupsNames.first(where: isArgoxFamily) { return hit }
        return virtualID
    }

    /// Yenileme. `explicit == false` otomatik seçimdir (eski sürümün kaydettiği Canon dahil).
    /// Argox varsa ve seçim otomatikse Argox'a geçer. Argox olmayan kuyruk asla otomatik seçilmez.
    /// Açık seçim duruyorsa ve hâlâ listede ise (Argox olmasa da) korunur.
    public static func resolve(cupsNames: [String], virtualID: String, current: String?, explicit: Bool) -> String {
        if explicit, let current, isAvailable(current, cupsNames: cupsNames, virtualID: virtualID) {
            return current
        }
        return automatic(cupsNames: cupsNames, virtualID: virtualID)
    }

    public static func isAvailable(_ queue: String, cupsNames: [String], virtualID: String) -> Bool {
        queue == virtualID || cupsNames.contains(queue)
    }

    /// Gerçek ama Argox olmayan kuyruk: ham PPLB anlamsız çıktı basabilir.
    public static func warnsRawPPLB(queue: String, virtualID: String) -> Bool {
        queue != virtualID && !isArgoxFamily(queue)
    }
}
