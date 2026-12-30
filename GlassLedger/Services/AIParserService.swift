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
    public var rawDateText: String?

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
        case rawDateText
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
        self.rawDateText = try? c.decodeIfPresent(String.self, forKey: .rawDateText)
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
        transactionDateISO: String? = nil,
        rawDateText: String? = nil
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
        self.rawDateText = rawDateText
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

        let now = Date()
        let cal = Calendar.current
        let nowFormatter = ISO8601DateFormatter()
        nowFormatter.timeZone = .current
        let nowISO = nowFormatter.string(from: now)
        let currentYear = cal.component(.year, from: now)

        let zhWeekdays = ["", "星期日", "星期一", "星期二", "星期三", "星期四", "星期五", "星期六"]
        let dayFmt = DateFormatter()
        dayFmt.locale = Locale(identifier: "en_US_POSIX")
        dayFmt.timeZone = .current
        dayFmt.dateFormat = "yyyy-MM-dd"
        let recentCalendarTable = (0..<7).compactMap { offset -> String? in
            guard let d = cal.date(byAdding: .day, value: -offset, to: now) else { return nil }
            let wd = zhWeekdays[cal.component(.weekday, from: d)]
            let label = offset == 0 ? "今天" : (offset == 1 ? "昨天" : (offset == 2 ? "前天" : "\(offset)天前"))
            return "\(label)=\(dayFmt.string(from: d))(\(wd))"
        }.joined(separator: ", ")

        let systemPrompt = """
        You are an ultra-accurate personal finance transaction parser for an iOS bookkeeping app (GlassLedger).
        Current local date/time: \(nowISO) (Year: \(currentYear)).
        Recent 7-day calendar reference: \(recentCalendarTable).
        Extract transaction details from the user's payment screenshot (WeChat Pay, WeChat Pay HK, Alipay, Apple Pay, bank app, food delivery, receipt) or bank SMS/Email text.

        Rules:
        1. If the input is NOT a real financial payment/income (e.g. OTP verification code, ad, login alert, chat message), set isTransaction=false and amount=0.
        2. Extract the FINAL PAID amount (實付金額 / 付款金額 / 合計) as a positive number.
        3. Detect currency ISO code accurately: HKD (HK$/港幣/港元), CNY (¥/RMB/人民幣/微信支付默認CNY若無HK$標記), TWD (NT$/新台幣), USD (US$/$), JPY (円/JP¥), EUR (€), GBP (£), MOP. If unclear, use \(defaultCurrency).
        4. Pick the single best `categoryId` from the allowed list below.
        5. Detect `paymentMethod` concisely (e.g. "WeChat Pay HK", "微信付款", "支付寶", "Apple Pay", "恆生銀行", "HSBC Visa", etc.).
        6. `kind` must be "expense" or "income".
        7. `confidence` is 0.0 to 1.0 reflecting how clear and unambiguous the transaction data is.
        8. Date extraction (VERY IMPORTANT):
           - `rawDateText`: Copy the EXACT date/time label shown on screen for THIS transaction (e.g. "12月23日 下午1:01", "星期一 上午8:36", "昨天 15:20", "2026-12-28 19:30"). For WeChat Pay / WeChat Pay HK chat-style voucher lists, ALWAYS read the timestamp DIRECTLY ABOVE the main payment card (never the timestamp below it belonging to another card). If NO date/time is shown on the screenshot (only amount), set `rawDateText` to null.
           - `transactionDateISO`: Resolve `rawDateText` into ISO-8601 using the exact 7-day calendar reference above (e.g. "\(currentYear)-12-23T13:01:00+08:00"). NEVER guess an old year like 2023/2024 when no year is printed. If NO date is visible on screen, set `transactionDateISO` to null.
        9. Respond ONLY with a valid JSON object using these exact keys:
           {"isTransaction": true, "amount": 42.0, "currency": "HKD", "merchant": "Starbucks", "categoryId": "coffee", "paymentMethod": "Apple Pay", "kind": "expense", "notes": "", "confidence": 0.95, "rawDateText": "12月23日 下午1:01", "transactionDateISO": "\(currentYear)-12-23T13:01:00+08:00"}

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
                "rawDateText": ["type": "string"],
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

        var body: [String: Any] = [
            "model": model,
            "messages": [
                ["role": "system", "content": systemInstruction],
                ["role": "user", "content": userContent]
            ],
            "response_format": ["type": "json_object"],
            "max_tokens": 1024,
            "temperature": 0.1
        ]

        func sendRequest(with payload: [String: Any]) async throws -> (Data, HTTPURLResponse) {
            var request = URLRequest(url: url)
            request.httpMethod = "POST"
            request.timeoutInterval = 40
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
            request.httpBody = try JSONSerialization.data(withJSONObject: payload)

            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                throw AIParserError.emptyResponse
            }
            return (data, http)
        }

        var (data, http) = try await sendRequest(with: body)
        if http.statusCode == 400 {
            let errText = String(data: data, encoding: .utf8) ?? ""
            if errText.localizedCaseInsensitiveContains("response_format") || errText.localizedCaseInsensitiveContains("json_object") {
                body.removeValue(forKey: "response_format")
                (data, http) = try await sendRequest(with: body)
            }
        }

        guard (200...299).contains(http.statusCode) else {
            let errText = String(data: data, encoding: .utf8) ?? ""
            throw AIParserError.httpError(http.statusCode, errText)
        }

        return try Self.extractOpenAIContent(from: data)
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

    public static func extractOpenAIContent(from data: Data) throws -> String {
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let choices = json["choices"] as? [[String: Any]],
              let first = choices.first,
              let message = first["message"] as? [String: Any] else {
            throw AIParserError.emptyResponse
        }
        if let str = message["content"] as? String, !str.isEmpty {
            return str
        }
        if let parts = message["content"] as? [[String: Any]] {
            let text = parts.compactMap { $0["text"] as? String }.joined()
            if !text.isEmpty { return text }
        }
        throw AIParserError.emptyResponse
    }

    public static func decodeResult(from rawText: String) throws -> ParsedTransactionResult {
        var cleaned = rawText.trimmingCharacters(in: .whitespacesAndNewlines)

        // 1. Strip <think>...</think> reasoning blocks (common in GLM / DeepSeek / Qwen thinking models)
        if let thinkRegex = try? NSRegularExpression(pattern: #"<think>[\s\S]*?</think>"#, options: [.caseInsensitive]) {
            let range = NSRange(cleaned.startIndex..., in: cleaned)
            cleaned = thinkRegex.stringByReplacingMatches(in: cleaned, range: range, withTemplate: "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }
        // Strip unclosed <think> prefix if model jumped straight to JSON or vice-versa
        if cleaned.lowercased().hasPrefix("<think>") {
            cleaned = cleaned.replacingOccurrences(of: "<think>", with: "", options: .caseInsensitive)
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }

        // 2. Strip markdown code fences if present
        if let fenceRegex = try? NSRegularExpression(pattern: #"```(?:json)?\s*([\s\S]*?)```"#, options: [.caseInsensitive]),
           let match = fenceRegex.firstMatch(in: cleaned, range: NSRange(cleaned.startIndex..., in: cleaned)),
           let innerRange = Range(match.range(at: 1), in: cleaned) {
            cleaned = String(cleaned[innerRange]).trimmingCharacters(in: .whitespacesAndNewlines)
        }

        // 3. Extract all balanced {...} candidates and try decoding (last to first)
        let candidates = extractBalancedJSONObjects(from: cleaned)
        for candidate in candidates.reversed() {
            if let decoded = tryDecodeJSONString(candidate) {
                return decoded
            }
            let sanitized = sanitizeControlCharactersInsideStrings(candidate)
            if let decoded = tryDecodeJSONString(sanitized) {
                return decoded
            }
        }

        // 4. Fallback: outer {...} slice with control-char sanitization
        if let start = cleaned.firstIndex(of: "{"), let end = cleaned.lastIndex(of: "}"), start < end {
            let slice = sanitizeControlCharactersInsideStrings(String(cleaned[start...end]))
            if let decoded = tryDecodeJSONString(slice) {
                return decoded
            }
        }

        // 5. Truncated JSON rescue (e.g. free vision model cut off near the end of output)
        if let rescued = rescuePartialTransactionJSON(cleaned) {
            return rescued
        }

        throw AIParserError.invalidJSON(cleaned)
    }

    private static func tryDecodeJSONString(_ str: String) -> ParsedTransactionResult? {
        guard let data = str.data(using: .utf8) else { return nil }
        if let decoded = try? JSONDecoder().decode(ParsedTransactionResult.self, from: data) {
            return decoded
        }
        // Flexible JSONSerialization fallback (handles numeric strings, int booleans, non-string notes, etc.)
        guard let obj = (try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed])) as? [String: Any] else {
            return nil
        }
        let isTx: Bool
        if let b = obj["isTransaction"] as? Bool {
            isTx = b
        } else if let n = obj["isTransaction"] as? NSNumber {
            isTx = n.boolValue
        } else if let s = obj["isTransaction"] as? String {
            isTx = s.lowercased() != "false"
        } else {
            isTx = true
        }

        let amount: Double
        if let n = obj["amount"] as? NSNumber {
            amount = n.doubleValue
        } else if let s = obj["amount"] as? String {
            let numStr = s.replacingOccurrences(of: ",", with: "")
            amount = Double(numStr) ?? 0
        } else {
            amount = 0
        }

        let currency = (obj["currency"] as? String ?? "HKD").uppercased()
        let merchant = obj["merchant"] as? String ?? ""
        let categoryId = obj["categoryId"] as? String ?? "other"
        let paymentMethod = obj["paymentMethod"] as? String ?? ""
        let kind = (obj["kind"] as? String ?? "expense").lowercased()
        let notes = obj["notes"] as? String ?? ""
        let confidence: Double = (obj["confidence"] as? NSNumber)?.doubleValue ?? 0.85
        let dateISO = obj["transactionDateISO"] as? String
        let rawDate = obj["rawDateText"] as? String

        return ParsedTransactionResult(
            isTransaction: isTx,
            amount: amount,
            currency: currency,
            merchant: merchant,
            categoryId: categoryId,
            paymentMethod: paymentMethod,
            kind: kind,
            notes: notes,
            confidence: confidence,
            transactionDateISO: dateISO,
            rawDateText: rawDate
        )
    }

    private static func extractBalancedJSONObjects(from text: String) -> [String] {
        var results: [String] = []
        var depth = 0
        var inString = false
        var escaped = false
        var startIdx: String.Index?

        for idx in text.indices {
            let ch = text[idx]
            if inString {
                if escaped {
                    escaped = false
                } else if ch == "\\" {
                    escaped = true
                } else if ch == "\"" {
                    inString = false
                }
                continue
            }
            if ch == "\"" {
                inString = true
            } else if ch == "{" {
                if depth == 0 { startIdx = idx }
                depth += 1
            } else if ch == "}" {
                if depth > 0 {
                    depth -= 1
                    if depth == 0, let s = startIdx {
                        results.append(String(text[s...idx]))
                        startIdx = nil
                    }
                }
            }
        }
        return results
    }

    private static func sanitizeControlCharactersInsideStrings(_ json: String) -> String {
        var out = ""
        out.reserveCapacity(json.count)
        var inString = false
        var escaped = false

        for ch in json {
            if inString {
                if escaped {
                    out.append(ch)
                    escaped = false
                    continue
                }
                if ch == "\\" {
                    out.append(ch)
                    escaped = true
                    continue
                }
                if ch == "\"" {
                    out.append(ch)
                    inString = false
                    continue
                }
                if ch == "\n" {
                    out.append("\\n")
                    continue
                }
                if ch == "\r" {
                    out.append("\\r")
                    continue
                }
                if ch == "\t" {
                    out.append("\\t")
                    continue
                }
                out.append(ch)
            } else {
                if ch == "\"" { inString = true }
                out.append(ch)
            }
        }
        return out
    }

    private static func rescuePartialTransactionJSON(_ text: String) -> ParsedTransactionResult? {
        func extractString(_ key: String) -> String? {
            let pattern = "\"\(key)\"\\s*:\\s*\"([^\"]*)\""
            guard let regex = try? NSRegularExpression(pattern: pattern),
                  let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
                  let range = Range(match.range(at: 1), in: text) else {
                return nil
            }
            return String(text[range])
        }

        func extractNumber(_ key: String) -> Double? {
            let pattern = "\"\(key)\"\\s*:\\s*\"?([0-9]+(?:\\.[0-9]+)?)\"?"
            guard let regex = try? NSRegularExpression(pattern: pattern),
                  let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
                  let range = Range(match.range(at: 1), in: text) else {
                return nil
            }
            return Double(text[range])
        }

        let isFalse = text.range(of: #""isTransaction"\s*:\s*false"#, options: .regularExpression) != nil
        if isFalse {
            return ParsedTransactionResult(isTransaction: false, amount: 0, merchant: "")
        }

        guard let amount = extractNumber("amount"), amount > 0 else {
            return nil
        }

        return ParsedTransactionResult(
            isTransaction: true,
            amount: amount,
            currency: (extractString("currency") ?? "HKD").uppercased(),
            merchant: extractString("merchant") ?? "付款截圖",
            categoryId: extractString("categoryId") ?? "other",
            paymentMethod: extractString("paymentMethod") ?? "微信付款",
            kind: (extractString("kind") ?? "expense").lowercased(),
            notes: extractString("notes") ?? "",
            confidence: min(extractNumber("confidence") ?? 0.78, 0.8),
            transactionDateISO: extractString("transactionDateISO"),
            rawDateText: extractString("rawDateText")
        )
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
