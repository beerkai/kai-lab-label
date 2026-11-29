import Foundation

/// Taşıma sırasında kenar ve merkeze yapışma. Option ile kapatılır; ızgara ayrıdır.
public struct SnapOutcome: Equatable {
    public var frame: MMRect
    public var vertical: [Double]
    public var horizontal: [Double]
}

public enum SnapMath {
    /// `gridMM` nil ise ızgara yok. Eşik mm.
    public static func snap(
        proposed: MMRect,
        others: [MMRect],
        labelWidth: Double,
        labelHeight: Double,
        gridMM: Double?,
        threshold: Double = 0.8
    ) -> SnapOutcome {
        let targetsX = axes(others: others.map { ($0.x, $0.width) }, label: labelWidth)
        let targetsY = axes(others: others.map { ($0.y, $0.height) }, label: labelHeight)
        let x = best(
            edges: [proposed.x, proposed.x + proposed.width / 2, proposed.x + proposed.width],
            targets: targetsX,
            grid: gridMM,
            span: labelWidth,
            threshold: threshold
        )
        let y = best(
            edges: [proposed.y, proposed.y + proposed.height / 2, proposed.y + proposed.height],
            targets: targetsY,
            grid: gridMM,
            span: labelHeight,
            threshold: threshold
        )
        var frame = proposed
        frame.x += x.delta
        frame.y += y.delta
        return SnapOutcome(frame: frame, vertical: x.guides, horizontal: y.guides)
    }

    private static func axes(others: [(Double, Double)], label: Double) -> [Double] {
        var t = [0, label / 2, label]
        for (origin, size) in others {
            t.append(origin)
            t.append(origin + size / 2)
            t.append(origin + size)
        }
        return t
    }

    private static func best(edges: [Double], targets: [Double], grid: Double?, span: Double, threshold: Double) -> (delta: Double, guides: [Double]) {
        var bestDelta = 0.0
        var bestAbs = threshold
        var guide: Double?
        for edge in edges {
            for target in targets {
                let d = target - edge
                let a = abs(d)
                if a < bestAbs || (a == bestAbs && guide == nil) {
                    bestAbs = a
                    bestDelta = d
                    guide = target
                }
            }
            if let grid, grid > 0 {
                let snapped = (edge / grid).rounded() * grid
                let d = snapped - edge
                let a = abs(d)
                if a < bestAbs {
                    bestAbs = a
                    bestDelta = d
                    guide = snapped
                }
            }
        }
        _ = span
        return (bestDelta, guide.map { [$0] } ?? [])
    }
}
