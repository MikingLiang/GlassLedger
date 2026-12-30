import Foundation
import SwiftData
#if canImport(WidgetKit)
import WidgetKit
#endif

public struct CaptureOutcome: Sendable {
    public let transactionId: UUID?
    public let summary: String
    public let wasMerged: Bool
    public let wasIgnored: Bool
    public let wasQueuedOffline: Bool
}

@MainActor
public enum CapturePipeline {

    // MARK: - 1. Apple Pay Automation (Instant local rule cache -> optional AI classify)

    public static func ingestApplePay(
        amount: Double,
        currency: String?,
        merchant: String,
        cardName: String?,
        date: Date = Date(),
        context: ModelContext,
        settings: AppSettings = .shared
    ) async -> CaptureOutcome {
        let cleanMerchant = merchant.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Apple Pay" : merchant.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedCurrency = (currency?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false ? currency! : settings.displayCurrency).uppercased()
        let paymentMethod = (cardName?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false)
            ? "Apple Pay (\(cardName!))"
            : "Apple Pay"

        var categoryId = "other"
        var confidence = 0.98
        var status: TransactionStatus = .confirmed

        // 1) Local MerchantRule cache first (zero latency, zero API cost)
        if let matched = findMerchantRule(for: cleanMerchant, in: context) {
            categoryId = matched.categoryId
            matched.hitCount += 1
            matched.updatedAt = Date()
        } else {
            // 2) Fallback to lightweight AI classification if key is configured
            let cats = fetchCategoryTuples(in: context, language: settings.language)
            do {
                let parsed = try await AIParserService.shared.classifyMerchant(
                    merchant: cleanMerchant,
                    amount: amount,
                    currency: resolvedCurrency,
                    cardName: paymentMethod,
                    availableCategories: cats,
                    settings: settings
                )
                categoryId = validateCategoryId(parsed.categoryId, in: context)
                confidence = parsed.confidence
                if confidence < 0.72 {
                    status = .pendingReview
                }
            } catch {
                // Offline or no API key: still log immediately so no Apple Pay swipe is ever lost
                categoryId = "other"
                confidence = 0.5
                status = .pendingReview
            }
        }

        return await commitTransaction(
            amount: abs(amount),
            currency: resolvedCurrency,
            merchant: cleanMerchant,
            categoryId: categoryId,
            paymentMethod: paymentMethod,
            kind: .expense,
            source: .applePay,
            initialStatus: status,
            confidence: confidence,
            notes: "",
            receiptImageData: nil,
            rawPayload: "ApplePay|\(cleanMerchant)|\(amount)|\(resolvedCurrency)|\(paymentMethod)",
            date: date,
            context: context,
            settings: settings
        )
    }

    // MARK: - 2. Screenshot Automation (WeChat Pay / Alipay / Any App via Back Tap or Action Button)

    public static func ingestScreenshot(
        imageData: Data,
        context: ModelContext,
        settings: AppSettings = .shared
    ) async -> CaptureOutcome {
        let cats = fetchCategoryTuples(in: context, language: settings.language)
        do {
            let parsed = try await AIParserService.shared.parsePayment(
                text: nil,
                imageData: imageData,
                availableCategories: cats,
                defaultCurrency: settings.displayCurrency,
                settings: settings
            )

            guard parsed.isTransaction, parsed.amount > 0 else {
                return CaptureOutcome(
                    transactionId: nil,
                    summary: "未在截圖中偵測到有效付款記錄。",
                    wasMerged: false,
                    wasIgnored: true,
                    wasQueuedOffline: false
                )
            }

            let resolvedCat = applyMerchantRuleOverride(
                merchant: parsed.merchant,
                aiCategoryId: parsed.categoryId,
                in: context
            )
            let txDate = parseISODate(parsed.transactionDateISO) ?? Date()
            let kind = TransactionKind(rawValue: parsed.kind.lowercased()) ?? .expense
            let status: TransactionStatus = parsed.confidence < 0.75 ? .pendingReview : .confirmed

            return await commitTransaction(
                amount: abs(parsed.amount),
                currency: parsed.currency.uppercased(),
                merchant: parsed.merchant.isEmpty ? "付款截圖" : parsed.merchant,
                categoryId: resolvedCat,
                paymentMethod: parsed.paymentMethod.isEmpty ? "微信付款" : parsed.paymentMethod,
                kind: kind,
                source: .screenshot,
                initialStatus: status,
                confidence: parsed.confidence,
                notes: parsed.notes,
                receiptImageData: imageData,
                rawPayload: "Screenshot|\(parsed.merchant)|\(parsed.amount)",
                date: txDate,
                context: context,
                settings: settings
            )
        } catch {
            let queued = PendingCapture(
                source: .screenshot,
                imageData: imageData,
                lastError: error.localizedDescription
            )
            context.insert(queued)
            try? context.save()
            await NotificationService.notifyQueuedOffline(source: .screenshot, settings: settings)
            return CaptureOutcome(
                transactionId: nil,
                summary: "截圖已暫存，將於連線後自動重試 AI 解析。",
                wasMerged: false,
                wasIgnored: false,
                wasQueuedOffline: true
            )
        }
    }

    // MARK: - 3. Bank SMS / Email Automation

    public static func ingestMessage(
        text: String,
        sender: String? = nil,
        context: ModelContext,
        settings: AppSettings = .shared
    ) async -> CaptureOutcome {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return CaptureOutcome(transactionId: nil, summary: "空訊息已略過。", wasMerged: false, wasIgnored: true, wasQueuedOffline: false)
        }

        let payload = sender?.isEmpty == false ? "From: \(sender!)\n\(trimmed)" : trimmed
        let cats = fetchCategoryTuples(in: context, language: settings.language)

        do {
            let parsed = try await AIParserService.shared.parsePayment(
                text: payload,
                imageData: nil,
                availableCategories: cats,
                defaultCurrency: settings.displayCurrency,
                settings: settings
            )

            guard parsed.isTransaction, parsed.amount > 0 else {
                return CaptureOutcome(
                    transactionId: nil,
                    summary: "非消費交易通知，已自動略過。",
                    wasMerged: false,
                    wasIgnored: true,
                    wasQueuedOffline: false
                )
            }

            let resolvedCat = applyMerchantRuleOverride(
                merchant: parsed.merchant,
                aiCategoryId: parsed.categoryId,
                in: context
            )
            let txDate = parseISODate(parsed.transactionDateISO) ?? Date()
            let kind = TransactionKind(rawValue: parsed.kind.lowercased()) ?? .expense
            let status: TransactionStatus = parsed.confidence < 0.75 ? .pendingReview : .confirmed

            return await commitTransaction(
                amount: abs(parsed.amount),
                currency: parsed.currency.uppercased(),
                merchant: parsed.merchant.isEmpty ? (sender ?? "銀行通知") : parsed.merchant,
                categoryId: resolvedCat,
                paymentMethod: parsed.paymentMethod.isEmpty ? (sender ?? "銀行卡") : parsed.paymentMethod,
                kind: kind,
                source: .smsEmail,
                initialStatus: status,
                confidence: parsed.confidence,
                notes: parsed.notes,
                receiptImageData: nil,
                rawPayload: payload,
                date: txDate,
                context: context,
                settings: settings
            )
        } catch {
            let queued = PendingCapture(
                source: .smsEmail,
                rawText: payload,
                lastError: error.localizedDescription
            )
            context.insert(queued)
            try? context.save()
            await NotificationService.notifyQueuedOffline(source: .smsEmail, settings: settings)
            return CaptureOutcome(
                transactionId: nil,
                summary: "通知訊息已暫存，待連線後自動補跑解析。",
                wasMerged: false,
                wasIgnored: false,
                wasQueuedOffline: true
            )
        }
    }

    // MARK: - Retry Offline Queue

    public static func retryPendingCapture(
        _ capture: PendingCapture,
        context: ModelContext,
        settings: AppSettings = .shared
    ) async -> Bool {
        let outcome: CaptureOutcome
        switch capture.source {
        case .screenshot:
            guard let img = capture.imageData else {
                context.delete(capture)
                try? context.save()
                return false
            }
            outcome = await ingestScreenshot(imageData: img, context: context, settings: settings)
        case .smsEmail:
            outcome = await ingestMessage(text: capture.rawText, context: context, settings: settings)
        default:
            context.delete(capture)
            try? context.save()
            return false
        }

        if !outcome.wasQueuedOffline {
            context.delete(capture)
            try? context.save()
            return true
        } else {
            capture.retryCount += 1
            try? context.save()
            return false
        }
    }

    // MARK: - Learn Merchant Rule (Called when user edits a transaction's category)

    public static func learnMerchantRule(
        merchant: String,
        categoryId: String,
        paymentMethod: String,
        context: ModelContext
    ) {
        let normalized = MerchantRule.normalize(merchant)
        guard !normalized.isEmpty else { return }

        if let existing = findMerchantRule(for: merchant, in: context) {
            existing.categoryId = categoryId
            existing.displayName = merchant
            if !paymentMethod.isEmpty {
                existing.defaultPaymentMethod = paymentMethod
            }
            existing.hitCount += 1
            existing.updatedAt = Date()
        } else {
            let rule = MerchantRule(
                normalizedMerchant: normalized,
                displayName: merchant,
                categoryId: categoryId,
                defaultPaymentMethod: paymentMethod
            )
            context.insert(rule)
        }
        try? context.save()
    }

    // MARK: - Internal Commit & Deduplication

    private static func commitTransaction(
        amount: Double,
        currency: String,
        merchant: String,
        categoryId: String,
        paymentMethod: String,
        kind: TransactionKind,
        source: CaptureSource,
        initialStatus: TransactionStatus,
        confidence: Double,
        notes: String,
        receiptImageData: Data?,
        rawPayload: String,
        date: Date,
        context: ModelContext,
        settings: AppSettings
    ) async -> CaptureOutcome {
        await FXRateService.shared.refreshIfStale()
        let converted = FXRateService.shared.convertToHKD(amount: amount, currency: currency)

        // Fetch recent transactions for deduplication
        let recentCutoff = date.addingTimeInterval(-TimeInterval(max(15, settings.dedupWindowMinutes * 2) * 60))
        let descriptor = FetchDescriptor<Transaction>(
            predicate: #Predicate { $0.date >= recentCutoff },
            sortBy: [SortDescriptor(\.date, order: .reverse)]
        )
        let recent = (try? context.fetch(descriptor)) ?? []

        let decision = DeduplicationService.evaluate(
            amount: amount,
            currency: currency,
            baseAmountHKD: converted.hkd,
            date: date,
            source: source,
            existingTransactions: recent,
            windowMinutes: settings.dedupWindowMinutes
        )

        switch decision {
        case .autoMergeInto(let existing):
            if existing.notes.isEmpty && !notes.isEmpty {
                existing.notes = notes
            }
            if existing.receiptImageData == nil, let receiptImageData {
                existing.receiptImageData = receiptImageData
            }
            if existing.categoryId == "other" && categoryId != "other" {
                existing.categoryId = categoryId
            }
            try? context.save()
            reloadWidgets()
            return CaptureOutcome(
                transactionId: existing.id,
                summary: "偵測到與剛才相同的消費（\(existing.merchant)），已自動去重合併。",
                wasMerged: true,
                wasIgnored: false,
                wasQueuedOffline: false
            )

        case .suspectedDuplicate:
            return await insertAndNotify(
                amount: amount,
                currency: currency,
                converted: converted,
                merchant: merchant,
                categoryId: categoryId,
                paymentMethod: paymentMethod,
                kind: kind,
                source: source,
                status: .suspectedDuplicate,
                confidence: confidence,
                notes: notes,
                receiptImageData: receiptImageData,
                rawPayload: rawPayload,
                date: date,
                context: context,
                settings: settings
            )

        case .unique:
            return await insertAndNotify(
                amount: amount,
                currency: currency,
                converted: converted,
                merchant: merchant,
                categoryId: categoryId,
                paymentMethod: paymentMethod,
                kind: kind,
                source: source,
                status: initialStatus,
                confidence: confidence,
                notes: notes,
                receiptImageData: receiptImageData,
                rawPayload: rawPayload,
                date: date,
                context: context,
                settings: settings
            )
        }
    }

    private static func insertAndNotify(
        amount: Double,
        currency: String,
        converted: (hkd: Double, rateToHKD: Double),
        merchant: String,
        categoryId: String,
        paymentMethod: String,
        kind: TransactionKind,
        source: CaptureSource,
        status: TransactionStatus,
        confidence: Double,
        notes: String,
        receiptImageData: Data?,
        rawPayload: String,
        date: Date,
        context: ModelContext,
        settings: AppSettings
    ) async -> CaptureOutcome {
        let tx = Transaction(
            amount: amount,
            currency: currency,
            baseAmountHKD: converted.hkd,
            fxRateToHKD: converted.rateToHKD,
            merchant: merchant,
            categoryId: categoryId,
            paymentMethod: paymentMethod,
            kind: kind,
            source: source,
            status: status,
            confidence: confidence,
            notes: notes,
            receiptImageData: receiptImageData,
            rawPayload: rawPayload,
            date: date
        )
        context.insert(tx)
        try? context.save()
        reloadWidgets()

        let catName = resolveCategoryName(categoryId, in: context, language: settings.language)
        await NotificationService.notifyAutoLogged(transaction: tx, categoryName: catName, settings: settings)

        let formatted = CurrencyFormatter.format(tx.amount, currency: tx.currency)
        return CaptureOutcome(
            transactionId: tx.id,
            summary: "已記賬：\(tx.merchant) \(formatted)（\(catName)）",
            wasMerged: false,
            wasIgnored: false,
            wasQueuedOffline: false
        )
    }

    // MARK: - Helpers

    private static func findMerchantRule(for merchant: String, in context: ModelContext) -> MerchantRule? {
        let normalized = MerchantRule.normalize(merchant)
        guard !normalized.isEmpty else { return nil }
        let descriptor = FetchDescriptor<MerchantRule>(
            predicate: #Predicate { $0.normalizedMerchant == normalized }
        )
        return (try? context.fetch(descriptor))?.first
    }

    private static func applyMerchantRuleOverride(
        merchant: String,
        aiCategoryId: String,
        in context: ModelContext
    ) -> String {
        if let rule = findMerchantRule(for: merchant, in: context) {
            rule.hitCount += 1
            rule.updatedAt = Date()
            return validateCategoryId(rule.categoryId, in: context)
        }
        return validateCategoryId(aiCategoryId, in: context)
    }

    private static func validateCategoryId(_ id: String, in context: ModelContext) -> String {
        let cats = (try? context.fetch(FetchDescriptor<Category>())) ?? []
        if cats.contains(where: { $0.id == id }) {
            return id
        }
        return "other"
    }

    private static func fetchCategoryTuples(in context: ModelContext, language: AppLanguage) -> [(id: String, name: String, kind: String)] {
        let cats = (try? context.fetch(FetchDescriptor<Category>(sortBy: [SortDescriptor(\.sortOrder)]))) ?? []
        return cats.map { ($0.id, $0.localizedName(for: language), $0.kindRaw) }
    }

    private static func resolveCategoryName(_ id: String, in context: ModelContext, language: AppLanguage) -> String {
        let descriptor = FetchDescriptor<Category>(predicate: #Predicate { $0.id == id })
        if let found = (try? context.fetch(descriptor))?.first {
            return found.localizedName(for: language)
        }
        return id
    }

    nonisolated public static func parseISODate(_ isoString: String?, referenceNow: Date = Date()) -> Date? {
        guard let isoString, !isoString.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        let trimmed = isoString.trimmingCharacters(in: .whitespacesAndNewlines)

        var parsed: Date? = nil
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = iso.date(from: trimmed) {
            parsed = d
        } else {
            iso.formatOptions = [.withInternetDateTime]
            if let d = iso.date(from: trimmed) {
                parsed = d
            } else {
                let localFmt = DateFormatter()
                localFmt.locale = Locale(identifier: "en_US_POSIX")
                localFmt.timeZone = .current
                for fmt in ["yyyy-MM-dd'T'HH:mm:ss", "yyyy-MM-dd HH:mm:ss", "yyyy-MM-dd'T'HH:mm", "yyyy-MM-dd HH:mm", "yyyy-MM-dd"] {
                    localFmt.dateFormat = fmt
                    if let d = localFmt.date(from: trimmed) {
                        parsed = d
                        break
                    }
                }
            }
        }

        guard let date = parsed else { return nil }
        // Guard against AI training-cutoff year hallucinations (e.g. "2023-12-23" when screenshot omitted the year)
        let cal = Calendar.current
        let refYear = cal.component(.year, from: referenceNow)
        let parsedYear = cal.component(.year, from: date)
        if parsedYear < refYear - 1 || parsedYear > refYear + 1 {
            var comps = cal.dateComponents([.month, .day, .hour, .minute, .second], from: date)
            comps.year = refYear
            if let adjusted = cal.date(from: comps) {
                if adjusted > referenceNow.addingTimeInterval(24 * 3600) {
                    comps.year = refYear - 1
                    return cal.date(from: comps) ?? adjusted
                }
                return adjusted
            }
        }
        return date
    }

    public static func reloadWidgets() {
        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadAllTimelines()
        #endif
    }
}
