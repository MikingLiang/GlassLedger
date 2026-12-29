import SwiftUI
import SwiftData
import UserNotifications

final class NotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationDelegate()

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        let userInfo = response.notification.request.content.userInfo
        guard let txIDString = userInfo[NotificationService.txIDUserInfoKey] as? String,
              let txID = UUID(uuidString: txIDString) else {
            return
        }

        switch response.actionIdentifier {
        case NotificationService.undoActionID:
            await MainActor.run {
                let context = PersistenceController.sharedContainer.mainContext
                let descriptor = FetchDescriptor<Transaction>(predicate: #Predicate { $0.id == txID })
                if let tx = (try? context.fetch(descriptor))?.first {
                    context.delete(tx)
                    try? context.save()
                    CapturePipeline.reloadWidgets()
                }
            }
        case NotificationService.editActionID, UNNotificationDefaultActionIdentifier:
            await MainActor.run {
                AppRouter.shared.editingTransactionId = txID
            }
        default:
            break
        }
    }
}

@main
struct GlassLedgerApp: App {
    @State private var settings = AppSettings.shared
    @State private var router = AppRouter.shared
    @State private var fxService = FXRateService.shared

    init() {
        UNUserNotificationCenter.current().delegate = NotificationDelegate.shared
        NotificationService.configureCategories(language: AppSettings.shared.language)
    }

    var body: some Scene {
        WindowGroup {
            MainTabView()
                .environment(settings)
                .environment(router)
                .environment(fxService)
                .onOpenURL { url in
                    router.handleDeepLink(url)
                }
                .task {
                    await NotificationService.requestPermissionIfNeeded()
                    await fxService.refreshIfStale()
                }
        }
        .modelContainer(PersistenceController.sharedContainer)
    }
}
