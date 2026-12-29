import AppIntents
import Foundation

public struct LogApplePayIntent: AppIntent {
    public static var title: LocalizedStringResource = "記錄 Apple Pay 交易"
    public static var description = IntentDescription("搭配 iOS 捷徑「交易 (Transaction)」自動化，刷 Apple Pay 瞬間自動靜默記賬。")
    public static var openAppWhenRun: Bool = false

    @Parameter(title: "金額 (Amount)")
    public var amount: Double

    @Parameter(title: "商家名稱 (Merchant)")
    public var merchant: String

    @Parameter(title: "卡片或帳戶名稱 (Card)")
    public var cardName: String?

    @Parameter(title: "幣別 (Currency，留空自動用預設幣別)")
    public var currency: String?

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult & ProvidesDialog {
        let context = PersistenceController.sharedContainer.mainContext
        let outcome = await CapturePipeline.ingestApplePay(
            amount: amount,
            currency: currency,
            merchant: merchant,
            cardName: cardName,
            context: context
        )
        return .result(dialog: IntentDialog(stringLiteral: outcome.summary))
    }
}
