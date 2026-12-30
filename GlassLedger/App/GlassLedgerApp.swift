import SwiftUI
import SwiftData
import UIKit
import UserNotifications

final class GlassLedgerAppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        NotificationService.configureCategories(language: AppSettings.shared.language)
        return true
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound])
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let userInfo = response.notification.request.content.userInfo
        let actionID = response.actionIdentifier
        let txIDString = userInfo[NotificationService.txIDUserInfoKey] as? String
        let txID = txIDString.flatMap(UUID.init(uuidString:))

        guard let txID else {
            completionHandler()
            return
        }

        DispatchQueue.main.async {
            switch actionID {
            case NotificationService.undoActionID:
                let context = PersistenceController.sharedContainer.mainContext
                let descriptor = FetchDescriptor<Transaction>(predicate: #Predicate { $0.id == txID })
                if let tx = (try? context.fetch(descriptor))?.first {
                    context.delete(tx)
                    try? context.save()
                    CapturePipeline.reloadWidgets()
                }
            case NotificationService.editActionID, UNNotificationDefaultActionIdentifier:
                // Slight delay ensures SwiftUI WindowGroup & SwiftData mount cleanly on cold launch
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                    AppRouter.shared.selectedTab = .ledger
                    AppRouter.shared.editingTransactionId = txID
                }
            default:
                break
            }
            completionHandler()
        }
    }
}

@main
struct GlassLedgerApp: App {
    @UIApplicationDelegateAdaptor(GlassLedgerAppDelegate.self) private var appDelegate

    @State private var settings = AppSettings.shared
    @State private var router = AppRouter.shared
    @State private var fxService = FXRateService.shared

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
