import Foundation

/// Toplu Bas satırı. Hızlı basım tek satırla aynı yapıdır.
public struct BatchRow: Codable, Equatable, Identifiable {
    public var id: UUID
    public var productName: String
    public var variation: String
    public var count: Int
    public var offsetDays: Int

    public init(id: UUID = UUID(), productName: String = "", variation: String = "", count: Int = 1, offsetDays: Int = 730) {
        self.id = id
        self.productName = productName
        self.variation = variation
        self.count = max(1, count)
        self.offsetDays = offsetDays
    }

    public var labelCount: Int { max(1, count) }
}

public struct BatchJob: Codable, Equatable {
    public var templatePath: String
    public var rows: [BatchRow]

    public init(templatePath: String = "", rows: [BatchRow] = []) {
        self.templatePath = templatePath
        self.rows = rows
    }

    public var totalLabels: Int { rows.reduce(0) { $0 + $1.labelCount } }
}
