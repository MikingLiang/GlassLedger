import SwiftUI
import SwiftData

struct LedgerListView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(AppRouter.self) private var router
    @Environment(FXRateService.self) private var fxService
    @Environment(\.modelContext) private var modelContext

    @Query(sort: \Transaction.date, order: .reverse) private var transactions: [Transaction]
    @Query(sort: \Category.sortOrder) private var categories: [Category]

    @State private var searchText: String = ""
    @State private var filterMode: LedgerFilter = .all

    private enum LedgerFilter: String, CaseIterable, Identifiable {
        case all, expense, income, pending
        var id: String { rawValue }
    }

    private var l10n: L10n { settings.l10n }

    private var categoryMap: [String: Category] {
        Dictionary(uniqueKeysWithValues: categories.map { ($0.id, $0) })
    }

    private var filtered: [Transaction] {
        transactions.filter { tx in
            switch filterMode {
            case .all: break
            case .expense: if tx.kind != .expense { return false }
            case .income: if tx.kind != .income { return false }
            case .pending: if !tx.needsReview { return false }
            }

            let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard !q.isEmpty else { return true }
            let catName = categoryMap[tx.categoryId]?.localizedName(for: settings.language).lowercased() ?? ""
            return tx.merchant.lowercased().contains(q)
                || tx.paymentMethod.lowercased().contains(q)
                || tx.notes.lowercased().contains(q)
                || catName.contains(q)
        }
    }

    private var groupedByDay: [(day: Date, items: [Transaction])] {
        let cal = Calendar.current
        let grouped = Dictionary(grouping: filtered) { cal.startOfDay(for: $0.date) }
        return grouped
            .map { (day: $0.key, items: $0.value) }
            .sorted { $0.day > $1.day }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                HStack {
                    Text(l10n.tabLedger)
                        .font(.system(size: 28, weight: .bold, design: .rounded))
                    Spacer()
                    Button {
                        settings.toggleHKDCNY()
                    } label: {
                        Text(settings.displayCurrency)
                            .font(.caption.bold())
                    }
                    .buttonStyle(LiquidGlassPillButtonStyle(tint: .accentColor))
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)

                // Glass Search Bar
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.secondary)
                    TextField(l10n.searchPlaceholder, text: $searchText)
                        .textInputAutocapitalization(.never)
                    if !searchText.isEmpty {
                        Button {
                            searchText = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .liquidGlass(cornerRadius: 16)
                .padding(.horizontal, 16)

                // Filter Pills
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        filterPill(.all, title: l10n.filterAll)
                        filterPill(.expense, title: l10n.expense)
                        filterPill(.income, title: l10n.income)
                        filterPill(.pending, title: l10n.filterPending)
                    }
                    .padding(.horizontal, 16)
                }

                if groupedByDay.isEmpty {
                    Spacer()
                    VStack(spacing: 8) {
                        Image(systemName: "doc.text.magnifyingglass")
                            .font(.largeTitle)
                            .foregroundStyle(.secondary)
                        Text(l10n.noTransactionsYet)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                } else {
                    ScrollView {
                        LazyVStack(spacing: 14) {
                            ForEach(groupedByDay, id: \.day) { section in
                                daySection(day: section.day, items: section.items)
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.bottom, 108)
                    }
                    .scrollIndicators(.hidden)
                }
            }
            .toolbar(.hidden, for: .navigationBar)
        }
    }

    private func filterPill(_ mode: LedgerFilter, title: String) -> some View {
        let selected = filterMode == mode
        return Button {
            withAnimation(.spring(response: 0.28, dampingFraction: 0.78)) {
                filterMode = mode
            }
        } label: {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(selected ? .white : .primary)
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background {
                    if selected {
                        Capsule().fill(Color.accentColor)
                    } else {
                        Capsule().fill(.ultraThinMaterial)
                            .overlay(Capsule().strokeBorder(Color.white.opacity(0.35), lineWidth: 0.8))
                    }
                }
        }
        .buttonStyle(.plain)
    }

    private func daySection(day: Date, items: [Transaction]) -> some View {
        let dayTotal = items
            .filter { $0.kind == .expense }
            .reduce(0) { $0 + fxService.displayAmount(for: $1, in: settings.displayCurrency) }

        return LiquidGlassCard(cornerRadius: 22, padding: 14) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(day.formatted(date: .abbreviated, time: .omitted))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Spacer()
                    if dayTotal > 0 {
                        Text("-\(CurrencyFormatter.format(dayTotal, currency: settings.displayCurrency))")
                            .font(.caption.weight(.semibold).monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }

                ForEach(items) { tx in
                    Button {
                        router.editingTransactionId = tx.id
                    } label: {
                        TransactionRowView(transaction: tx, category: categoryMap[tx.categoryId])
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        if tx.needsReview {
                            Button {
                                tx.status = .confirmed
                                try? modelContext.save()
                            } label: {
                                Label(l10n.confirmAction, systemImage: "checkmark.circle")
                            }
                        }
                        Button(role: .destructive) {
                            modelContext.delete(tx)
                            try? modelContext.save()
                            CapturePipeline.reloadWidgets()
                        } label: {
                            Label(l10n.delete, systemImage: "trash")
                        }
                    }

                    if tx.id != items.last?.id {
                        Divider().opacity(0.25)
                    }
                }
            }
        }
    }
}
