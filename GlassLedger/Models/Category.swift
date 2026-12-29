import Foundation
import SwiftData

@Model
public final class Category {
    public var id: String = UUID().uuidString
    public var nameZhHant: String = ""
    public var nameZhHans: String = ""
    public var nameEn: String = ""
    public var symbolName: String = "tag.fill"
    public var colorHex: String = "#5E9EFF"
    public var kindRaw: String = TransactionKind.expense.rawValue
    public var sortOrder: Int = 0
    public var isDefault: Bool = false

    public init(
        id: String = UUID().uuidString,
        nameZhHant: String,
        nameZhHans: String,
        nameEn: String,
        symbolName: String,
        colorHex: String,
        kind: TransactionKind = .expense,
        sortOrder: Int = 0,
        isDefault: Bool = false
    ) {
        self.id = id
        self.nameZhHant = nameZhHant
        self.nameZhHans = nameZhHans
        self.nameEn = nameEn
        self.symbolName = symbolName
        self.colorHex = colorHex
        self.kindRaw = kind.rawValue
        self.sortOrder = sortOrder
        self.isDefault = isDefault
    }

    public var kind: TransactionKind {
        get { TransactionKind(rawValue: kindRaw) ?? .expense }
        set { kindRaw = newValue.rawValue }
    }

    public func localizedName(for language: AppLanguage) -> String {
        switch language {
        case .zhHant: return nameZhHant.isEmpty ? nameEn : nameZhHant
        case .zhHans: return nameZhHans.isEmpty ? nameZhHant : nameZhHans
        case .en: return nameEn.isEmpty ? nameZhHant : nameEn
        }
    }
}

public struct CategorySeed: Sendable {
    public let id: String
    public let zhHant: String
    public let zhHans: String
    public let en: String
    public let symbol: String
    public let hex: String
    public let kind: TransactionKind
    public let order: Int

    public static let defaults: [CategorySeed] = [
        // Expenses
        .init(id: "dining", zhHant: "餐飲美食", zhHans: "餐饮美食", en: "Dining", symbol: "fork.knife", hex: "#FF7A59", kind: .expense, order: 0),
        .init(id: "coffee", zhHant: "咖啡飲品", zhHans: "咖啡饮品", en: "Coffee & Drinks", symbol: "cup.and.saucer.fill", hex: "#C58940", kind: .expense, order: 1),
        .init(id: "groceries", zhHant: "超市日用", zhHans: "超市日用", en: "Groceries", symbol: "cart.fill", hex: "#34C759", kind: .expense, order: 2),
        .init(id: "transport", zhHant: "交通出行", zhHans: "交通出行", en: "Transport", symbol: "tram.fill", hex: "#32ADE6", kind: .expense, order: 3),
        .init(id: "shopping", zhHant: "購物消費", zhHans: "购物消费", en: "Shopping", symbol: "bag.fill", hex: "#AF52DE", kind: .expense, order: 4),
        .init(id: "entertainment", zhHant: "休閒娛樂", zhHans: "休闲娱乐", en: "Entertainment", symbol: "gamecontroller.fill", hex: "#FF2D55", kind: .expense, order: 5),
        .init(id: "subscription", zhHant: "數位訂閱", zhHans: "数字订阅", en: "Subscriptions", symbol: "sparkles.rectangle.stack.fill", hex: "#5856D6", kind: .expense, order: 6),
        .init(id: "bills", zhHant: "帳單繳費", zhHans: "账单缴费", en: "Bills & Utilities", symbol: "bolt.fill", hex: "#FFCC00", kind: .expense, order: 7),
        .init(id: "health", zhHant: "醫療健康", zhHans: "医疗健康", en: "Health", symbol: "heart.fill", hex: "#FF3B30", kind: .expense, order: 8),
        .init(id: "travel", zhHant: "旅遊住宿", zhHans: "旅游住宿", en: "Travel", symbol: "airplane", hex: "#00C7BE", kind: .expense, order: 9),
        .init(id: "other", zhHant: "其他支出", zhHans: "其他支出", en: "Other", symbol: "ellipsis.circle.fill", hex: "#8E8E93", kind: .expense, order: 10),
        // Income
        .init(id: "salary", zhHant: "薪資收入", zhHans: "薪资收入", en: "Salary", symbol: "banknote.fill", hex: "#30D158", kind: .income, order: 100),
        .init(id: "bonus", zhHant: "獎金紅包", zhHans: "奖金红包", en: "Bonus & Gift", symbol: "gift.fill", hex: "#FF9F0A", kind: .income, order: 101),
        .init(id: "refund", zhHant: "退款報銷", zhHans: "退款报销", en: "Refund", symbol: "arrow.uturn.backward.circle.fill", hex: "#64D2FF", kind: .income, order: 102),
        .init(id: "other_income", zhHant: "其他收入", zhHans: "其他收入", en: "Other Income", symbol: "plus.circle.fill", hex: "#8E8E93", kind: .income, order: 103)
    ]
}
