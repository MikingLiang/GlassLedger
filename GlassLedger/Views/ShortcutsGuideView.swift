import SwiftUI
import SwiftData

struct ShortcutsGuideView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(\.modelContext) private var modelContext

    @State private var simResult: String = ""
    @State private var isSimulating: Bool = false

    private var l10n: L10n { settings.l10n }

    var body: some View {
        ZStack {
            AmbientMeshBackground()

            ScrollView {
                VStack(spacing: 16) {
                    guideCard(
                        icon: "apple.logo",
                        tint: .blue,
                        title: "1. Apple Pay 全自動無感記賬",
                        subtitle: "刷 Apple Pay 瞬間自動寫入，完全不需要解鎖或開啟 App。",
                        steps: [
                            "打開 iPhone 內建「捷徑 (Shortcuts)」App → 切換到底部「自動化」分頁。",
                            "點右上角「+」→ 選擇「交易 (Transaction)」→ 勾選你的卡片並選「立即執行」→ 下一步。",
                            "點左上角灰色「製作新捷徑」→ 搜尋 GlassLedger 加入「記錄 Apple Pay 交易」。",
                            "點「金額／數量」→ 選「捷徑輸入」→ 再點一次藍色膠囊將類型改為「交易」→ 選「數量」（會自動識別 HK$/CN¥ 等幣別）。",
                            "同樣用「捷徑輸入（交易）」把「商戶名稱」綁定為「商戶」、「卡或票證」綁定為「卡或票證」即可！"
                        ]
                    )

                    guideCard(
                        icon: "camera.viewfinder",
                        tint: .green,
                        title: "2. 微信付款 / 支付寶一鍵截圖記賬",
                        subtitle: "停在付款成功頁面輕敲背面兩下（或按 Action Button），AI 秒識別且不留截圖在相簿。",
                        steps: [
                            "打開「捷徑」App →「所有捷徑」點右上角「+」新增捷徑，命名為「截圖記賬」。",
                            "加入第 1 個動作：「擷取螢幕截圖 (Take Screenshot)」。",
                            "加入第 2 個動作：搜尋 GlassLedger →「識別付款截圖並記賬」，截圖參數自動接上一步輸出。",
                            "打開 iPhone「設定 → 輔助使用 → 觸控 → 背面輕點 → 點兩下」（或 iPhone 15 Pro+ 動作按鈕），綁定「截圖記賬」即可！"
                        ]
                    )

                    guideCard(
                        icon: "message.badge.filled.fill",
                        tint: .purple,
                        title: "3. 銀行簡訊 / Email 消費通知自動記賬",
                        subtitle: "收到刷卡簡訊自動入賬；若剛刷過 Apple Pay 會自動去重合併，廣告與驗證碼會被 AI 過濾。",
                        steps: [
                            "在「捷徑 → 自動化」點「+」→ 選擇「訊息 (Message)」或「電子郵件 (Email)」。",
                            "填入銀行通知關鍵字（如「消費」、「簽賬」、「扣款」、「HKD」、「RMB」）並選「立即執行」。",
                            "加入 GlassLedger 的「識別銀行簡訊／郵件並記賬」動作。",
                            "將「通知內文」綁定為「捷徑輸入（訊息內容）」，寄件人綁定為「寄件人」。"
                        ]
                    )

                    // Interactive Simulator to test the pipeline immediately!
                    LiquidGlassCard(cornerRadius: 24, tint: .orange, padding: 18) {
                        VStack(alignment: .leading, spacing: 12) {
                            Label("一鍵模擬測試自動記賬管線", systemImage: "wand.and.stars")
                                .font(.headline)
                            Text("不用等實際刷卡，直接測試本地商家規則、AI 解析、匯率換算、去重合併與推播通知是否正常運作。")
                                .font(.caption)
                                .foregroundStyle(.secondary)

                            HStack(spacing: 10) {
                                Button {
                                    Task { await simulateApplePay() }
                                } label: {
                                    Text("模擬 Apple Pay")
                                        .font(.caption.weight(.semibold))
                                        .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(LiquidGlassPillButtonStyle(tint: .blue))
                                .disabled(isSimulating)

                                Button {
                                    Task { await simulateBankSMS() }
                                } label: {
                                    Text("模擬銀行簡訊")
                                        .font(.caption.weight(.semibold))
                                        .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(LiquidGlassPillButtonStyle(tint: .purple))
                                .disabled(isSimulating)
                            }

                            if isSimulating {
                                HStack(spacing: 8) {
                                    ProgressView().controlSize(.small)
                                    Text("執行中...")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            } else if !simResult.isEmpty {
                                Text(simResult)
                                    .font(.caption)
                                    .padding(10)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))
                            }
                        }
                    }
                }
                .padding(16)
                .padding(.bottom, 24)
            }
        }
        .navigationTitle(l10n.shortcutsGuideTitle)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func guideCard(icon: String, tint: Color, title: String, subtitle: String, steps: [String]) -> some View {
        LiquidGlassCard(cornerRadius: 24, tint: tint, padding: 18) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    Image(systemName: icon)
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(tint)
                        .frame(width: 36, height: 36)
                        .background(tint.opacity(0.15), in: Circle())
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title)
                            .font(.subheadline.weight(.bold))
                        Text(subtitle)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Divider().opacity(0.25)

                VStack(alignment: .leading, spacing: 8) {
                    ForEach(Array(steps.enumerated()), id: \.offset) { idx, step in
                        HStack(alignment: .top, spacing: 8) {
                            Text("\(idx + 1)")
                                .font(.caption2.bold())
                                .foregroundStyle(.white)
                                .frame(width: 18, height: 18)
                                .background(tint, in: Circle())
                            Text(step)
                                .font(.caption)
                                .foregroundStyle(.primary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
        }
    }

    private func simulateApplePay() async {
        isSimulating = true
        defer { isSimulating = false }
        let outcome = await CapturePipeline.ingestApplePay(
            amount: 46.0,
            currency: "HKD",
            merchant: "Starbucks Coffee HK",
            cardName: "HSBC Red",
            context: modelContext,
            settings: settings
        )
        simResult = outcome.summary
    }

    private func simulateBankSMS() async {
        isSimulating = true
        defer { isSimulating = false }
        let sample = "【招商銀行】您尾號8821信用卡於微信支付-瑞幸咖啡消費人民幣28.50元，當前可用額度充足。"
        let outcome = await CapturePipeline.ingestMessage(
            text: sample,
            sender: "CMB",
            context: modelContext,
            settings: settings
        )
        simResult = outcome.summary
    }
}
