import Foundation
import SwiftData

@Model
public final class MerchantRule {
    public var id: UUID = UUID()
    public var normalizedMerchant: String = ""
    public var displayName: String = ""
    public var categoryId: String = "other"
    public var defaultPaymentMethod: String = ""
    public var hitCount: Int = 1
    public var updatedAt: Date = Date()

    public init(
        id: UUID = UUID(),
        normalizedMerchant: String,
        displayName: String,
        categoryId: String,
        defaultPaymentMethod: String = "",
        hitCount: Int = 1,
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.normalizedMerchant = Self.normalize(normalizedMerchant)
        self.displayName = displayName
        self.categoryId = categoryId
        self.defaultPaymentMethod = defaultPaymentMethod
        self.hitCount = hitCount
        self.updatedAt = updatedAt
    }

    public static func normalize(_ raw: String) -> String {
        let lower = raw
            .folding(options: [.diacriticInsensitive, .widthInsensitive, .caseInsensitive], locale: .current)
            .trimmingCharacters(in: .whitespacesAndNewlines)

        let stripped = lower.unicodeScalars.filter { scalar in
            CharacterSet.alphanumerics.contains(scalar) || (scalar.value >= 0x4E00 && scalar.value <= 0x9FFF)
        }
        return String(String.UnicodeScalarView(stripped))
    }
}
