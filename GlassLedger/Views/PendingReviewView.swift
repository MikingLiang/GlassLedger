import SwiftUI
import SwiftData

struct PendingReviewView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(AppSettings.self) private var settings
    @Environment(AppRouter.self) private var router

    @Query(sort: \Transaction.date, order: .reverse) private var allTransactions: [Transaction]
    @Query(sort: \PendingCapture.createdAt, order: .reverse) private var offlineQueue: [PendingCapture]
    @Query(sort: \Category.sortOrder) private var categories: [Category]

    @State private var retryingID: UUID?

    private var l10n: L10n { settings.l10n }

    private var reviewTransactions: [Transaction] {
        allTransactions.filter(\.needsReview)
    }

    private var categoryMap: [String: Category] {
        Dictionary(uniqueKeysWithValues: categories.map { ($0.id, $0) })
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AmbientMeshBackground()

                if reviewTransactions.isEmpty && offlineQueue.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: "checkmark.seal.fill")
                            .font(.system(size: 48))
                            .foregroundStyle(.green)
                        Text(l10n.allClear)
                            .font(.headline)
                    }
                } else {
                    ScrollView {
                        VStack(spacing: 16) {
                            if !offlineQueue.isEmpty {
                                offlineSection
                            }
                            if !reviewTransactions.isEmpty {
                                reviewSection
                            }
                        }
                        .padding(16)
                    }
                }
            }
            .navigationTitle(l10n.pendingReviewTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("OK") { dismiss() }
                }
            }
        }
    }

    private var offlineSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(l10n.offlineQueueSection)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 4)

            ForEach(offlineQueue) { item in
                LiquidGlassCard(cornerRadius: 20, tint: .orange, padding: 14) {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Label(l10n.sourceName(item.source), systemImage: item.source.sfSymbol)
                                .font(.subheadline.weight(.semibold))
                            Spacer()
                            Text(item.createdAt.formatted(date: .abbreviated, time: .shortened))
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }

                        if !item.rawText.isEmpty {
                            Text(item.rawText)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(3)
                        }

                        if !item.lastError.isEmpty {
                            Text(item.lastError)
                                .font(.caption2)
                                .foregroundStyle(.orange)
                                .lineLimit(6)
                        }

                        HStack(spacing: 10) {
                            Button {
                                Task {
                                    retryingID = item.id
                                    _ = await CapturePipeline.retryPendingCapture(item, context: modelContext, settings: settings)
                                    retryingID = nil
                                }
                            } label: {
                                if retryingID == item.id {
                                    ProgressView().controlSize(.small)
                                } else {
                                    Label(l10n.retryAIAction, systemImage: "arrow.clockwise")
                                        .font(.caption.weight(.semibold))
                                }
                            }
                            .buttonStyle(LiquidGlassPillButtonStyle(tint: .accentColor))

                            Spacer()

                            Button(role: .destructive) {
                                modelContext.delete(item)
                                try? modelContext.save()
                            } label: {
                                Image(systemName: "trash")
                                    .font(.caption)
                            }
                        }
                    }
                }
            }
        }
    }

    private var reviewSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(l10n.reviewTransactionsSection)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 4)

            ForEach(reviewTransactions) { tx in
                LiquidGlassCard(cornerRadius: 20, padding: 14) {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            let badgeText: String = {
                                if tx.amount <= 0 {
                                    return l10n.todaySpend == "Today" ? "Needs Amount" : "待補金額"
                                }
                                return tx.status == .suspectedDuplicate ? l10n.suspectedDuplicateBadge : l10n.lowConfidenceBadge
                            }()
                            let badgeColor: Color = tx.status == .suspectedDuplicate ? .red : .orange
                            Text(badgeText)
                                .font(.caption2.weight(.bold))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(badgeColor.opacity(0.16), in: Capsule())
                                .foregroundStyle(badgeColor)
                            Spacer()
                            if tx.amount > 0 {
                                Text(String(format: "AI %.0f%%", tx.confidence * 100))
                                    .font(.caption2.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                        }

                        Button {
                            dismiss()
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                                router.editingTransactionId = tx.id
                            }
                        } label: {
                            TransactionRowView(transaction: tx, category: categoryMap[tx.categoryId])
                        }
                        .buttonStyle(.plain)

                        if !tx.notes.isEmpty {
                            Text(tx.notes)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
                        }

                        HStack(spacing: 10) {
                            if tx.amount <= 0 {
                                Button {
                                    dismiss()
                                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                                        router.editingTransactionId = tx.id
                                    }
                                } label: {
                                    Label(l10n.todaySpend == "Today" ? "Enter Amount" : "補填金額", systemImage: "pencil.circle.fill")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(Color.accentColor)
                                }
                                .buttonStyle(LiquidGlassPillButtonStyle(tint: .accentColor))
                            } else {
                                Button {
                                    tx.status = .confirmed
                                    try? modelContext.save()
                                } label: {
                                    Label(l10n.confirmAction, systemImage: "checkmark.circle.fill")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(.green)
                                }
                                .buttonStyle(LiquidGlassPillButtonStyle(tint: .green))
                            }

                            Spacer()

                            Button(role: .destructive) {
                                modelContext.delete(tx)
                                try? modelContext.save()
                                CapturePipeline.reloadWidgets()
                            } label: {
                                Label(l10n.delete, systemImage: "trash")
                                    .font(.caption)
                            }
                        }
                    }
                }
            }
        }
    }
}
