import AppIntents
import Foundation
import UniformTypeIdentifiers

public struct LogScreenshotIntent: AppIntent {
    public static var title: LocalizedStringResource = "識別付款截圖並記賬"
    public static var description = IntentDescription("搭配輕敲背面兩下或動作按鈕，自動把微信付款、支付寶或任何付款畫面截圖送給 AI 解析記賬。")
    public static var openAppWhenRun: Bool = false

    @Parameter(
        title: "付款截圖 (Screenshot)",
        supportedContentTypes: [.image]
    )
    public var screenshot: IntentFile

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult & ProvidesDialog {
        let context = PersistenceController.sharedContainer.mainContext
        let outcome = await CapturePipeline.ingestScreenshot(
            imageData: screenshot.data,
            context: context
        )
        return .result(dialog: IntentDialog(stringLiteral: outcome.summary))
    }
}
