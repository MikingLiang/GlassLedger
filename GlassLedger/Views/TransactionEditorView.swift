import SwiftUI
import SwiftData
import PhotosUI
import UIKit

struct TransactionEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(AppSettings.self) private var settings
    @Environment(FXRateService.self) private var fxService

    @Query(sort: \Category.sortOrder) private var categories: [Category]

    let transaction: Transaction?

    @State private var kind: TransactionKind
    @State private var amountText: String
    @State private var currency: String
    @State private var merchant: String
    @State private var categoryId: String
    @State private var paymentMethod: String
    @State private var date: Date
    @State private var notes: String
    @State private var receiptData: Data?
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var rememberMerchantRule: Bool = true
    @State private var showingDateSheet: Bool = false

    private let quickMethods = ["Apple Pay", "微信付款", "支付寶", "信用卡", "八達通", "現金"]

    init(transaction: Transaction?) {
        self.transaction = transaction
        _kind = State(initialValue: transaction?.kind ?? .expense)
        _amountText = State(initialValue: transaction.flatMap { $0.amount > 0 ? String(format: "%.2f", $0.amount) : nil } ?? "")
        _currency = State(initialValue: transaction?.currency ?? AppSettings.shared.displayCurrency)
        _merchant = State(initialValue: transaction?.merchant ?? "")
        _categoryId = State(initialValue: transaction?.categoryId ?? "dining")
        _paymentMethod = State(initialValue: transaction?.paymentMethod ?? "Apple Pay")
        _date = State(initialValue: transaction?.date ?? Date())
        _notes = State(initialValue: transaction?.notes ?? "")
        _receiptData = State(initialValue: transaction?.receiptImageData)
    }

    private var l10n: L10n { settings.l10n }

    private var filteredCategories: [Category] {
        categories.filter { $0.kind == kind }
    }

    private var parsedAmount: Double? {
        Double(amountText.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces))
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AmbientMeshBackground()

                ScrollView {
                    VStack(spacing: 16) {
                        kindAndAmountCard
                        merchantAndMethodCard
                        categoryGridCard
                        detailsAndReceiptCard

                        if transaction != nil {
                            Button(role: .destructive) {
                                deleteTransaction()
                            } label: {
                                Label(l10n.delete, systemImage: "trash")
                                    .font(.subheadline.weight(.semibold))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 14)
                                    .liquidGlass(cornerRadius: 18, tint: .red, interactive: true)
                            }
                        }
                    }
                    .padding(16)
                }
            }
            .navigationTitle(transaction == nil ? l10n.newTransaction : l10n.editTransaction)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(l10n.cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(l10n.save) { saveTransaction() }
                        .fontWeight(.semibold)
                        .disabled((parsedAmount ?? 0) <= 0)
                }
            }
            .onChange(of: selectedPhotoItem) { _, newItem in
                Task {
                    if let data = try? await newItem?.loadTransferable(type: Data.self) {
                        receiptData = data
                    }
                }
            }
            .onChange(of: kind) { _, newKind in
                if !filteredCategories.contains(where: { $0.id == categoryId }) {
                    categoryId = filteredCategories.first?.id ?? (newKind == .expense ? "other" : "other_income")
                }
            }
            .sheet(isPresented: $showingDateSheet) {
                NavigationStack {
                    ScrollView {
                        VStack(spacing: 16) {
                            DatePicker(
                                l10n.dateLabel,
                                selection: $date,
                                displayedComponents: [.date, .hourAndMinute]
                            )
                            .datePickerStyle(.graphical)
                            .padding(.horizontal, 12)

                            Button {
                                date = Date()
                            } label: {
                                Label(l10n.todaySpend == "Today" ? "Set to Now" : "設為現在時間", systemImage: "clock.arrow.circlepath")
                                    .font(.subheadline.weight(.semibold))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 10)
                            }
                            .buttonStyle(LiquidGlassPillButtonStyle(tint: .accentColor))
                            .padding(.horizontal, 16)
                        }
                        .padding(.vertical, 8)
                    }
                    .navigationTitle(l10n.dateLabel)
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button(l10n.save) { showingDateSheet = false }
                                .fontWeight(.semibold)
                        }
                    }
                }
                .presentationDetents([.medium, .large])
            }
        }
    }

    private var kindAndAmountCard: some View {
        LiquidGlassCard(cornerRadius: 24, tint: kind == .expense ? .blue : .green, padding: 18) {
            VStack(spacing: 14) {
                Picker("", selection: $kind) {
                    Text(l10n.expense).tag(TransactionKind.expense)
                    Text(l10n.income).tag(TransactionKind.income)
                }
                .pickerStyle(.segmented)

                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Menu {
                        ForEach(SupportedCurrency.allCases) { item in
                            Button("\(item.rawValue) (\(item.symbol))") {
                                currency = item.rawValue
                            }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Text(CurrencyFormatter.symbol(for: currency))
                                .font(.title2.bold())
                            Image(systemName: "chevron.down")
                                .font(.caption.bold())
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Color.primary.opacity(0.08), in: Capsule())
                    }

                    TextField("0.00", text: $amountText)
                        .keyboardType(.decimalPad)
                        .font(.system(size: 38, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .multilineTextAlignment(.trailing)
                }
            }
        }
    }

    private var merchantAndMethodCard: some View {
        LiquidGlassCard(cornerRadius: 22, padding: 16) {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(l10n.merchant)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    TextField(l10n.merchantPlaceholder, text: $merchant)
                        .padding(10)
                        .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text(l10n.paymentMethod)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(quickMethods, id: \.self) { method in
                                Button {
                                    paymentMethod = method
                                } label: {
                                    Text(method)
                                        .font(.caption.weight(.medium))
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 6)
                                        .background(
                                            paymentMethod == method
                                                ? Color.accentColor
                                                : Color.primary.opacity(0.08),
                                            in: Capsule()
                                        )
                                        .foregroundStyle(paymentMethod == method ? .white : .primary)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    TextField(l10n.paymentMethod, text: $paymentMethod)
                        .font(.subheadline)
                        .padding(10)
                        .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))
                }
            }
        }
    }

    private var categoryGridCard: some View {
        LiquidGlassCard(cornerRadius: 22, padding: 16) {
            VStack(alignment: .leading, spacing: 12) {
                Text(l10n.category)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)

                LazyVGrid(columns: [GridItem(.adaptive(minimum: 72), spacing: 10)], spacing: 12) {
                    ForEach(filteredCategories) { cat in
                        let selected = cat.id == categoryId
                        Button {
                            withAnimation(.spring(response: 0.25, dampingFraction: 0.78)) {
                                categoryId = cat.id
                            }
                        } label: {
                            VStack(spacing: 6) {
                                CategoryBadge(symbolName: cat.symbolName, colorHex: cat.colorHex, size: 42)
                                    .overlay(
                                        Circle()
                                            .strokeBorder(selected ? Color.accentColor : Color.clear, lineWidth: 2.5)
                                    )
                                Text(cat.localizedName(for: settings.language))
                                    .font(.caption2.weight(selected ? .bold : .regular))
                                    .foregroundStyle(selected ? Color.accentColor : .primary)
                                    .lineLimit(1)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                            .background(
                                selected ? Color.accentColor.opacity(0.12) : Color.clear,
                                in: RoundedRectangle(cornerRadius: 14)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }

                Toggle(isOn: $rememberMerchantRule) {
                    Text(l10n.learnRuleToggle)
                        .font(.caption)
                }
                .padding(.top, 4)
            }
        }
    }

    private var detailsAndReceiptCard: some View {
        LiquidGlassCard(cornerRadius: 22, padding: 16) {
            VStack(alignment: .leading, spacing: 14) {
                Button {
                    showingDateSheet = true
                } label: {
                    HStack {
                        Text(l10n.dateLabel)
                            .font(.subheadline)
                            .foregroundStyle(.primary)
                        Spacer()
                        HStack(spacing: 6) {
                            Text(date.formatted(date: .abbreviated, time: .shortened))
                                .font(.subheadline.weight(.semibold).monospacedDigit())
                                .foregroundStyle(Color.accentColor)
                            Image(systemName: "calendar")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(Color.accentColor)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Color.accentColor.opacity(0.12), in: Capsule())
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Divider().opacity(0.25)

                VStack(alignment: .leading, spacing: 6) {
                    Text(l10n.notes)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    TextField(l10n.notesPlaceholder, text: $notes, axis: .vertical)
                        .lineLimit(2...4)
                        .padding(10)
                        .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))
                }

                Divider().opacity(0.25)

                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(l10n.receiptPhoto)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Spacer()
                        PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                            Label(l10n.addPhoto, systemImage: "photo.badge.plus")
                                .font(.caption.weight(.semibold))
                        }
                    }

                    if let receiptData, let uiImage = UIImage(data: receiptData) {
                        ZStack(alignment: .topTrailing) {
                            Image(uiImage: uiImage)
                                .resizable()
                                .scaledToFill()
                                .frame(maxHeight: 200)
                                .clipShape(RoundedRectangle(cornerRadius: 14))

                            Button {
                                self.receiptData = nil
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.title3)
                                    .foregroundStyle(.white, .black.opacity(0.6))
                                    .padding(8)
                            }
                        }
                    }
                }
            }
        }
    }

    private func saveTransaction() {
        guard let amount = parsedAmount, amount > 0 else { return }
        let finalMerchant = merchant.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? (filteredCategories.first(where: { $0.id == categoryId })?.localizedName(for: settings.language) ?? "消費")
            : merchant.trimmingCharacters(in: .whitespacesAndNewlines)

        let converted = fxService.convertToHKD(amount: amount, currency: currency)

        if let existing = transaction {
            existing.kind = kind
            existing.amount = amount
            existing.currency = currency.uppercased()
            existing.baseAmountHKD = converted.hkd
            existing.fxRateToHKD = converted.rateToHKD
            existing.merchant = finalMerchant
            existing.categoryId = categoryId
            existing.paymentMethod = paymentMethod
            existing.date = date
            let cleanedNotes = notes.hasPrefix("Apple Pay 未回傳金額") ? "" : notes
            existing.notes = cleanedNotes
            existing.receiptImageData = receiptData
            existing.status = .confirmed
        } else {
            let newTx = Transaction(
                amount: amount,
                currency: currency.uppercased(),
                baseAmountHKD: converted.hkd,
                fxRateToHKD: converted.rateToHKD,
                merchant: finalMerchant,
                categoryId: categoryId,
                paymentMethod: paymentMethod,
                kind: kind,
                source: .manual,
                status: .confirmed,
                confidence: 1.0,
                notes: notes,
                receiptImageData: receiptData,
                date: date
            )
            modelContext.insert(newTx)
        }

        if rememberMerchantRule {
            CapturePipeline.learnMerchantRule(
                merchant: finalMerchant,
                categoryId: categoryId,
                paymentMethod: paymentMethod,
                context: modelContext
            )
        }

        try? modelContext.save()
        CapturePipeline.reloadWidgets()
        dismiss()
    }

    private func deleteTransaction() {
        if let transaction {
            modelContext.delete(transaction)
            try? modelContext.save()
            CapturePipeline.reloadWidgets()
        }
        dismiss()
    }
}
