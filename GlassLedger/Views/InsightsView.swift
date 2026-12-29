import SwiftUI
import SwiftData
import Charts

struct InsightsView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(FXRateService.self) private var fxService

    @Query(sort: \Transaction.date, order: .reverse) private var transactions: [Transaction]
    @Query(sort: \Category.sortOrder) private var categories: [Category]

    @State private var selectedMonthOffset: Int = 0

    private var l10n: L10n { settings.l10n }
    private var currency: String { settings.displayCurrency }

    private var targetMonthDate: Date {
        Calendar.current.date(byAdding: .month, value: selectedMonthOffset, to: Date()) ?? Date()
    }

    private var monthExpenses: [Transaction] {
        let cal = Calendar.current
        return transactions.filter {
            $0.kind == .expense && cal.isDate($0.date, equalTo: targetMonthDate, toGranularity: .month)
        }
    }

    private var totalExpense: Double {
        monthExpenses.reduce(0) { $0 + fxService.displayAmount(for: $1, in: currency) }
    }

    private var categoryMap: [String: Category] {
        Dictionary(uniqueKeysWithValues: categories.map { ($0.id, $0) })
    }

    private struct CategorySlice: Identifiable {
        let id: String
        let name: String
        let colorHex: String
        let symbol: String
        let amount: Double
        let count: Int
    }

    private var categorySlices: [CategorySlice] {
        var totals: [String: (sum: Double, count: Int)] = [:]
        for tx in monthExpenses {
            let val = fxService.displayAmount(for: tx, in: currency)
            let cur = totals[tx.categoryId] ?? (0, 0)
            totals[tx.categoryId] = (cur.sum + val, cur.count + 1)
        }
        return totals.map { key, val in
            let cat = categoryMap[key]
            return CategorySlice(
                id: key,
                name: cat?.localizedName(for: settings.language) ?? key,
                colorHex: cat?.colorHex ?? "#5E9EFF",
                symbol: cat?.symbolName ?? "tag.fill",
                amount: val.sum,
                count: val.count
            )
        }
        .sorted { $0.amount > $1.amount }
    }

    private struct DaySpend: Identifiable {
        let day: Int
        let amount: Double
        var id: Int { day }
    }

    private var dailySeries: [DaySpend] {
        let cal = Calendar.current
        let range = cal.range(of: .day, in: .month, for: targetMonthDate) ?? 1..<31
        var byDay: [Int: Double] = [:]
        for tx in monthExpenses {
            let d = cal.component(.day, from: tx.date)
            byDay[d, default: 0] += fxService.displayAmount(for: tx, in: currency)
        }
        return range.map { DaySpend(day: $0, amount: byDay[$0] ?? 0) }
    }

    private var paymentTotals: [(method: String, amount: Double, count: Int)] {
        var map: [String: (Double, Int)] = [:]
        for tx in monthExpenses {
            let val = fxService.displayAmount(for: tx, in: currency)
            let cur = map[tx.paymentMethod] ?? (0, 0)
            map[tx.paymentMethod] = (cur.0 + val, cur.1 + 1)
        }
        return map.map { ($0.key, $0.value.0, $0.value.1) }.sorted { $0.amount > $1.amount }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    headerBar
                    categoryDonutCard
                    dailyBarChartCard
                    paymentMethodCard
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 108)
            }
            .scrollIndicators(.hidden)
            .toolbar(.hidden, for: .navigationBar)
        }
    }

    private var headerBar: some View {
        HStack {
            Text(l10n.tabInsights)
                .font(.system(size: 28, weight: .bold, design: .rounded))
            Spacer()

            HStack(spacing: 8) {
                Button {
                    selectedMonthOffset -= 1
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.caption.bold())
                }
                Text(targetMonthDate.formatted(.dateTime.year().month(.abbreviated)))
                    .font(.subheadline.weight(.semibold))
                    .frame(minWidth: 74)
                Button {
                    selectedMonthOffset = min(0, selectedMonthOffset + 1)
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.caption.bold())
                }
                .disabled(selectedMonthOffset >= 0)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .liquidGlass(cornerRadius: 999)
        }
    }

    private var categoryDonutCard: some View {
        LiquidGlassCard(cornerRadius: 24, padding: 18) {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text(l10n.categoryBreakdown)
                        .font(.headline)
                    Spacer()
                    Button(currency) {
                        settings.toggleHKDCNY()
                    }
                    .font(.caption.bold())
                    .buttonStyle(LiquidGlassPillButtonStyle(tint: .accentColor))
                }

                if categorySlices.isEmpty {
                    Text(l10n.noTransactionsYet)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 32)
                } else {
                    Chart(categorySlices) { slice in
                        SectorMark(
                            angle: .value("Amount", slice.amount),
                            innerRadius: .ratio(0.62),
                            angularInset: 2
                        )
                        .cornerRadius(6)
                        .foregroundStyle(Color(hex: slice.colorHex))
                    }
                    .frame(height: 200)
                    .chartBackground { _ in
                        VStack(spacing: 2) {
                            Text(l10n.thisMonthExpense)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                            Text(CurrencyFormatter.format(totalExpense, currency: currency))
                                .font(.title3.bold().monospacedDigit())
                        }
                    }

                    VStack(spacing: 10) {
                        ForEach(categorySlices) { slice in
                            let pct = totalExpense > 0 ? (slice.amount / totalExpense) * 100 : 0
                            HStack(spacing: 10) {
                                CategoryBadge(symbolName: slice.symbol, colorHex: slice.colorHex, size: 30)
                                Text(slice.name)
                                    .font(.subheadline.weight(.medium))
                                Text("\(slice.count)")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Color.primary.opacity(0.06), in: Capsule())
                                Spacer()
                                VStack(alignment: .trailing, spacing: 1) {
                                    Text(CurrencyFormatter.format(slice.amount, currency: currency))
                                        .font(.subheadline.weight(.semibold).monospacedDigit())
                                    Text(String(format: "%.1f%%", pct))
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    private var dailyBarChartCard: some View {
        LiquidGlassCard(cornerRadius: 24, padding: 18) {
            VStack(alignment: .leading, spacing: 12) {
                Text(l10n.dailyTrend)
                    .font(.headline)

                Chart(dailySeries) { point in
                    BarMark(
                        x: .value("Day", point.day),
                        y: .value("Amount", point.amount)
                    )
                    .foregroundStyle(
                        LinearGradient(
                            colors: [Color(hex: "#3D8BFF"), Color(hex: "#6C5CE7")],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .cornerRadius(4)
                }
                .chartXAxis {
                    AxisMarks(values: [1, 5, 10, 15, 20, 25, 30])
                }
                .frame(height: 165)
            }
        }
    }

    private var paymentMethodCard: some View {
        LiquidGlassCard(cornerRadius: 24, padding: 18) {
            VStack(alignment: .leading, spacing: 12) {
                Text(l10n.paymentBreakdown)
                    .font(.headline)

                if paymentTotals.isEmpty {
                    Text(l10n.noTransactionsYet)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(paymentTotals, id: \.method) { row in
                        HStack {
                            Text(row.method)
                                .font(.subheadline.weight(.medium))
                            Text("(\(row.count))")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text(CurrencyFormatter.format(row.amount, currency: currency))
                                .font(.subheadline.weight(.semibold).monospacedDigit())
                        }
                        if row.method != paymentTotals.last?.method {
                            Divider().opacity(0.25)
                        }
                    }
                }
            }
        }
    }
}
