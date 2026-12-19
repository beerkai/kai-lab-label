import Foundation

/// Kargo PDF / görselini yazdırılabilir etikete çevirir. Şablon klasörüne yazmaz.
public enum CargoConverter {
    public static let defaultPreset = LabelSizePreset.shipping100x140
    public static let defaultMedia = PrintMedia.directThermal

    /// Boş kargo işi: 100×140 mm, direkt termal, ribonsuz stok.
    public static func emptyDocument(preset: LabelSizePreset = defaultPreset) -> LabelDocument {
        var doc = LabelDocument.cargoTemplate(preset)
        doc.name = "Kargo"
        doc.printSettings.media = defaultMedia
        return doc
    }

    /// Kırp, gerekirse 90° sola, 2 mm kenar, eşik. Baskı türü direkt termal kalır.
    public static func prepare(
        data: Data,
        name: String,
        content: PDFPlacement.Size,
        pageCount: Int,
        preset: LabelSizePreset = defaultPreset,
        media: PrintMedia = defaultMedia
    ) -> LabelDocument {
        var doc = emptyDocument(preset: preset)
        doc.printSettings.media = media
        var image = ImageContent.imported(data)
        image.cropToContent = true
        image.setPDFRotation(PDFPlacement.cargoRotation(
            content: content,
            label: PDFPlacement.Size(width: preset.widthMM, height: preset.heightMM)
        ))
        image.fitMarginMM = PDFPlacement.cargoMarginMM
        image.tone = .threshold
        image.printAllPages = pageCount > 1
        let title = name.trimmingCharacters(in: .whitespacesAndNewlines)
        doc.name = title.isEmpty ? "Kargo etiketi" : title
        doc.elements = [
            LabelElement(
                name: title.isEmpty ? "Kargo etiketi" : title,
                frame: MMRect(x: 0, y: 0, width: preset.widthMM, height: preset.heightMM),
                content: .image(image)
            )
        ]
        return doc
    }

    /// Ölçüyü değiştirir. Görsel tam sayfa kalır; yön kırpılmış içeriğe göre yeniden seçilir.
    public static func resize(
        _ document: LabelDocument,
        to preset: LabelSizePreset,
        content: PDFPlacement.Size?
    ) -> LabelDocument {
        var doc = document
        doc.widthMM = preset.widthMM
        doc.heightMM = preset.heightMM
        guard let index = doc.elements.firstIndex(where: {
            if case .image = $0.content { return true }
            return false
        }) else { return doc }
        doc.elements[index].frame = MMRect(x: 0, y: 0, width: preset.widthMM, height: preset.heightMM)
        if case .image(var image) = doc.elements[index].content, let content {
            image.setPDFRotation(PDFPlacement.cargoRotation(
                content: content,
                label: PDFPlacement.Size(width: preset.widthMM, height: preset.heightMM)
            ))
            doc.elements[index].content = .image(image)
        }
        return doc
    }
}
