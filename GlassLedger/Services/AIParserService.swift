import Foundation
#if canImport(UIKit)
import UIKit
#endif

public struct ParsedTransactionResult: Codable, Sendable {
    public var isTransaction: Bool
    public var amount: Double
    public var currency: String
    public var merchant: String
    public var categoryId: String
    public var paymentMethod: String
    public var kind: String
    public var notes: String
    public var confidence: Double
    public var transactionDateISO: String?

    public enum CodingKeys: String, CodingKey {
        case isTransaction
        case amount
        case currency
        case merchant
        case categoryId
        case paymentMethod
        case kind
        case notes
        case confidence
        case transactionDateISO
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.isTransaction = (try? c.decodeIfPresent(Bool.self, forKey: .isTransaction)) ?? true

        if let num = try? c.decode(Double.self, forKey: .amount) {
            self.amount = num
        } else if let str = try? c.decode(String.self, forKey: .amount),
                  let parsed = Double(str.replacingOccurrences(of: ",", with: "")) {
            self.amount = parsed
        } else {
            self.amount = 0
        }

        self.currency = ((try? c.decodeIfPresent(String.self, forKey: .currency)) ?? "HKD").uppercased()
        self.merchant = (try? c.decodeIfPresent(String.self, forKey: .merchant)) ?? ""
        self.categoryId = (try? c.decodeIfPresent(String.self, forKey: .categoryId)) ?? "other"
        self.paymentMethod = (try? c.decodeIfPresent(String.self, forKey: .paymentMethod)) ?? ""
        self.kind = ((try? c.decodeIfPresent(String.self, forKey: .kind)) ?? "expense").lowercased()
        self.notes = (try? c.decodeIfPresent(String.self, forKey: .notes)) ?? ""
        self.confidence = (try? c.decodeIfPresent(Double.self, forKey: .confidence)) ?? 0.85
        self.transactionDateISO = try? c.decodeIfPresent(String.self, forKey: .transactionDateISO)
    }

    public init(
        isTransaction: Bool = true,
        amount: Double,
        currency: String = "HKD",
        merchant: String,
        categoryId: String = "other",
        paymentMethod: String = "Unknown",
        kind: String = "expense",
        notes: String = "",
        confidence: Double = 0.85,
        transactionDateISO: String? = nil
    ) {
        self.isTransaction = isTransaction
        self.amount = amount
        self.currency = currency
        self.merchant = merchant
        self.categoryId = categoryId
        self.paymentMethod = paymentMethod
        self.kind = kind
        self.notes = notes
        self.confidence = confidence
        self.transactionDateISO = transactionDateISO
    }
}

public enum AIParserError: LocalizedError, Sendable {
    case missingAPIKey
    case invalidEndpoint
    case httpError(Int, String)
    case emptyResponse
    case invalidJSON(String)

    public var errorDescription: String? {
        switch self {
        case .missingAPIKey:
            return "API Key 未設定，請在「設定 → AI 解析引擎」填入您的金鑰。"
        case .invalidEndpoint:
            return "AI API 端點網址格式無效。"
        case .httpError(let code, let body):
            return "AI 服務回應錯誤 (HTTP \(code)): \(body.prefix(180))"
        case .emptyResponse:
            return "AI 未回傳任何內容。"
        case .invalidJSON(let raw):
            return "無法解析 AI 回傳的 JSON：\(raw.prefix(180))"
        }
    }
}

public final class AIParserService: Sendable {
    public static let shared = AIParserService()

    public init() {}

    public func parsePayment(
        text: String?,
        imageData: Data?,
        availableCategories: [(id: String, name: String, kind: String)],
        defaultCurrency: String = "HKD",
        settings: AppSettings = .shared
    ) async throws -> ParsedTransactionResult {
        let provider = settings.aiProvider
        let categoryList = availableCategories
            .map { "- \($0.id) (\($0.kind)): \($0.name)" }
            .joined(separator: "\n")

        let systemPrompt = """
        You are an ultra-accurate personal finance transaction parser for an iOS bookkeeping app (GlassLedger).
        Extract transaction details from the user's payment screenshot (WeChat Pay, Alipay, Apple Pay, bank app, food delivery, receipt) or bank SMS/Email text.

        Rules:
        1. If the input is NOT a real financial payment/income (e.g. OTP verification code, ad, login alert, chat message), set isTransaction=false and amount=0.
        2. Extract the FINAL PAID amount (實付金額 / 合計) as a positive number.
        3. Detect currency ISO code accurately: HKD (HK$/港幣/港元), CNY (¥/RMB/人民幣/微信支付默認CNY若無HK$標記), TWD (NT$/新台幣), USD (US$/$), JPY (円/JP¥), EUR (€), GBP (£), MOP. If unclear, use \(defaultCurrency).
        4. Pick the single best `categoryId` from the allowed list below.
        5. Detect `paymentMethod` concisely (e.g. "微信付款", "支付寶", "Apple Pay", "HSBC Visa", "招商銀行信用卡", etc.).
        6. `kind` must be "expense" or "income".
        7. `confidence` is 0.0 to 1.0 reflecting how clear and unambiguous the transaction data is.
        8. `transactionDateISO`: ISO-8601 timestamp if clearly visible on screen/message, otherwise null.
        9. Respond ONLY with a valid JSON object using these exact keys:
           {"isTransaction": true, "amount": 42.0, "currency": "HKD", "merchant": "Starbucks", "categoryId": "coffee", "paymentMethod": "Apple Pay", "kind": "expense", "notes": "", "confidence": 0.95, "transactionDateISO": null}

        Allowed categoryId values:
        \(categoryList)
        """

        let userPrompt: String
        if let text, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            userPrompt = "Parse this payment record into JSON:\n\(text)"
        } else {
            userPrompt = "Parse this payment screenshot into JSON."
        }

        let compressedJPEG = imageData.flatMap { Self.compressImageForAI($0) }

        let rawJSON: String
        switch provider {
        case .gemini:
            let apiKey = KeychainStore.load(for: .geminiAPIKey)
            guard !apiKey.isEmpty else { throw AIParserError.missingAPIKey }
            rawJSON = try await callGeminiInteractions(
                apiKey: apiKey,
                model: settings.geminiModel.isEmpty ? "gemini-helium" : settings.geminiModel,
                systemInstruction: systemPrompt,
                userText: userPrompt,
                jpegData: compressedJPEG
            )
        case .openAICompatible:
            let apiKey = KeychainStore.load(for: .openAIAPIKey)
            guard !apiKey.isEmpty else { throw AIParserError.missingAPIKey }
            rawJSON = try await callOpenAICompatible(
                baseURL: settings.openAIBaseURL,
                apiKey: apiKey,
                model: settings.openAIModel.isEmpty ? "gpt-4o-mini" : settings.openAIModel,
                systemInstruction: systemPrompt,
                userText: userPrompt,
                jpegData: compressedJPEG
            )
        }

        return try Self.decodeResult(from: rawJSON)
    }

    public func classifyMerchant(
        merchant: String,
        amount: Double,
        currency: String,
        cardName: String,
        availableCategories: [(id: String, name: String, kind: String)],
        settings: AppSettings = .shared
    ) async throws -> ParsedTransactionResult {
        let prompt = """
        Apple Pay Transaction:
        Merchant: \(merchant)
        Amount: \(amount) \(currency)
        Card: \(cardName)
        """
        return try await parsePayment(
            text: prompt,
            imageData: nil,
            availableCategories: availableCategories,
            defaultCurrency: currency,
            settings: settings
        )
    }

    public func testConnection(settings: AppSettings = .shared) async throws -> String {
        let testCats = [("coffee", "咖啡飲品", "expense"), ("other", "其他支出", "expense")]
        let res = try await parsePayment(
            text: "Test: Paid HK$42 at Starbucks via Apple Pay",
            imageData: nil,
            availableCategories: testCats,
            defaultCurrency: "HKD",
            settings: settings
        )
        return "OK · \(res.merchant) \(res.currency) \(String(format: "%.2f", res.amount)) [\(res.categoryId)]"
    }

    // MARK: - Native Gemini Interactions API (v1/interactions)

    private func callGeminiInteractions(
        apiKey: String,
        model: String,
        systemInstruction: String,
        userText: String,
        jpegData: Data?
    ) async throws -> String {
        guard let url = URL(string: "https://generativelanguage.googleapis.com/v1/interactions") else {
            throw AIParserError.invalidEndpoint
        }

        var inputParts: [[String: Any]] = [
            ["type": "text", "text": userText]
        ]
        if let jpegData {
            inputParts.append([
                "type": "image",
                "data": jpegData.base64EncodedString(),
                "mime_type": "image/jpeg"
            ])
        }

        let schema: [String: Any] = [
            "type": "object",
            "properties": [
                "isTransaction": ["type": "boolean"],
                "amount": ["type": "number"],
                "currency": ["type": "string"],
                "merchant": ["type": "string"],
                "categoryId": ["type": "string"],
                "paymentMethod": ["type": "string"],
                "kind": ["type": "string", "enum": ["expense", "income"]],
                "notes": ["type": "string"],
                "confidence": ["type": "number"],
                "transactionDateISO": ["type": "string"]
            ],
            "required": ["isTransaction", "amount", "currency", "merchant", "categoryId", "paymentMethod", "kind", "notes", "confidence"]
        ]

        let body: [String: Any] = [
            "model": model,
            "store": false,
            "system_instruction": systemInstruction,
            "input": inputParts,
            "response_format": [
                "type": "text",
                "mime_type": "application/json",
                "schema": schema
            ]
        ]

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 35
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(apiKey, forHTTPHeaderField: "x-goog-api-key")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw AIParserError.emptyResponse
        }
        guard (200...299).contains(http.statusCode) else {
            let errText = String(data: data, encoding: .utf8) ?? ""
            throw AIParserError.httpError(http.statusCode, errText)
        }

        return try Self.extractGeminiInteractionText(from: data)
    }

    // MARK: - OpenAI-Compatible Chat Completions

    private func callOpenAICompatible(
        baseURL: String,
        apiKey: String,
        model: String,
        systemInstruction: String,
        userText: String,
        jpegData: Data?
    ) async throws -> String {
        let cleanedBase = baseURL.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let fullURLString = cleanedBase.hasSuffix("/chat/completions") ? cleanedBase : "\(cleanedBase)/chat/completions"
        guard let url = URL(string: fullURLString) else {
            throw AIParserError.invalidEndpoint
        }

        let userContent: Any
        if let jpegData {
            let b64 = jpegData.base64EncodedString()
            userContent = [
                ["type": "text", "text": userText],
                [
                    "type": "image_url",
                    "image_url": ["url": "data:image/jpeg;base64,\(b64)"]
                ]
            ]
        } else {
            userContent = userText
        }

        let body: [String: Any] = [
            "model": model,
            "messages": [
                ["role": "system", "content": systemInstruction],
                ["role": "user", "content": userContent]
            ],
            "response_format": ["type": "json_object"],
            "temperature": 0.1
        ]

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 25
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw AIParserError.emptyResponse
        }
        guard (200...299).contains(http.statusCode) else {
            let errText = String(data: data, encoding: .utf8) ?? ""
            throw AIParserError.httpError(http.statusCode, errText)
        }

        let decoded = try JSONDecoder().decode(OpenAIChatResponse.self, from: data)
        guard let content = decoded.choices.first?.message.content, !content.isEmpty else {
            throw AIParserError.emptyResponse
        }
        return content
    }

    // MARK: - Helpers

    public static func extractGeminiInteractionText(from data: Data) throws -> String {
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw AIParserError.emptyResponse
        }

        // Modern Interactions API schema: `steps` array with `type == "model_output"`
        if let steps = json["steps"] as? [[String: Any]] {
            var parts: [String] = []
            for step in steps where (step["type"] as? String) == "model_output" {
                if let contents = step["content"] as? [[String: Any]] {
                    for item in contents where (item["type"] as? String) == "text" {
                        if let t = item["text"] as? String {
                            parts.append(t)
                        }
                    }
                }
            }
            let joined = parts.joined()
            if !joined.isEmpty { return joined }
        }

        // Legacy fallback: `outputs` array
        if let outputs = json["outputs"] as? [[String: Any]] {
            for item in outputs.reversed() {
                if let t = item["text"] as? String, !t.isEmpty {
                    return t
                }
            }
        }

        throw AIParserError.emptyResponse
    }

    public static func decodeResult(from rawText: String) throws -> ParsedTransactionResult {
        var cleaned = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.hasPrefix("```") {
            let lines = cleaned.components(separatedBy: .newlines)
            let filtered = lines.dropFirst().dropLast(lines.last?.hasPrefix("```") == true ? 1 : 0)
            cleaned = filtered.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        }

        // Extract outermost JSON object if extra commentary exists
        if let start = cleaned.firstIndex(of: "{"), let end = cleaned.lastIndex(of: "}") {
            cleaned = String(cleaned[start...end])
        }

        guard let data = cleaned.data(using: .utf8) else {
            throw AIParserError.invalidJSON(rawText)
        }
        do {
            return try JSONDecoder().decode(ParsedTransactionResult.self, from: data)
        } catch {
            throw AIParserError.invalidJSON(cleaned)
        }
    }

    private static func compressImageForAI(_ data: Data) -> Data {
        #if canImport(UIKit)
        guard let image = UIImage(data: data) else { return data }
        let maxDimension: CGFloat = 1280
        let size = image.size
        let scale = min(1.0, maxDimension / max(size.width, size.height))
        let targetSize = CGSize(width: size.width * scale, height: size.height * scale)

        let renderer = UIGraphicsImageRenderer(size: targetSize)
        let resized = renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: targetSize))
        }
        return resized.jpegData(compressionQuality: 0.72) ?? data
        #else
        return data
        #endif
    }
}

private struct OpenAIChatResponse: Decodable {
    struct Choice: Decodable {
        struct Message: Decodable {
            let content: String?
        }
        let message: Message
    }
    let choices: [Choice]
}
