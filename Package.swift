// swift-tools-version:5.9
import PackageDescription

var package = Package(
    name: "KaiLabel",
    defaultLocalization: "tr",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "KaiLabel", targets: ["KaiLabel"])
    ],
    targets: [
        // Saf Swift + Foundation: model, birimler, şablon motoru, EAN-13, 1-bit bitmap, PPLB kodlayıcı.
        // macOS API'si KULLANMAZ → Linux'ta da test edilebilir.
        .target(name: "LabelCore"),

        // CoreGraphics / CoreText / CoreImage ile etiketi 203 dpi bitmap'e çizer.
        .target(name: "LabelRender", dependencies: ["LabelCore"]),

        // CUPS (lp / lpstat) üzerinden yazıcıya ham (raw) veri gönderir.
        .target(name: "PrinterKit", dependencies: ["LabelCore"]),

        // SwiftUI uygulaması.
        .executableTarget(
            name: "KaiLabel",
            dependencies: ["LabelCore", "LabelRender", "PrinterKit"]
        ),

        .testTarget(name: "LabelCoreTests", dependencies: ["LabelCore"])
    ]
)

#if os(macOS)
package.targets.append(
    .testTarget(name: "LabelRenderTests", dependencies: ["LabelCore", "LabelRender"])
)
#endif
