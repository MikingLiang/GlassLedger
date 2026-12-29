import AppIntents
import Foundation

public struct LogMessageIntent: AppIntent {
    public static var title: LocalizedStringResource = "識別銀行簡訊／郵件並記賬"
    public static var description = IntentDescription("搭配 iOS 捷徑「訊息 / 電子郵件」自動化，自動解析信用卡或銀行扣款通知並與 Apple Pay 去重。")
    public static var openAppWhenRun: Bool = false

    @Parameter(title: "通知內文 (Message Body)")
    public var messageBody: String

    @Parameter(title: "寄件人／銀行名稱 (Sender)")
    public var sender: String?

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult & ProvidesDialog {
        let context = PersistenceController.sharedContainer.mainContext
        let outcome = await CapturePipeline.ingestMessage(
            text: messageBody,
            sender: sender,
            context: context
        )
        return .result(dialog: IntentDialog(stringLiteral: outcome.summary))
    }
}
