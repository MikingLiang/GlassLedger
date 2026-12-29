import SwiftUI
import SwiftData

struct MainTabView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(AppRouter.self) private var router
    @Environment(\.modelContext) private var modelContext

    @Query private var allTransactions: [Transaction]

    var body: some View {
        @Bindable var bindableRouter = router

        ZStack(alignment: .bottom) {
            AmbientMeshBackground()

            Group {
                switch router.selectedTab {
                case .overview:
                    DashboardView()
                case .ledger:
                    LedgerListView()
                case .insights:
                    InsightsView()
                case .settings:
                    SettingsView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            floatingGlassBar
                .padding(.horizontal, 16)
                .padding(.bottom, 10)
        }
        .ignoresSafeArea(.keyboard, edges: .bottom)
        .sheet(isPresented: $bindableRouter.showingNewTransaction) {
            TransactionEditorView(transaction: nil)
        }
        .sheet(isPresented: $bindableRouter.showingPendingReview) {
            PendingReviewView()
        }
        .sheet(item: Binding<EditableTransactionRef?>(
            get: { router.editingTransactionId.map(EditableTransactionRef.init) },
            set: { router.editingTransactionId = $0?.id }
        )) { ref in
            if let tx = allTransactions.first(where: { $0.id == ref.id }) {
                TransactionEditorView(transaction: tx)
            } else {
                Text(settings.l10n.allClear)
                    .padding()
            }
        }
    }

    private var floatingGlassBar: some View {
        HStack(spacing: 12) {
            HStack(spacing: 4) {
                tabItem(.overview, icon: "sparkles.rectangle.stack.fill", label: settings.l10n.tabOverview)
                tabItem(.ledger, icon: "list.bullet.rectangle.portrait.fill", label: settings.l10n.tabLedger)
                tabItem(.insights, icon: "chart.pie.fill", label: settings.l10n.tabInsights)
                tabItem(.settings, icon: "slider.horizontal.3", label: settings.l10n.tabSettings)
            }
            .padding(6)
            .liquidGlass(cornerRadius: 32)

            Button {
                router.showingNewTransaction = true
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 56, height: 56)
                    .background(
                        LinearGradient(
                            colors: [Color(hex: "#3D8BFF"), Color(hex: "#6C5CE7")],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .clipShape(Circle())
                    .overlay(
                        Circle()
                            .strokeBorder(Color.white.opacity(0.55), lineWidth: 1)
                    )
                    .shadow(color: Color(hex: "#3D8BFF").opacity(0.4), radius: 12, x: 0, y: 6)
            }
            .accessibilityLabel(settings.l10n.quickAdd)
        }
    }

    private func tabItem(_ tab: AppTab, icon: String, label: String) -> some View {
        let isSelected = router.selectedTab == tab
        return Button {
            withAnimation(.spring(response: 0.32, dampingFraction: 0.78)) {
                router.selectedTab = tab
            }
        } label: {
            VStack(spacing: 3) {
                Image(systemName: icon)
                    .font(.system(size: 17, weight: isSelected ? .semibold : .regular))
                Text(label)
                    .font(.system(size: 10, weight: isSelected ? .semibold : .medium))
            }
            .foregroundStyle(isSelected ? Color.accentColor : Color.secondary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .background {
                if isSelected {
                    Capsule()
                        .fill(Color.accentColor.opacity(0.16))
                        .overlay(
                            Capsule()
                                .strokeBorder(Color.accentColor.opacity(0.28), lineWidth: 0.8)
                        )
                }
            }
        }
        .buttonStyle(.plain)
    }
}

private struct EditableTransactionRef: Identifiable {
    let id: UUID
}
