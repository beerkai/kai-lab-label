import Foundation

/// Yedek klasörü: şablonlar + ürün listesi + uygulama durumu. Zip'i uygulama `ditto` ile sarar.
public enum BackupLayout {
    public static let templatesFolder = "Şablonlar"
    public static let catalogName = "Ürünler.json"
    public static let stateName = "state.json"

    public struct Tree: Equatable {
        public var templates: [(name: String, data: Data)]
        public var catalog: Data?
        public var state: Data?

        public init(templates: [(name: String, data: Data)] = [], catalog: Data? = nil, state: Data? = nil) {
            self.templates = templates
            self.catalog = catalog
            self.state = state
        }

        public static func == (l: Tree, r: Tree) -> Bool {
            l.catalog == r.catalog && l.state == r.state
                && l.templates.map(\.name) == r.templates.map(\.name)
                && l.templates.map(\.data) == r.templates.map(\.data)
        }
    }

    public static func write(_ tree: Tree, to root: URL) throws {
        let fm = FileManager.default
        let folder = root.appendingPathComponent(templatesFolder, isDirectory: true)
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        for item in tree.templates {
            let safe = OutputNaming.sanitize(item.name)
            let url = folder.appendingPathComponent(safe + "." + LabelFile.fileExtension)
            try item.data.write(to: url, options: .atomic)
        }
        if let catalog = tree.catalog {
            try catalog.write(to: root.appendingPathComponent(catalogName), options: .atomic)
        }
        if let state = tree.state {
            try state.write(to: root.appendingPathComponent(stateName), options: .atomic)
        }
    }

    public static func read(from root: URL) throws -> Tree {
        let fm = FileManager.default
        let folder = root.appendingPathComponent(templatesFolder, isDirectory: true)
        var templates: [(String, Data)] = []
        if let urls = try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil) {
            for url in urls where url.pathExtension.lowercased() == LabelFile.fileExtension {
                let data = try Data(contentsOf: url)
                templates.append((url.deletingPathExtension().lastPathComponent, data))
            }
        }
        templates.sort { $0.0.localizedStandardCompare($1.0) == .orderedAscending }
        let catalogURL = root.appendingPathComponent(catalogName)
        let stateURL = root.appendingPathComponent(stateName)
        return Tree(
            templates: templates,
            catalog: fm.fileExists(atPath: catalogURL.path) ? try Data(contentsOf: catalogURL) : nil,
            state: fm.fileExists(atPath: stateURL.path) ? try Data(contentsOf: stateURL) : nil
        )
    }
}
