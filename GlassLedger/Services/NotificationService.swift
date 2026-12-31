import Foundation
import UserNotifications

public enum NotificationService {
    public static let categoryID = "GLASSLEDGER_AUTO_TX"
    public static let undoActionID = "GLASSLEDGER_UNDO_TX"
    public static let editActionID = "GLASSLEDGER_EDIT_TX"
    public static let txIDUserInfoKey = "transactionId"

    public static func configureCategories(language: AppLanguage = AppSettings.shared.language) {
        let l10n = L10n(language)
        let undoAction = UNNotificationAction(
            identifier: undoActionID,
            title: l10n.notificationUndo,
            options: [.destructive]
        )
        let editAction = UNNotificationAction(
            identifier: editActionID,
            title: l10n.notificationEdit,
            options: [.foreground]
        )
        let category = UNNotificationCategory(
            identifier: categoryID,
            actions: [editAction, undoAction],
            intentIdentifiers: [],
            options: []
        )
        UNUserNotificationCenter.current().setNotificationCategories([category])
    }

    public static func requestPermissionIfNeeded() async {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        if settings.authorizationStatus == .notDetermined {
            _ = try? await center.requestAuthorization(options: [.alert, .sound, .badge])
        }
    }

    public static func notifyAutoLogged(
        transaction: Transaction,
        categoryName: String,
        settings: AppSettings = .shared
    ) async {
        guard settings.autoNotify else { return }
        let l10n = settings.l10n
        configureCategories(language: settings.language)

        let content = UNMutableNotificationContent()
        if transaction.amount <= 0 {
            content.title = l10n.notificationMissingAmountTitle(merchant: transaction.merchant)
            content.body = l10n.notificationMissingAmountBody(category: categoryName, method: transaction.paymentMethod)
        } else {
            let formatted = CurrencyFormatter.format(transaction.amount, currency: transaction.currency)
            content.title = l10n.notificationTitle(merchant: transaction.merchant, formattedAmount: formatted)
            content.body = l10n.notificationBody(
                category: categoryName,
                method: transaction.paymentMethod,
                needsReview: transaction.needsReview
            )
        }
        content.sound = .default
        content.categoryIdentifier = categoryID
        content.userInfo = [txIDUserInfoKey: transaction.id.uuidString]

        let request = UNNotificationRequest(
            identifier: "gl-tx-\(transaction.id.uuidString)",
            content: content,
            trigger: nil
        )
        try? await UNUserNotificationCenter.current().add(request)
    }

    public static func notifyQueuedOffline(source: CaptureSource, settings: AppSettings = .shared) async {
        guard settings.autoNotify else { return }
        let content = UNMutableNotificationContent()
        let lang = settings.language
        switch lang {
        case .zhHant:
            content.title = "已暫存記賬（待網路恢復重試）"
            content.body = "來自「\(settings.l10n.sourceName(source))」的付款已安全暫存，開啟 App 後將自動補跑 AI 解析。"
        case .zhHans:
            content.title = "已暂存记账（待网络恢复重试）"
            content.body = "来自「\(settings.l10n.sourceName(source))」的付款已安全暂存，打开 App 后将自动补跑 AI 解析。"
        case .en:
            content.title = "Payment Queued for Retry"
            content.body = "Captured via \(settings.l10n.sourceName(source)). Open GlassLedger when online to complete AI parsing."
        }
        content.sound = .default
        let request = UNNotificationRequest(
            identifier: "gl-queue-\(UUID().uuidString)",
            content: content,
            trigger: nil
        )
        try? await UNUserNotificationCenter.current().add(request)
    }
}
