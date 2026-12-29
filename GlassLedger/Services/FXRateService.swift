import Foundation
import Observation

@Observable
public final class FXRateService {
    public static let shared = FXRateService()

    /// Rates expressed as: 1 HKD = rates[CURRENCY]
    public private(set) var ratesFromHKD: [String: Double]
    public private(set) var lastUpdated: Date?
    public private(set) var isRefreshing: Bool = false

    private let defaults: UserDefaults

    private enum Keys {
        static let rates = "gl.fx.ratesFromHKD"
        static let updatedAt = "gl.fx.updatedAt"
    }

    public static let fallbackRatesFromHKD: [String: Double] = [
        "HKD": 1.0,
        "CNY": 0.925,
        "TWD": 4.16,
        "USD": 0.1285,
        "JPY": 19.65,
        "EUR": 0.118,
        "GBP": 0.101,
        "SGD": 0.172,
        "MOP": 1.03,
        "KRW": 178.0,
        "AUD": 0.197,
        "CAD": 0.178
    ]

    public init(defaults: UserDefaults? = nil) {
        let store = defaults ?? UserDefaults(suiteName: PersistenceController.appGroupID) ?? .standard
        self.defaults = store

        if let saved = store.dictionary(forKey: Keys.rates) as? [String: Double], !saved.isEmpty {
            var merged = Self.fallbackRatesFromHKD
            for (k, v) in saved where v > 0 {
                merged[k.uppercased()] = v
            }
            self.ratesFromHKD = merged
        } else {
            self.ratesFromHKD = Self.fallbackRatesFromHKD
        }
        self.lastUpdated = store.object(forKey: Keys.updatedAt) as? Date
    }

    /// Converts an amount in `currency` into HKD, returning both the HKD value and the rate (1 unit of currency = X HKD).
    public func convertToHKD(amount: Double, currency: String) -> (hkd: Double, rateToHKD: Double) {
        let code = currency.uppercased()
        if code == "HKD" {
            return (round2(amount), 1.0)
        }
        let perHKD = ratesFromHKD[code] ?? Self.fallbackRatesFromHKD[code] ?? 1.0
        guard perHKD > 0 else { return (round2(amount), 1.0) }
        let rateToHKD = 1.0 / perHKD
        return (round2(amount * rateToHKD), rateToHKD)
    }

    /// Converts an HKD amount to the requested display currency (e.g. HKD -> CNY).
    public func convertFromHKD(_ hkdAmount: Double, to targetCurrency: String) -> Double {
        let code = targetCurrency.uppercased()
        if code == "HKD" { return round2(hkdAmount) }
        let perHKD = ratesFromHKD[code] ?? Self.fallbackRatesFromHKD[code] ?? 1.0
        return round2(hkdAmount * perHKD)
    }

    /// Returns display value of a transaction in the user's selected display currency.
    /// If the transaction's native currency already matches displayCurrency, returns its exact native amount.
    public func displayAmount(for transaction: Transaction, in targetCurrency: String) -> Double {
        let target = targetCurrency.uppercased()
        if transaction.currency.uppercased() == target {
            return transaction.amount
        }
        return convertFromHKD(transaction.baseAmountHKD, to: target)
    }

    public func hkdToCNYRateString() -> String {
        let rate = ratesFromHKD["CNY"] ?? Self.fallbackRatesFromHKD["CNY"] ?? 0.925
        return String(format: "1 HKD ≈ %.3f CNY", rate)
    }

    public func refreshIfStale() async {
        if let lastUpdated, Date().timeIntervalSince(lastUpdated) < 6 * 3600 {
            return
        }
        await refreshNow()
    }

    @MainActor
    public func refreshNow() async {
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }

        guard let url = URL(string: "https://open.er-api.com/v6/latest/HKD") else { return }
        var request = URLRequest(url: url)
        request.timeoutInterval = 10

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else { return }
            let decoded = try JSONDecoder().decode(ERAPIResponse.self, from: data)
            guard decoded.result == "success", !decoded.rates.isEmpty else { return }

            var merged = Self.fallbackRatesFromHKD
            for (k, v) in decoded.rates where v > 0 {
                merged[k.uppercased()] = v
            }
            merged["HKD"] = 1.0

            self.ratesFromHKD = merged
            let now = Date()
            self.lastUpdated = now
            defaults.set(merged, forKey: Keys.rates)
            defaults.set(now, forKey: Keys.updatedAt)
        } catch {
            // Silently retain cached/fallback rates when offline
        }
    }

    private func round2(_ value: Double) -> Double {
        (value * 100).rounded() / 100
    }
}

private struct ERAPIResponse: Decodable {
    let result: String
    let rates: [String: Double]
}
