import Foundation
import SwiftData

public enum TransactionKind: String, Codable, CaseIterable, Sendable {
    case expense
    case income
}

public enum CaptureSource: String, Codable, CaseIterable, Sendable {
    case applePay
    case screenshot
    case smsEmail
    case manual
    case imported

    public var sfSymbol: String {
        switch self {
        case .applePay: return "apple.logo"
        case .screenshot: return "camera.viewfinder"
        case .smsEmail: return "message.badge.filled.fill"
        case .manual: return "square.and.pencil"
        case .imported: return "tray.and.arrow.down.fill"
        }
    }
}

public enum TransactionStatus: String, Codable, CaseIterable, Sendable {
    case confirmed
    case pendingReview
    case suspectedDuplicate
}

@Model
public final class Transaction {
    public var id: UUID = UUID()
    public var amount: Double = 0
    public var currency: String = "HKD"
    public var baseAmountHKD: Double = 0
    public var fxRateToHKD: Double = 1.0
    public var merchant: String = ""
    public var categoryId: String = "other"
    public var paymentMethod: String = "Apple Pay"
    public var kindRaw: String = TransactionKind.expense.rawValue
    public var sourceRaw: String = CaptureSource.manual.rawValue
    public var statusRaw: String = TransactionStatus.confirmed.rawValue
    public var confidence: Double = 1.0
    public var notes: String = ""
    @Attribute(.externalStorage) public var receiptImageData: Data?
    public var rawPayload: String = ""
    public var date: Date = Date()
    public var createdAt: Date = Date()

    public init(
        id: UUID = UUID(),
        amount: Double,
        currency: String = "HKD",
        baseAmountHKD: Double,
        fxRateToHKD: Double = 1.0,
        merchant: String,
        categoryId: String = "other",
        paymentMethod: String = "Apple Pay",
        kind: TransactionKind = .expense,
        source: CaptureSource = .manual,
        status: TransactionStatus = .confirmed,
        confidence: Double = 1.0,
        notes: String = "",
        receiptImageData: Data? = nil,
        rawPayload: String = "",
        date: Date = Date(),
        createdAt: Date = Date()
    ) {
        self.id = id
        self.amount = (amount * 100).rounded() / 100
        self.currency = currency.uppercased()
        self.baseAmountHKD = (baseAmountHKD * 100).rounded() / 100
        self.fxRateToHKD = fxRateToHKD
        self.merchant = merchant
        self.categoryId = categoryId
        self.paymentMethod = paymentMethod
        self.kindRaw = kind.rawValue
        self.sourceRaw = source.rawValue
        self.statusRaw = status.rawValue
        self.confidence = confidence
        self.notes = notes
        self.receiptImageData = receiptImageData
        self.rawPayload = rawPayload
        self.date = date
        self.createdAt = createdAt
    }

    public var kind: TransactionKind {
        get { TransactionKind(rawValue: kindRaw) ?? .expense }
        set { kindRaw = newValue.rawValue }
    }

    public var source: CaptureSource {
        get { CaptureSource(rawValue: sourceRaw) ?? .manual }
        set { sourceRaw = newValue.rawValue }
    }

    public var status: TransactionStatus {
        get { TransactionStatus(rawValue: statusRaw) ?? .confirmed }
        set { statusRaw = newValue.rawValue }
    }

    public var needsReview: Bool {
        status != .confirmed
    }
}
