import Foundation
import CoreGraphics
import ImageIO
import LabelCore

public extension MonoBitmap {
    /// 1-bit (siyah/beyaz) PNG; `dpi` PNG meta verisine yazılır.
    /// 1-bit yazım başarısız olursa yalnızca 0/255 değerli 8-bit gri PNG'ye düşer.
    func pngData(dpi: Int) -> Data? {
        if let one = oneBitImage(), let data = Self.encodePNG(one, dpi: dpi) { return data }
        if let eight = makeCGImage() { return Self.encodePNG(eight, dpi: dpi) }
        return nil
    }

    private func oneBitImage() -> CGImage? {
        // PNG/CG gri: 1 = beyaz. Bizim bitmap'te 1 = siyah → ters çevir.
        let packed = bytes.map { ~$0 }
        guard let provider = CGDataProvider(data: Data(packed) as CFData) else { return nil }
        return CGImage(
            width: width, height: height,
            bitsPerComponent: 1, bitsPerPixel: 1, bytesPerRow: rowBytes,
            space: CGColorSpaceCreateDeviceGray(),
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue),
            provider: provider, decode: nil,
            shouldInterpolate: false, intent: .defaultIntent
        )
    }

    private static func encodePNG(_ image: CGImage, dpi: Int) -> Data? {
        let out = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(out, "public.png" as CFString, 1, nil) else { return nil }
        let props: [CFString: Any] = [
            kCGImagePropertyDPIWidth: dpi,
            kCGImagePropertyDPIHeight: dpi
        ]
        CGImageDestinationAddImage(dest, image, props as CFDictionary)
        guard CGImageDestinationFinalize(dest) else { return nil }
        return out as Data
    }
}
