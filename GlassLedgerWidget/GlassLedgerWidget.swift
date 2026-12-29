import WidgetKit
import SwiftUI
import SwiftData

struct LedgerWidgetEntry: TimelineEntry {
    let date: Date
    let displayCurrency: String
    let todayExpense: Double
    let monthExpense: Double
    let recentItems: [(merchant: String, amount: Double, currency: String)]
    let language: AppLanguage
}

struct LedgerTimelineProvider: TimelineProvider {
    func placeholder(in context: Context) -> LedgerWidgetEntry {
        LedgerWidgetEntry(
            date: Date(),
            displayCurrency: "HKD",
            todayExpense: 128.50,
            monthExpense: 4280.00,
            recentItems: [
                ("Starbucks", 46.0, "HKD"),
                ("瑞幸咖啡", 28.5, "CNY")
            ],
            language: .zhHant
        )
    }

    func getSnapshot(in context: Context, completion: @escaping (LedgerWidgetEntry) -> Void) {
        Task { @MainActor in
            completion(loadEntry())
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<LedgerWidgetEntry>) -> Void) {
        Task { @MainActor in
            let entry = loadEntry()
            let nextUpdate = Calendar.current.date(byAdding: .minute, value: 30, to: Date()) ?? Date().addingTimeInterval(1800)
            completion(Timeline(entries: [entry], policy: .after(nextUpdate)))
        }
    }

    @MainActor
    private func loadEntry() -> LedgerWidgetEntry {
        let settings = AppSettings()
        let fx = FXRateService()
        let container = PersistenceController.sharedContainer
        let context = container.mainContext

        let descriptor = FetchDescriptor<Transaction>(sortBy: [SortDescriptor(\.date, order: .reverse)])
        let txns = (try? context.fetch(descriptor)) ?? []

        let cal = Calendar.current
        let now = Date()
        let cur = settings.displayCurrency

        let today = txns
            .filter { $0.kind == .expense && cal.isDate($0.date, inSameDayAs: now) }
            .reduce(0) { $0 + fx.displayAmount(for: $1, in: cur) }

        let month = txns
            .filter { $0.kind == .expense && cal.isDate($0.date, equalTo: now, toGranularity: .month) }
            .reduce(0) { $0 + fx.displayAmount(for: $1, in: cur) }

        let recents = txns.prefix(3).map { ($0.merchant, $0.amount, $0.currency) }

        return LedgerWidgetEntry(
            date: now,
            displayCurrency: cur,
            todayExpense: today,
            monthExpense: month,
            recentItems: recents,
            language: settings.language
        )
    }
}

struct GlassLedgerWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: LedgerWidgetEntry

    private var l10n: L10n { L10n(entry.language) }

    var body: some View {
        Group {
            switch family {
            case .systemSmall:
                smallView
            default:
                mediumView
            }
        }
        .containerBackground(for: .widget) {
            LinearGradient(
                colors: [Color(hex: "#0F1D3A"), Color(hex: "#191538")],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
    }

    private var smallView: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("GlassLedger")
                    .font(.caption2.bold())
                    .foregroundStyle(.white.opacity(0.75))
                Spacer()
                Text(entry.displayCurrency)
                    .font(.caption2.bold())
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(.white.opacity(0.16), in: Capsule())
                    .foregroundStyle(.white)
            }

            Spacer()

            VStack(alignment: .leading, spacing: 2) {
                Text(l10n.thisMonthExpense)
                    .font(.caption2)
                    .foregroundStyle(.white.opacity(0.65))
                Text(CurrencyFormatter.format(entry.monthExpense, currency: entry.displayCurrency))
                    .font(.title3.bold().monospacedDigit())
                    .foregroundStyle(.white)
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
            }

            HStack {
                Text("\(l10n.todaySpend): \(CurrencyFormatter.format(entry.todayExpense, currency: entry.displayCurrency))")
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.white.opacity(0.8))
                    .lineLimit(1)
            }
        }
        .widgetURL(URL(string: "glassledger://add"))
    }

    private var mediumView: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Text("GlassLedger")
                        .font(.caption.bold())
                        .foregroundStyle(.white.opacity(0.8))
                    Text(entry.displayCurrency)
                        .font(.caption2.bold())
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(.white.opacity(0.16), in: Capsule())
                        .foregroundStyle(.white)
                }

                Spacer()

                Text(l10n.thisMonthExpense)
                    .font(.caption2)
                    .foregroundStyle(.white.opacity(0.65))
                Text(CurrencyFormatter.format(entry.monthExpense, currency: entry.displayCurrency))
                    .font(.title2.bold().monospacedDigit())
                    .foregroundStyle(.white)
                    .minimumScaleFactor(0.65)
                    .lineLimit(1)

                Link(destination: URL(string: "glassledger://add")!) {
                    Label(l10n.quickAdd, systemImage: "plus.circle.fill")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(.white.opacity(0.2), in: Capsule())
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            VStack(alignment: .leading, spacing: 6) {
                Text(l10n.todaySpend + " · " + CurrencyFormatter.format(entry.todayExpense, currency: entry.displayCurrency))
                    .font(.caption2.weight(.semibold).monospacedDigit())
                    .foregroundStyle(.white.opacity(0.8))
                    .lineLimit(1)

                Divider().overlay(.white.opacity(0.2))

                if entry.recentItems.isEmpty {
                    Spacer()
                    Text(l10n.noTransactionsYet)
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.55))
                    Spacer()
                } else {
                    ForEach(Array(entry.recentItems.enumerated()), id: \.offset) { _, item in
                        HStack {
                            Text(item.merchant)
                                .font(.caption2)
                                .foregroundStyle(.white.opacity(0.9))
                                .lineLimit(1)
                            Spacer()
                            Text(CurrencyFormatter.format(item.amount, currency: item.currency))
                                .font(.caption2.bold().monospacedDigit())
                                .foregroundStyle(.white)
                        }
                    }
                    Spacer(minLength: 0)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

@main
struct GlassLedgerWidget: Widget {
    let kind: String = "GlassLedgerWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: LedgerTimelineProvider()) { entry in
            GlassLedgerWidgetView(entry: entry)
        }
        .configurationDisplayName("GlassLedger")
        .description("查看今日與本月消費總覽，快速記賬。")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}
