import Foundation
import Observation

public enum AIProviderType: String, CaseIterable, Identifiable, Codable, Sendable {
    case gemini = "gemini"
    case openAICompatible = "openai_compatible"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .gemini: return "Google Gemini (Native)"
        case .openAICompatible: return "OpenAI Compatible"
        }
    }
}

public enum SupportedCurrency: String, CaseIterable, Identifiable, Codable, Sendable {
    case HKD
    case CNY
    case TWD
    case USD
    case JPY
    case EUR
    case GBP
    case SGD
    case MOP

    public var id: String { rawValue }

    public var symbol: String {
        switch self {
        case .HKD: return "HK$"
        case .CNY: return "¥"
        case .TWD: return "NT$"
        case .USD: return "$"
        case .JPY: return "JP¥"
        case .EUR: return "€"
        case .GBP: return "£"
        case .SGD: return "S$"
        case .MOP: return "MOP$"
        }
    }
}

@Observable
public final class AppSettings {
    public static let shared = AppSettings()

    private let defaults: UserDefaults

    public var language: AppLanguage {
        didSet { defaults.set(language.rawValue, forKey: Keys.language) }
    }

    public var displayCurrency: String {
        didSet { defaults.set(displayCurrency, forKey: Keys.displayCurrency) }
    }

    public var aiProvider: AIProviderType {
        didSet { defaults.set(aiProvider.rawValue, forKey: Keys.aiProvider) }
    }

    public var geminiModel: String {
        didSet { defaults.set(geminiModel, forKey: Keys.geminiModel) }
    }

    public var openAIBaseURL: String {
        didSet { defaults.set(openAIBaseURL, forKey: Keys.openAIBaseURL) }
    }

    public var openAIModel: String {
        didSet { defaults.set(openAIModel, forKey: Keys.openAIModel) }
    }

    public var autoNotify: Bool {
        didSet { defaults.set(autoNotify, forKey: Keys.autoNotify) }
    }

    public var dedupWindowMinutes: Int {
        didSet { defaults.set(dedupWindowMinutes, forKey: Keys.dedupWindowMinutes) }
    }

    public var l10n: L10n { L10n(language) }

    private enum Keys {
        static let language = "gl.language"
        static let displayCurrency = "gl.displayCurrency"
        static let aiProvider = "gl.aiProvider"
        static let geminiModel = "gl.geminiModel"
        static let openAIBaseURL = "gl.openAIBaseURL"
        static let openAIModel = "gl.openAIModel"
        static let autoNotify = "gl.autoNotify"
        static let dedupWindowMinutes = "gl.dedupWindowMinutes"
    }

    public init(defaults: UserDefaults? = nil) {
        let store = defaults ?? UserDefaults(suiteName: PersistenceController.appGroupID) ?? .standard
        self.defaults = store

        let savedLang = store.string(forKey: Keys.language).flatMap(AppLanguage.init(rawValue:)) ?? .zhHant
        self.language = savedLang
        self.displayCurrency = store.string(forKey: Keys.displayCurrency) ?? "HKD"
        self.aiProvider = store.string(forKey: Keys.aiProvider).flatMap(AIProviderType.init(rawValue:)) ?? .gemini
        self.geminiModel = store.string(forKey: Keys.geminiModel) ?? "gemini-helium"
        self.openAIBaseURL = store.string(forKey: Keys.openAIBaseURL) ?? "https://api.openai.com/v1"
        self.openAIModel = store.string(forKey: Keys.openAIModel) ?? "gpt-4o-mini"
        self.autoNotify = store.object(forKey: Keys.autoNotify) as? Bool ?? true
        let dedup = store.integer(forKey: Keys.dedupWindowMinutes)
        self.dedupWindowMinutes = dedup > 0 ? dedup : 5
    }

    /// One-tap toggle between HKD and CNY on Dashboard
    public func toggleHKDCNY() {
        if displayCurrency == "HKD" {
            displayCurrency = "CNY"
        } else {
            displayCurrency = "HKD"
        }
    }
}
