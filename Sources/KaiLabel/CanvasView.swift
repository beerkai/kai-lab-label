import SwiftUI
import AppKit
import LabelCore

/// Etiket önizlemesi + seçim/taşıma katmanı.
/// Önizleme her zaman renderer'ın gerçek çıktısıdır (WYSIWYG); üstteki çerçeveler sadece etkileşim içindir.
struct CanvasView: View {
    @EnvironmentObject private var model: EditorModel
    @State private var dragOrigins: [UUID: MMRect] = [:]

    /// Taşırken mm cinsinden yapışma adımı
    private let snapMM = 0.5

    var body: some View {
        GeometryReader { geo in
            let doc = model.document
            let scale = max(0.1, min((geo.size.width - 60) / doc.widthMM, (geo.size.height - 60) / doc.heightMM)) // pt / mm
            let size = CGSize(width: doc.widthMM * scale, height: doc.heightMM * scale)

            ZStack(alignment: .topLeading) {
                previewImage
                    .frame(width: size.width, height: size.height)
                    .onTapGesture { model.selectOnly(nil) }

                guideLayer(scale: scale)
                ForEach(doc.elements.filter { !$0.isHidden }) { el in
                    let selected = model.selectedIDs.contains(el.id)
                    Rectangle()
                        .stroke(
                            selected ? Theme.accent : Theme.textSecondary.opacity(0.35),
                            style: StrokeStyle(lineWidth: selected ? 1.5 : 0.5, dash: selected ? [] : [3, 3])
                        )
                        .background(Theme.labelPaper.opacity(0.001)) // tıklanabilir alan
                        .frame(width: max(4, el.frame.width * scale), height: max(4, el.frame.height * scale))
                        .offset(x: el.frame.x * scale, y: el.frame.y * scale)
                        .onTapGesture {
                            if NSEvent.modifierFlags.contains(.shift) {
                                model.toggleSelect(el.id)
                            } else {
                                model.selectOnly(el.id)
                            }
                        }
                        .gesture(dragGesture(for: el, scale: scale))
                }
            }
            .frame(width: size.width, height: size.height)
            .background(Theme.labelPaper)
            .clipped()
            .shadow(color: Theme.previewShadow, radius: 6, y: 2)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay {
                if doc.elements.isEmpty, LabelSizePreset.shipping(widthMM: doc.widthMM, heightMM: doc.heightMM) {
                    VStack(spacing: Theme.Space.s8) {
                        Image(systemName: "shippingbox")
                            .font(.system(size: 22, weight: .medium))
                            .foregroundStyle(Theme.textSecondary)
                        Text("Kargo etiketi")
                            .font(Theme.Typo.bodySemibold)
                            .foregroundStyle(Theme.textPrimary)
                        Text("PDF veya görseli bırak. Kargo sekmesinde 100×140 hazırlanır.")
                            .font(Theme.Typo.caption)
                            .foregroundStyle(Theme.textSecondary)
                            .multilineTextAlignment(.center)
                    }
                    .padding(Theme.Space.s16)
                    .allowsHitTesting(false)
                }
            }
        }
        .background(Theme.canvasBackground)
        .dropDestination(for: URL.self) { urls, _ in
            model.importDroppedFiles(urls, ontoCanvas: true)
        }
    }

    @ViewBuilder
    private var previewImage: some View {
        if let img = model.showMonoPreview ? model.preview?.monoImage : model.preview?.gray {
            Image(decorative: img, scale: 1)
                .resizable()
                .interpolation(.none)
        } else {
            Theme.labelPaper
        }
    }

    private func guideLayer(scale: Double) -> some View {
        ZStack {
            ForEach(model.guideX, id: \.self) { x in
                Rectangle()
                    .fill(Theme.danger)
                    .frame(width: 1)
                    .offset(x: x * scale)
            }
            ForEach(model.guideY, id: \.self) { y in
                Rectangle()
                    .fill(Theme.danger)
                    .frame(height: 1)
                    .offset(y: y * scale)
            }
        }
        .allowsHitTesting(false)
    }

    private func dragGesture(for el: LabelElement, scale: Double) -> some Gesture {
        DragGesture(minimumDistance: 2)
            .onChanged { value in
                if el.isLocked { return }
                if dragOrigins.isEmpty {
                    dragOrigins = model.prepareDrag(touching: el.id)
                    model.beginMove()
                }
                let dx = value.translation.width / scale
                let dy = value.translation.height / scale
                let allowSnap = !NSEvent.modifierFlags.contains(.option)
                model.applyDrag(origins: dragOrigins, dx: dx, dy: dy, snap: allowSnap)
            }
            .onEnded { _ in
                dragOrigins = [:]
                model.endMove()
            }
        // TODO(TASK-02): köşe tutamaçlarıyla boyutlandırma, ok tuşlarıyla kaydırma, hizalama kılavuzları, yakınlaştırma
    }

    private func snap(_ v: Double) -> Double {
        (v / snapMM).rounded() * snapMM
    }
}
