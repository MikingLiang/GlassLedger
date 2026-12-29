import Foundation
import Observation

public enum AppTab: Int, CaseIterable, Identifiable {
    case overview = 0
    case ledger = 1
    case insights = 2
    case settings = 3

    public var id: Int { rawValue }
}

@Observable
@MainActor
public final class AppRouter {
    public static let shared = AppRouter()

    public var selectedTab: AppTab = .overview
    public var showingNewTransaction: Bool = false
    public var editingTransactionId: UUID? = nil
    public var showingPendingReview: Bool = false

    public init() {}

    public func handleDeepLink(_ url: URL) {
        guard url.scheme?.lowercased() == "glassledger" else { return }
        switch url.host?.lowercased() {
        case "add":
            showingNewTransaction = true
        case "pending":
            showingPendingReview = true
        case "edit":
            if let uuidStr = url.pathComponents.dropFirst().first, let id = UUID(uuidString: uuidStr) {
                editingTransactionId = id
            }
        case "insights":
            selectedTab = .insights
        case "ledger":
            selectedTab = .ledger
        default:
            selectedTab = .overview
        }
    }
}
