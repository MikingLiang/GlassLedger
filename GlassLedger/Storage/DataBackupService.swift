import Foundation
import SwiftData

public struct LedgerBackupPayload: Codable, Sendable {
    public var schemaVersion: Int = 1
    public var exportedAt: Date = Date()
    public var transactions: [TransactionDTO]
    public var categories: [CategoryDTO]
    public var merchantRules: [MerchantRuleDTO]

    public struct TransactionDTO: Codable, Sendable {
        public var id: UUID
        public var amount: Double
        public var currency: String
        public var baseAmountHKD: Double
        public var fxRateToHKD: Double
        public var merchant: String
        public var categoryId: String
        public var paymentMethod: String
        public var kind: String
        public var source: String
        public var status: String
        public var confidence: Double
        public var notes: String
        public var date: Date
        public var createdAt: Date
    }

    public struct CategoryDTO: Codable, Sendable {
        public var id: String
        public var nameZhHant: String
        public var nameZhHans: String
        public var nameEn: String
        public var symbolName: String
        public var colorHex: String
        public var kind: String
        public var sortOrder: Int
        public var isDefault: Bool
    }

    public struct MerchantRuleDTO: Codable, Sendable {
        public var id: UUID
        public var normalizedMerchant: String
        public var displayName: String
        public var categoryId: String
        public var defaultPaymentMethod: String
        public var hitCount: Int
        public var updatedAt: Date
    }
}

@MainActor
public enum DataBackupService {
    public static func exportJSON(context: ModelContext) throws -> Data {
        let txns = try context.fetch(FetchDescriptor<Transaction>(sortBy: [SortDescriptor(\.date, order: .reverse)]))
        let cats = try context.fetch(FetchDescriptor<Category>(sortBy: [SortDescriptor(\.sortOrder)]))
        let rules = try context.fetch(FetchDescriptor<MerchantRule>(sortBy: [SortDescriptor(\.updatedAt, order: .reverse)]))

        let payload = LedgerBackupPayload(
            transactions: txns.map {
                .init(
                    id: $0.id,
                    amount: $0.amount,
                    currency: $0.currency,
                    baseAmountHKD: $0.baseAmountHKD,
                    fxRateToHKD: $0.fxRateToHKD,
                    merchant: $0.merchant,
                    categoryId: $0.categoryId,
                    paymentMethod: $0.paymentMethod,
                    kind: $0.kindRaw,
                    source: $0.sourceRaw,
                    status: $0.statusRaw,
                    confidence: $0.confidence,
                    notes: $0.notes,
                    date: $0.date,
                    createdAt: $0.createdAt
                )
            },
            categories: cats.map {
                .init(
                    id: $0.id,
                    nameZhHant: $0.nameZhHant,
                    nameZhHans: $0.nameZhHans,
                    nameEn: $0.nameEn,
                    symbolName: $0.symbolName,
                    colorHex: $0.colorHex,
                    kind: $0.kindRaw,
                    sortOrder: $0.sortOrder,
                    isDefault: $0.isDefault
                )
            },
            merchantRules: rules.map {
                .init(
                    id: $0.id,
                    normalizedMerchant: $0.normalizedMerchant,
                    displayName: $0.displayName,
                    categoryId: $0.categoryId,
                    defaultPaymentMethod: $0.defaultPaymentMethod,
                    hitCount: $0.hitCount,
                    updatedAt: $0.updatedAt
                )
            }
        )

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(payload)
    }

    @discardableResult
    public static func importJSON(_ data: Data, context: ModelContext) throws -> Int {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let payload = try decoder.decode(LedgerBackupPayload.self, from: data)

        let existingCats = Set((try context.fetch(FetchDescriptor<Category>())).map(\.id))
        for dto in payload.categories where !existingCats.contains(dto.id) {
            context.insert(Category(
                id: dto.id,
                nameZhHant: dto.nameZhHant,
                nameZhHans: dto.nameZhHans,
                nameEn: dto.nameEn,
                symbolName: dto.symbolName,
                colorHex: dto.colorHex,
                kind: TransactionKind(rawValue: dto.kind) ?? .expense,
                sortOrder: dto.sortOrder,
                isDefault: dto.isDefault
            ))
        }

        let existingRules = Set((try context.fetch(FetchDescriptor<MerchantRule>())).map(\.normalizedMerchant))
        for dto in payload.merchantRules where !existingRules.contains(dto.normalizedMerchant) {
            context.insert(MerchantRule(
                id: dto.id,
                normalizedMerchant: dto.normalizedMerchant,
                displayName: dto.displayName,
                categoryId: dto.categoryId,
                defaultPaymentMethod: dto.defaultPaymentMethod,
                hitCount: dto.hitCount,
                updatedAt: dto.updatedAt
            ))
        }

        let existingTxns = Set((try context.fetch(FetchDescriptor<Transaction>())).map(\.id))
        var importedCount = 0
        for dto in payload.transactions where !existingTxns.contains(dto.id) {
            context.insert(Transaction(
                id: dto.id,
                amount: dto.amount,
                currency: dto.currency,
                baseAmountHKD: dto.baseAmountHKD,
                fxRateToHKD: dto.fxRateToHKD,
                merchant: dto.merchant,
                categoryId: dto.categoryId,
                paymentMethod: dto.paymentMethod,
                kind: TransactionKind(rawValue: dto.kind) ?? .expense,
                source: CaptureSource(rawValue: dto.source) ?? .imported,
                status: TransactionStatus(rawValue: dto.status) ?? .confirmed,
                confidence: dto.confidence,
                notes: dto.notes,
                date: dto.date,
                createdAt: dto.createdAt
            ))
            importedCount += 1
        }

        try context.save()
        return importedCount
    }

    public static func exportCSV(context: ModelContext, language: AppLanguage) throws -> String {
        let txns = try context.fetch(FetchDescriptor<Transaction>(sortBy: [SortDescriptor(\.date, order: .reverse)]))
        let cats = try context.fetch(FetchDescriptor<Category>())
        let catMap = Dictionary(uniqueKeysWithValues: cats.map { ($0.id, $0.localizedName(for: language)) })

        let iso = ISO8601DateFormatter()
        var lines: [String] = ["Date,Type,Merchant,Category,Amount,Currency,Amount_HKD,FX_To_HKD,PaymentMethod,Source,Status,Notes"]

        func csvEscape(_ value: String) -> String {
            let escaped = value.replacingOccurrences(of: "\"", with: "\"\"")
            return "\"\(escaped)\""
        }

        for tx in txns {
            let row = [
                csvEscape(iso.string(from: tx.date)),
                csvEscape(tx.kindRaw),
                csvEscape(tx.merchant),
                csvEscape(catMap[tx.categoryId] ?? tx.categoryId),
                String(format: "%.2f", tx.amount),
                csvEscape(tx.currency),
                String(format: "%.2f", tx.baseAmountHKD),
                String(format: "%.6f", tx.fxRateToHKD),
                csvEscape(tx.paymentMethod),
                csvEscape(tx.sourceRaw),
                csvEscape(tx.statusRaw),
                csvEscape(tx.notes)
            ].joined(separator: ",")
            lines.append(row)
        }
        return "\u{FEFF}" + lines.joined(separator: "\n")
    }
}
