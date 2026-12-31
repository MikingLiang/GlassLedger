import AppIntents
import Foundation

public struct LogApplePayIntent: AppIntent {
    public static var title: LocalizedStringResource = "記錄 Apple Pay 交易"
    public static var description = IntentDescription("搭配 iOS 捷徑「交易 (Transaction)」自動化，直接綁定「數量、商戶、卡或票證」，刷 Apple Pay 瞬間自動靜默記賬並識別幣別；若系統未回傳金額亦會自動存為待確認以免漏記。")
    public static var openAppWhenRun: Bool = false

    @Parameter(title: "金額／數量 (Amount)")
    public var amountText: String?

    @Parameter(title: "商戶名稱 (Merchant)")
    public var merchant: String?

    @Parameter(title: "卡或票證 (Card)")
    public var cardName: String?

    @Parameter(title: "幣別 (留空自動從金額識別)")
    public var currency: String?

    @Parameter(title: "原生貨幣金額 (選填)")
    public var currencyAmount: IntentCurrencyAmount?

    public static var parameterSummary: some ParameterSummary {
        Summary("記錄 Apple Pay \(\.$amountText) 於 \(\.$merchant)") {
            \.$cardName
            \.$currency
            \.$currencyAmount
        }
    }

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult & ProvidesDialog {
        let context = PersistenceController.sharedContainer.mainContext
        let rawInput = (amountText ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        var parsed = Self.parseAmountAndCurrency(rawInput, explicitCurrency: currency)

        // Fallback to native IntentCurrencyAmount if text field was empty or zero
        if parsed.amount <= 0, let ca = currencyAmount {
            let numeric = abs(NSDecimalNumber(decimal: ca.amount).doubleValue)
            if numeric > 0 {
                let explicit = currency?.trimmingCharacters(in: .whitespacesAndNewlines)
                let resolvedCurr = (explicit?.isEmpty == false ? explicit : ca.currencyCode)?.uppercased()
                parsed = (numeric, resolvedCurr)
            }
        }

        let resolvedMerchant: String
        if let m = merchant?.trimmingCharacters(in: .whitespacesAndNewlines), !m.isEmpty {
            resolvedMerchant = m
        } else if let c = cardName?.trimmingCharacters(in: .whitespacesAndNewlines), !c.isEmpty {
            resolvedMerchant = c
        } else {
            resolvedMerchant = "Apple Pay"
        }

        let debugRaw: String? = parsed.amount > 0 ? nil : rawInput

        let outcome = await CapturePipeline.ingestApplePay(
            amount: parsed.amount,
            currency: parsed.currency,
            merchant: resolvedMerchant,
            cardName: cardName,
            rawAmountDebug: debugRaw,
            context: context
        )
        return .result(dialog: IntentDialog(stringLiteral: outcome.summary))
    }

    /// Parses Apple Wallet transaction strings such as "HK$46.00", "-HK$ 46.50", "CN¥28.50", "¥35", "128.80 HKD", "NT$120", "1,280.50", etc.
    public static func parseAmountAndCurrency(_ raw: String, explicitCurrency: String? = nil) -> (amount: Double, currency: String?) {
        let normalized = normalizeDigitsAndPunctuation(raw)
        let trimmed = normalized.trimmingCharacters(in: .whitespacesAndNewlines)
        let upper = trimmed.uppercased()

        var detectedCurrency: String? = nil
        if let explicit = explicitCurrency?.trimmingCharacters(in: .whitespacesAndNewlines), !explicit.isEmpty {
            detectedCurrency = explicit.uppercased()
        } else if upper.contains("HK$") || upper.contains("HKD") || trimmed.contains("港幣") || trimmed.contains("港元") {
            detectedCurrency = "HKD"
        } else if upper.contains("MOP") {
            detectedCurrency = "MOP"
        } else if upper.contains("NT$") || upper.contains("TWD") || trimmed.contains("新台幣") || trimmed.contains("台幣") {
            detectedCurrency = "TWD"
        } else if upper.contains("JP¥") || upper.contains("JPY") || trimmed.contains("円") || trimmed.contains("日圓") || trimmed.contains("日元") {
            detectedCurrency = "JPY"
        } else if upper.contains("CN¥") || upper.contains("CNY") || upper.contains("RMB") || trimmed.contains("¥") || trimmed.contains("￥") || trimmed.contains("人民幣") || trimmed.contains("人民币") {
            detectedCurrency = "CNY"
        } else if upper.contains("US$") || upper.contains("USD") {
            detectedCurrency = "USD"
        } else if upper.contains("EUR") || trimmed.contains("€") {
            detectedCurrency = "EUR"
        } else if upper.contains("GBP") || trimmed.contains("£") {
            detectedCurrency = "GBP"
        } else if upper.contains("S$") || upper.contains("SGD") {
            detectedCurrency = "SGD"
        }

        // Extract first numeric value (supporting thousands commas like 1,234.56 and leading signs)
        let cleaned = trimmed
            .replacingOccurrences(of: ",", with: "")
            .replacingOccurrences(of: " ", with: "")
        let pattern = #"[0-9]+(?:\.[0-9]+)?"#
        if let range = cleaned.range(of: pattern, options: .regularExpression),
           let value = Double(cleaned[range]) {
            return (abs(value), detectedCurrency)
        }
        return (0, detectedCurrency)
    }

    private static func normalizeDigitsAndPunctuation(_ text: String) -> String {
        var result = ""
        result.reserveCapacity(text.count)
        for scalar in text.unicodeScalars {
            switch scalar.value {
            case 0xFF10...0xFF19: // Fullwidth '０'...'９'
                if let ascii = UnicodeScalar(scalar.value - 0xFF10 + 0x30) {
                    result.unicodeScalars.append(ascii)
                }
            case 0xFF0E: // Fullwidth '．'
                result.append(".")
            case 0xFF0C: // Fullwidth '，'
                result.append(",")
            case 0x00A0, 0x2007, 0x202F: // Non-breaking spaces used by localized currency formatters
                result.append(" ")
            default:
                result.unicodeScalars.append(scalar)
            }
        }
        return result
    }
}
