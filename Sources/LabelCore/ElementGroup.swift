import Foundation

/// Grup: aynı `groupID` taşıyan öğeler birlikte taşınır, kilitlenir ve hizalanır.
public enum ElementGroup {
    public static func expanded(_ ids: Set<UUID>, in elements: [LabelElement], includeLocked: Bool) -> Set<UUID> {
        let groups = Set(elements.filter { ids.contains($0.id) }.compactMap(\.groupID))
        guard !groups.isEmpty else { return ids }
        var out = ids
        for el in elements {
            guard let gid = el.groupID, groups.contains(gid) else { continue }
            if !includeLocked && el.isLocked { continue }
            out.insert(el.id)
        }
        return out
    }

    /// En az iki öğe. Yeni grup kimliği; seçili öğelerin eski grubu bırakılır.
    @discardableResult
    public static func group(_ elements: inout [LabelElement], ids: Set<UUID>) -> UUID? {
        let live = ids.filter { id in elements.contains { $0.id == id } }
        guard live.count >= 2 else { return nil }
        let gid = UUID()
        for i in elements.indices where live.contains(elements[i].id) {
            elements[i].groupID = gid
        }
        return gid
    }

    /// Seçili öğelerin grubunu çözer. Gruptaki seçilmemiş üyeler de çözülür.
    public static func ungroup(_ elements: inout [LabelElement], ids: Set<UUID>) {
        let groups = Set(elements.filter { ids.contains($0.id) }.compactMap(\.groupID))
        for i in elements.indices {
            let el = elements[i]
            if ids.contains(el.id) || (el.groupID != nil && groups.contains(el.groupID!)) {
                elements[i].groupID = nil
            }
        }
    }

    /// Kopyalanan öğeler yeni grup kimliği paylaşır; kaynakla aynı grupta kalmaz.
    public static func rekey(_ elements: inout [LabelElement]) {
        var map: [UUID: UUID] = [:]
        for i in elements.indices {
            guard let gid = elements[i].groupID else { continue }
            if map[gid] == nil { map[gid] = UUID() }
            elements[i].groupID = map[gid]
        }
    }
}
