import Foundation

public enum DeduplicationDecision {
    case unique
    case autoMergeInto(Transaction)
    case suspectedDuplicate(Transaction)
}

public enum DeduplicationService {
    /// Checks whether a newly captured transaction duplicates a recent transaction within `windowMinutes`.
    /// - Apple Pay + Bank SMS/Email for the same amount within the time window => `.autoMergeInto`
    /// - Same source or ambiguous near-duplicate => `.suspectedDuplicate` (saved into Pending Review so user decides)
    public static func evaluate(
        amount: Double,
        currency: String,
        baseAmountHKD: Double,
        date: Date,
        source: CaptureSource,
        existingTransactions: [Transaction],
        windowMinutes: Int = 5
    ) -> DeduplicationDecision {
        guard amount > 0 else { return .unique }
        let windowSeconds = TimeInterval(max(1, windowMinutes) * 60)
        let normalizedCurrency = currency.uppercased()

        for existing in existingTransactions {
            guard existing.amount > 0 else { continue }
            let delta = abs(existing.date.timeIntervalSince(date))
            guard delta <= windowSeconds else { continue }

            let sameCurrencyExact = existing.currency.uppercased() == normalizedCurrency
                && abs(existing.amount - amount) <= 0.01

            let closeHKD = abs(existing.baseAmountHKD - baseAmountHKD) <= max(0.5, baseAmountHKD * 0.015)

            guard sameCurrencyExact || closeHKD else { continue }

            let pair: Set<CaptureSource> = [existing.source, source]
            if pair == [.applePay, .smsEmail] {
                return .autoMergeInto(existing)
            }
            if pair == [.applePay, .screenshot] && sameCurrencyExact {
                return .autoMergeInto(existing)
            }
            return .suspectedDuplicate(existing)
        }

        return .unique
    }
}
