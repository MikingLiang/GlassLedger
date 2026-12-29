import AppIntents

public struct GlassLedgerShortcuts: AppShortcutsProvider {
    public static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: LogScreenshotIntent(),
            phrases: [
                "用 \(.applicationName) 截圖記賬",
                "Log payment screenshot in \(.applicationName)"
            ],
            shortTitle: "截圖自動記賬",
            systemImageName: "camera.viewfinder"
        )
        AppShortcut(
            intent: LogApplePayIntent(),
            phrases: [
                "用 \(.applicationName) 記錄 Apple Pay",
                "Log Apple Pay in \(.applicationName)"
            ],
            shortTitle: "Apple Pay 記賬",
            systemImageName: "apple.logo"
        )
        AppShortcut(
            intent: LogMessageIntent(),
            phrases: [
                "用 \(.applicationName) 解析銀行通知",
                "Log bank message in \(.applicationName)"
            ],
            shortTitle: "簡訊／郵件記賬",
            systemImageName: "message.badge.filled.fill"
        )
    }
}
