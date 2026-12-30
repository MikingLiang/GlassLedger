import SwiftUI
import SwiftData

struct DashboardView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(AppRouter.self) private var router
    @Environment(FXRateService.self) private var fxService

    @Query(sort: \Transaction.date, order: .reverse) private var transactions: [Transaction]
    @Query(sort: \Category.sortOrder) private var categories: [Category]
    @Query private var pendingCaptures: [PendingCapture]

    private var l10n: L10n { settings.l10n }
    private var currency: String { settings.displayCurrency }

    private var monthTransactions: [Transaction] {
        let cal = Calendar.current
        let now = Date()
        return transactions.filter { cal.isDate($0.date, equalTo: now, toGranularity: .month) }
    }

    private var todayExpense: Double {
        let cal = Calendar.current
        let now = Date()
        return transactions
            .filter { $0.kind == .expense && cal.isDate($0.date, inSameDayAs: now) }
            .reduce(0) { $0 + fxService.displayAmount(for: $1, in: currency) }
    }

    private var monthExpense: Double {
        monthTransactions
            .filter { $0.kind == .expense }
            .reduce(0) { $0 + fxService.displayAmount(for: $1, in: currency) }
    }

    private var monthIncome: Double {
        monthTransactions
            .filter { $0.kind == .income }
            .reduce(0) { $0 + fxService.displayAmount(for: $1, in: currency) }
    }

    private var pendingCount: Int {
        transactions.filter(\.needsReview).count + pendingCaptures.count
    }

    private var categoryMap: [String: Category] {
        Dictionary(uniqueKeysWithValues: categories.map { ($0.id, $0) })
    }

    private var topCategoryTotals: [(category: Category?, id: String, total: Double)] {
        var totals: [String: Double] = [:]
        for tx in monthTransactions where tx.kind == .expense {
            totals[tx.categoryId, default: 0] += fxService.displayAmount(for: tx, in: currency)
        }
        return totals
            .sorted { $0.value > $1.value }
            .prefix(4)
            .map { (categoryMap[$0.key], $0.key, $0.value) }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    headerRow

                    if pendingCount > 0 {
                        pendingBannerCard
                    }

                    heroSummaryCard

                    if !topCategoryTotals.isEmpty {
                        topCategoriesCard
                    }

                    recentTransactionsCard
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 108)
            }
            .scrollIndicators(.hidden)
            .toolbar(.hidden, for: .navigationBar)
        }
    }

    private var headerRow: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text("GlassLedger")
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                Text(Date.now.formatted(.dateTime.year().month(.wide)))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer()

            // One-tap HKD <-> CNY live FX switcher pill
            Button {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.78)) {
                    settings.toggleHKDCNY()
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "arrow.left.arrow.right")
                        .font(.caption.bold())
                    Text(currency)
                        .font(.subheadline.bold())
                }
                .foregroundStyle(Color.accentColor)
            }
            .buttonStyle(LiquidGlassPillButtonStyle(tint: .accentColor))
            .accessibilityHint(l10n.switchCurrencyHint)
        }
    }

    private var pendingBannerCard: some View {
        Button {
            router.showingPendingReview = true
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "exclamationmark.bubble.fill")
                    .font(.title3)
                    .foregroundStyle(.orange)
                VStack(alignment: .leading, spacing: 2) {
                    Text(l10n.pendingBanner(pendingCount))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                    Text(l10n.pendingReviewTitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption.bold())
                    .foregroundStyle(.secondary)
            }
            .padding(14)
            .liquidGlass(cornerRadius: 20, tint: .orange, interactive: true)
        }
        .buttonStyle(.plain)
    }

    private var heroSummaryCard: some View {
        LiquidGlassCard(cornerRadius: 28, tint: Color(hex: "#3D8BFF"), padding: 20) {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Text(l10n.thisMonthExpense)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.secondary)
                    Spacer()
                    HStack(spacing: 4) {
                        Circle()
                            .fill(Color.green)
                            .frame(width: 6, height: 6)
                        Text(fxService.hkdToCNYRateString())
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }

                Text(CurrencyFormatter.format(monthExpense, currency: currency))
                    .font(.system(size: 40, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .minimumScaleFactor(0.65)
                    .lineLimit(1)

                Divider().opacity(0.35)

                HStack(spacing: 12) {
                    miniStat(title: l10n.todaySpend, value: CurrencyFormatter.format(todayExpense, currency: currency), tint: .orange)
                    miniStat(title: l10n.thisMonthIncome, value: CurrencyFormatter.format(monthIncome, currency: currency, showPlus: monthIncome > 0), tint: .green)
                    miniStat(title: l10n.netBalance, value: CurrencyFormatter.format(monthIncome - monthExpense, currency: currency), tint: .blue)
                }
            }
        }
    }

    private func miniStat(title: String, value: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.footnote.weight(.semibold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .foregroundStyle(.primary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(tint.opacity(0.08), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var topCategoriesCard: some View {
        LiquidGlassCard(cornerRadius: 24, padding: 16) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text(l10n.topCategories)
                        .font(.headline)
                    Spacer()
                    Button(l10n.viewAll) {
                        router.selectedTab = .insights
                    }
                    .font(.caption.weight(.semibold))
                }

                ForEach(topCategoryTotals, id: \.id) { item in
                    let ratio = monthExpense > 0 ? min(1.0, item.total / monthExpense) : 0
                    let color = Color(hex: item.category?.colorHex ?? "#5E9EFF")
                    HStack(spacing: 12) {
                        CategoryBadge(
                            symbolName: item.category?.symbolName ?? "tag.fill",
                            colorHex: item.category?.colorHex ?? "#5E9EFF",
                            size: 34
                        )
                        VStack(alignment: .leading, spacing: 5) {
                            HStack {
                                Text(item.category?.localizedName(for: settings.language) ?? item.id)
                                    .font(.subheadline.weight(.medium))
                                Spacer()
                                Text(CurrencyFormatter.format(item.total, currency: currency))
                                    .font(.subheadline.weight(.semibold).monospacedDigit())
                            }
                            GeometryReader { geo in
                                ZStack(alignment: .leading) {
                                    Capsule().fill(Color.primary.opacity(0.08))
                                    Capsule()
                                        .fill(color.gradient)
                                        .frame(width: max(8, geo.size.width * ratio))
                                }
                            }
                            .frame(height: 6)
                        }
                    }
                }
            }
        }
    }

    private var recentTransactionsCard: some View {
        LiquidGlassCard(cornerRadius: 24, padding: 16) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text(l10n.recentTransactions)
                        .font(.headline)
                    Spacer()
                    if !transactions.isEmpty {
                        Button(l10n.viewAll) {
                            router.selectedTab = .ledger
                        }
                        .font(.caption.weight(.semibold))
                    }
                }

                if transactions.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "sparkles")
                            .font(.largeTitle)
                            .foregroundStyle(Color.accentColor.opacity(0.75))
                        Text(l10n.noTransactionsYet)
                            .font(.subheadline.weight(.semibold))
                        Text(l10n.noTransactionsSubtitle)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 24)
                } else {
                    ForEach(Array(transactions.prefix(6))) { tx in
                        Button {
                            router.editingTransactionId = tx.id
                        } label: {
                            TransactionRowView(
                                transaction: tx,
                                category: categoryMap[tx.categoryId]
                            )
                        }
                        .buttonStyle(.plain)

                        if tx.id != transactions.prefix(6).last?.id {
                            Divider().opacity(0.25)
                        }
                    }
                }
            }
        }
    }
}

struct TransactionRowView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(FXRateService.self) private var fxService

    let transaction: Transaction
    let category: Category?

    private var formattedTimestamp: String {
        if Calendar.current.isDateInToday(transaction.date) {
            return transaction.date.formatted(date: .omitted, time: .shortened)
        }
        return transaction.date.formatted(.dateTime.month(.abbreviated).day().hour().minute())
    }

    var body: some View {
        let displayCurrency = settings.displayCurrency
        let showConverted = transaction.currency.uppercased() != displayCurrency.uppercased()
        let converted = fxService.displayAmount(for: transaction, in: displayCurrency)

        HStack(spacing: 12) {
            CategoryBadge(
                symbolName: category?.symbolName ?? "tag.fill",
                colorHex: category?.colorHex ?? "#5E9EFF",
                size: 40
            )

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(transaction.merchant)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    if transaction.needsReview {
                        Image(systemName: "exclamationmark.circle.fill")
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }
                }

                HStack(spacing: 6) {
                    Image(systemName: transaction.source.sfSymbol)
                        .font(.caption2)
                    Text(transaction.paymentMethod)
                        .lineLimit(1)
                    Text("·")
                    Text(formattedTimestamp)
                        .lineLimit(1)
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }

            Spacer(minLength: 8)

            VStack(alignment: .trailing, spacing: 2) {
                let signPrefix = transaction.kind == .income ? "+" : "-"
                Text("\(signPrefix)\(CurrencyFormatter.format(transaction.amount, currency: transaction.currency))")
                    .font(.subheadline.weight(.bold).monospacedDigit())
                    .foregroundStyle(transaction.kind == .income ? Color.green : Color.primary)

                if showConverted {
                    Text("≈ \(CurrencyFormatter.format(converted, currency: displayCurrency))")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
    }
}
