import Foundation
import SwiftData

@Model
public final class PendingCapture {
    public var id: UUID = UUID()
    public var sourceRaw: String = CaptureSource.screenshot.rawValue
    public var rawText: String = ""
    @Attribute(.externalStorage) public var imageData: Data?
    public var merchantHint: String = ""
    public var amountHint: Double?
    public var currencyHint: String = ""
    public var paymentMethodHint: String = ""
    public var retryCount: Int = 0
    public var lastError: String = ""
    public var createdAt: Date = Date()

    public init(
        id: UUID = UUID(),
        source: CaptureSource,
        rawText: String = "",
        imageData: Data? = nil,
        merchantHint: String = "",
        amountHint: Double? = nil,
        currencyHint: String = "",
        paymentMethodHint: String = "",
        retryCount: Int = 0,
        lastError: String = "",
        createdAt: Date = Date()
    ) {
        self.id = id
        self.sourceRaw = source.rawValue
        self.rawText = rawText
        self.imageData = imageData
        self.merchantHint = merchantHint
        self.amountHint = amountHint
        self.currencyHint = currencyHint
        self.paymentMethodHint = paymentMethodHint
        self.retryCount = retryCount
        self.lastError = lastError
        self.createdAt = createdAt
    }

    public var source: CaptureSource {
        get { CaptureSource(rawValue: sourceRaw) ?? .screenshot }
        set { sourceRaw = newValue.rawValue }
    }
}
