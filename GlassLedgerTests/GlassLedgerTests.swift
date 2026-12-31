import XCTest
import SwiftData
@testable import GlassLedger

final class GlassLedgerTests: XCTestCase {

    func testMerchantNormalization() {
        XCTAssertEqual(MerchantRule.normalize("  Starbucks Coffee (HK) "), "starbuckscoffeehk")
        XCTAssertEqual(MerchantRule.normalize("星巴克 · 尖沙咀"), "星巴克尖沙咀")
    }

    func testFXConversionRoundTrip() {
        let fx = FXRateService(defaults: UserDefaults(suiteName: "test.fx.\(UUID().uuidString)"))
        let res = fx.convertToHKD(amount: 100.0, currency: "CNY")
        XCTAssertGreaterThan(res.hkd, 100.0) // 100 CNY > 100 HKD at ~0.925 CNY/HKD
        let backToCNY = fx.convertFromHKD(res.hkd, to: "CNY")
        XCTAssertEqual(backToCNY, 100.0, accuracy: 0.1)
    }

    func testDeduplicationMergesApplePayAndBankSMS() {
        let now = Date()
        let applePayTx = Transaction(
            amount: 58.0,
            currency: "HKD",
            baseAmountHKD: 58.0,
            merchant: "McDonald's",
            categoryId: "dining",
            paymentMethod: "Apple Pay (HSBC)",
            source: .applePay,
            date: now
        )

        let decision = DeduplicationService.evaluate(
            amount: 58.0,
            currency: "HKD",
            baseAmountHKD: 58.0,
            date: now.addingTimeInterval(45),
            source: .smsEmail,
            existingTransactions: [applePayTx],
            windowMinutes: 5
        )

        if case .autoMergeInto(let target) = decision {
            XCTAssertEqual(target.id, applePayTx.id)
        } else {
            XCTFail("Expected Apple Pay + SMS within 5 min to auto-merge")
        }
    }

    func testDeduplicationFlagsSameSourceDuplicateForReview() {
        let now = Date()
        let first = Transaction(
            amount: 35.0,
            currency: "CNY",
            baseAmountHKD: 37.84,
            merchant: "瑞幸咖啡",
            categoryId: "coffee",
            paymentMethod: "微信付款",
            source: .screenshot,
            date: now
        )

        let decision = DeduplicationService.evaluate(
            amount: 35.0,
            currency: "CNY",
            baseAmountHKD: 37.84,
            date: now.addingTimeInterval(60),
            source: .screenshot,
            existingTransactions: [first],
            windowMinutes: 5
        )

        if case .suspectedDuplicate(let target) = decision {
            XCTAssertEqual(target.id, first.id)
        } else {
            XCTFail("Expected duplicate screenshot to be flagged as suspectedDuplicate")
        }
    }

    func testExtractGeminiInteractionsStepsText() throws {
        let sampleResponse = """
        {
          "id": "int_abc123",
          "steps": [
            {
              "type": "model_output",
              "content": [
                {
                  "type": "text",
                  "text": "{\\"isTransaction\\":true,\\"amount\\":32.5,\\"currency\\":\\"CNY\\",\\"merchant\\":\\"瑞幸咖啡\\",\\"categoryId\\":\\"coffee\\",\\"paymentMethod\\":\\"微信付款\\",\\"kind\\":\\"expense\\",\\"notes\\":\\"\\",\\"confidence\\":0.96}"
                }
              ]
            }
          ]
        }
        """
        let extracted = try AIParserService.extractGeminiInteractionText(from: Data(sampleResponse.utf8))
        let parsed = try AIParserService.decodeResult(from: extracted)
        XCTAssertTrue(parsed.isTransaction)
        XCTAssertEqual(parsed.amount, 32.5, accuracy: 0.001)
        XCTAssertEqual(parsed.currency, "CNY")
        XCTAssertEqual(parsed.merchant, "瑞幸咖啡")
        XCTAssertEqual(parsed.categoryId, "coffee")
    }

    func testDecodeJSONWithCodeFence() throws {
        let fenced = """
        ```json
        {"isTransaction":false,"amount":0,"currency":"HKD","merchant":"","categoryId":"other","paymentMethod":"","kind":"expense","notes":"OTP","confidence":0.99}
        ```
        """
        let parsed = try AIParserService.decodeResult(from: fenced)
        XCTAssertFalse(parsed.isTransaction)
    }

    func testDecodePartialJSONWithoutOptionalFields() throws {
        let partial = """
        {
          "isTransaction": true,
          "merchant": "Starbucks",
          "amount": 42.0,
          "currency": "HKD",
          "categoryId": "coffee",
          "paymentMethod": "Apple Pay",
          "kind": "expense"
        }
        """
        let parsed = try AIParserService.decodeResult(from: partial)
        XCTAssertTrue(parsed.isTransaction)
        XCTAssertEqual(parsed.merchant, "Starbucks")
        XCTAssertEqual(parsed.amount, 42.0, accuracy: 0.001)
        XCTAssertEqual(parsed.notes, "")
        XCTAssertEqual(parsed.confidence, 0.85, accuracy: 0.001)
    }

    func testApplePayAmountAndCurrencyParsing() {
        let hk = LogApplePayIntent.parseAmountAndCurrency("HK$46.50")
        XCTAssertEqual(hk.amount, 46.5, accuracy: 0.001)
        XCTAssertEqual(hk.currency, "HKD")

        let cn = LogApplePayIntent.parseAmountAndCurrency("CN¥1,280.25")
        XCTAssertEqual(cn.amount, 1280.25, accuracy: 0.001)
        XCTAssertEqual(cn.currency, "CNY")

        let jp = LogApplePayIntent.parseAmountAndCurrency("JP¥980")
        XCTAssertEqual(jp.amount, 980.0, accuracy: 0.001)
        XCTAssertEqual(jp.currency, "JPY")

        let plain = LogApplePayIntent.parseAmountAndCurrency("58.00")
        XCTAssertEqual(plain.amount, 58.0, accuracy: 0.001)
        XCTAssertNil(plain.currency)

        let signedAndSpaced = LogApplePayIntent.parseAmountAndCurrency("-HK$ 46.50")
        XCTAssertEqual(signedAndSpaced.amount, 46.5, accuracy: 0.001)
        XCTAssertEqual(signedAndSpaced.currency, "HKD")

        let suffixCurrency = LogApplePayIntent.parseAmountAndCurrency("128.80 HKD")
        XCTAssertEqual(suffixCurrency.amount, 128.8, accuracy: 0.001)
        XCTAssertEqual(suffixCurrency.currency, "HKD")

        let fullwidth = LogApplePayIntent.parseAmountAndCurrency("￥３５．５０")
        XCTAssertEqual(fullwidth.amount, 35.5, accuracy: 0.001)
        XCTAssertEqual(fullwidth.currency, "CNY")

        let empty = LogApplePayIntent.parseAmountAndCurrency("")
        XCTAssertEqual(empty.amount, 0.0, accuracy: 0.001)
        XCTAssertNil(empty.currency)
    }

    @MainActor
    func testApplePayMissingAmountSavesPendingReviewWithoutDedupCollision() async throws {
        let container = PersistenceController.makeContainer(inMemory: true)
        let context = container.mainContext

        let first = await CapturePipeline.ingestApplePay(
            amount: 0,
            currency: nil,
            merchant: "八達通",
            cardName: "八達通",
            rawAmountDebug: "",
            context: context
        )
        XCTAssertNotNil(first.transactionId)
        XCTAssertFalse(first.wasIgnored)

        let second = await CapturePipeline.ingestApplePay(
            amount: 0,
            currency: nil,
            merchant: "八達通",
            cardName: "八達通",
            rawAmountDebug: "0",
            context: context
        )
        XCTAssertNotNil(second.transactionId)
        XCTAssertNotEqual(first.transactionId, second.transactionId)

        let fetched = try context.fetch(FetchDescriptor<Transaction>())
        XCTAssertEqual(fetched.count, 2)
        XCTAssertTrue(fetched.allSatisfy { $0.status == .pendingReview })
        XCTAssertTrue(fetched.allSatisfy { $0.categoryId == "transport" })
        XCTAssertTrue(fetched.allSatisfy { $0.notes.contains("Apple Pay 未回傳金額") })
    }

    func testDecodeThinkingTagsAndNewlinesAndTruncatedJSON() throws {
        let withThink = """
        <think>Analyzing WeChat screenshot with {braces} inside reasoning...</think>
        ```json
        {"isTransaction":true,"amount":20.00,"currency":"CNY","merchant":"楼下便利店
        分店","categoryId":"groceries","paymentMethod":"微信付款","kind":"expense","confidence":0.92}
        ```
        """
        let parsed1 = try AIParserService.decodeResult(from: withThink)
        XCTAssertEqual(parsed1.amount, 20.0, accuracy: 0.001)
        XCTAssertEqual(parsed1.currency, "CNY")
        XCTAssertEqual(parsed1.categoryId, "groceries")

        // Truncated JSON rescue
        let truncated = #"{"isTransaction":true,"amount":20.00,"currency":"CNY","merchant":"肯德基","categoryId":"dining","paymentMethod":"微信付款","kind":"expense","notes":"正在生"#
        let parsed2 = try AIParserService.decodeResult(from: truncated)
        XCTAssertTrue(parsed2.isTransaction)
        XCTAssertEqual(parsed2.amount, 20.0, accuracy: 0.001)
        XCTAssertEqual(parsed2.merchant, "肯德基")
        XCTAssertEqual(parsed2.categoryId, "dining")
    }

    func testParseISODateFixesHallucinatedOldYear() throws {
        let cal = Calendar.current
        let refNow = try XCTUnwrap(cal.date(from: DateComponents(year: 2026, month: 12, day: 30, hour: 18, minute: 50)))
        let fixed = try XCTUnwrap(CapturePipeline.parseISODate("2023-12-23T13:01:00+08:00", referenceNow: refNow))
        XCTAssertEqual(cal.component(.year, from: fixed), 2026)
        XCTAssertEqual(cal.component(.month, from: fixed), 12)
        XCTAssertEqual(cal.component(.day, from: fixed), 23)

        let noTZ = try XCTUnwrap(CapturePipeline.parseISODate("2026-12-29 14:30:00", referenceNow: refNow))
        XCTAssertEqual(cal.component(.year, from: noTZ), 2026)
        XCTAssertEqual(cal.component(.day, from: noTZ), 29)
    }

    func testResolveRelativeAndNaturalScreenshotDates() throws {
        let cal = Calendar.current
        // Reference: Wednesday, 2026-12-30 19:50
        let refNow = try XCTUnwrap(cal.date(from: DateComponents(year: 2026, month: 12, day: 30, hour: 19, minute: 50)))

        // 1. Explicit month/day without year ("12月23日 下午1:01") -> 2026-12-23 13:01
        let d1 = CapturePipeline.resolveTransactionDate(isoString: "2023-12-23T13:01:00+08:00", rawDateText: "12月23日 下午1:01", referenceNow: refNow)
        XCTAssertEqual(cal.component(.year, from: d1), 2026)
        XCTAssertEqual(cal.component(.month, from: d1), 12)
        XCTAssertEqual(cal.component(.day, from: d1), 23)
        XCTAssertEqual(cal.component(.hour, from: d1), 13)
        XCTAssertEqual(cal.component(.minute, from: d1), 1)

        // 2. Relative "昨天 下午3:15" -> 2026-12-29 15:15
        let d2 = CapturePipeline.resolveTransactionDate(isoString: nil, rawDateText: "昨天 下午3:15", referenceNow: refNow)
        XCTAssertEqual(cal.component(.year, from: d2), 2026)
        XCTAssertEqual(cal.component(.month, from: d2), 12)
        XCTAssertEqual(cal.component(.day, from: d2), 29)
        XCTAssertEqual(cal.component(.hour, from: d2), 15)
        XCTAssertEqual(cal.component(.minute, from: d2), 15)

        // 3. Weekday "星期一 上午8:36" (relative to Wed Dec 30) -> Mon 2026-12-28 08:36
        let d3 = CapturePipeline.resolveTransactionDate(isoString: nil, rawDateText: "星期一 上午8:36", referenceNow: refNow)
        XCTAssertEqual(cal.component(.year, from: d3), 2026)
        XCTAssertEqual(cal.component(.month, from: d3), 12)
        XCTAssertEqual(cal.component(.day, from: d3), 28)
        XCTAssertEqual(cal.component(.hour, from: d3), 8)
        XCTAssertEqual(cal.component(.minute, from: d3), 36)

        // 4. Weekday "星期四 上午8:36" (relative to Wed Dec 30) -> Thu 2026-12-24 08:36
        let d4 = CapturePipeline.resolveTransactionDate(isoString: nil, rawDateText: "星期四 上午8:36", referenceNow: refNow)
        XCTAssertEqual(cal.component(.year, from: d4), 2026)
        XCTAssertEqual(cal.component(.month, from: d4), 12)
        XCTAssertEqual(cal.component(.day, from: d4), 24)

        // 5. No date visible on screenshot (only amount) -> defaults to today (refNow)
        let d5 = CapturePipeline.resolveTransactionDate(isoString: nil, rawDateText: nil, referenceNow: refNow)
        XCTAssertEqual(d5, refNow)
    }

    @MainActor
    func testApplePayPipelineUsesMerchantRuleAndBackupRoundTrip() async throws {
        let container = PersistenceController.makeContainer(inMemory: true)
        let context = container.mainContext

        CapturePipeline.learnMerchantRule(
            merchant: "Starbucks Coffee HK",
            categoryId: "coffee",
            paymentMethod: "Apple Pay",
            context: context
        )

        let outcome = await CapturePipeline.ingestApplePay(
            amount: 45.0,
            currency: "HKD",
            merchant: "Starbucks Coffee HK",
            cardName: "HSBC Red",
            context: context
        )

        XCTAssertNotNil(outcome.transactionId)
        XCTAssertFalse(outcome.wasMerged)

        let fetched = try context.fetch(FetchDescriptor<Transaction>())
        XCTAssertEqual(fetched.count, 1)
        XCTAssertEqual(fetched[0].categoryId, "coffee")
        XCTAssertEqual(fetched[0].status, .confirmed)

        // Test JSON backup & restore into fresh container
        let backupData = try DataBackupService.exportJSON(context: context)
        let secondContainer = PersistenceController.makeContainer(inMemory: true)
        let imported = try DataBackupService.importJSON(backupData, context: secondContainer.mainContext)
        XCTAssertEqual(imported, 1)
    }
}
