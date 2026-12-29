# GlassLedger — iOS Liquid Glass 自動記賬 App

專為 iOS 打造的原生 **Swift / SwiftUI** 自動記賬 App，採用 **Apple Liquid Glass（液態玻璃）** 視覺語言（支援 iOS 18+，於 iOS 26 自動啟用原生 `glassEffect`），並針對 **Windows 無 Mac 開發環境** 配置了 **XcodeGen + GitHub Actions 自動編譯未簽章 `.ipa`**，可直接透過 **AltStore / SideStore** 免費安裝到你的 iPhone！

---

## 核心特色

1. **三大自動記賬通道（基於 iOS Shortcuts + App Intents，全背景靜默執行）**
   - **Apple Pay 全自動**：捷徑「交易 (Transaction)」自動化，刷卡瞬間寫入金額、商家與卡片。
   - **微信付款 / 支付寶 / 任意 App 一鍵截圖記賬**：設定「輕敲背面兩下」或「Action Button」自動截圖並交給多模態 AI 解析，不留截圖在相簿。
   - **銀行簡訊 / Email 消費通知**：自動過濾廣告與驗證碼，解析消費通知並與 Apple Pay 透過時間窗自動去重合併。
2. **混合解析引擎（本地快取優先 + 雲端多模態 AI）**
   - 本地**商家記憶規則**命中時 0 秒入賬、零 API 消耗。
   - 支援原生 **Google Gemini API (`v1/interactions`, 預設 `gemini-helium`, `store: false`)**，同時相容自訂 **OpenAI 格式端點**（OpenAI / OpenRouter / 中轉站），API Key 安全存於 iOS Keychain。
3. **多幣別與一鍵 HKD ⇄ CNY 實時匯率切換**
   - 每筆明細保留原幣別與記賬當下匯率快照，首頁預設 **HKD**，右上角點一下即可依實時匯率切換 **HKD ⇄ CNY** 統計檢視。
4. **靜默入賬推播 + 待確認佇列 + 離線容錯**
   - 記賬後自動推播通知，長按通知可直接「修改分類」或「撤銷此筆」。
   - 低信心度或疑似重複自動標記進「待確認收件匣」；無網路時自動暫存並於連線後一鍵重試 AI 解析。
5. **WidgetKit 桌面小工具 + 完整 JSON / CSV 備份**
   - 支援 Small / Medium 主畫面小工具，並預留 CloudKit 相容資料結構（未來升級付費開發者帳號即可無痛開啟 iCloud 同步）。

---

## Windows 免費編譯與安裝到 iPhone 步驟

### 1. 推送到 GitHub 自動打包 `.ipa`
1. 在 GitHub 建立一個私人（Private）Repository，將本專案推送上去：
   ```powershell
   cd C:\Users\PC\.gemini\antigravity\scratch\GlassLedger
   git init
   git add .
   git commit -m "Initial GlassLedger iOS app"
   git branch -M main
   git remote add origin https://github.com/<你的帳號>/GlassLedger.git
   git push -u origin main
   ```
2. 前往 GitHub 專案頁面的 **Actions** 分頁 → 點擊 **Build GlassLedger Unsigned IPA**。
3. 等待約 3–5 分鐘編譯與單元測試完成後，在底部 **Artifacts** 下載 `GlassLedger.ipa`。
   > **免費 Apple ID 3 個 App ID 限制提示**：預設版本包含主 App + Widget 小工具（共佔 2 個 App ID）。若你的 AltStore 已經裝了其他自簽 App，可以在 Actions 點擊 **Run workflow** 並將 `include_widget` 選為 `false`，改打包僅佔 1 個 App ID 的 `GlassLedger-nowidget.ipa`。

### 2. 使用 AltStore / SideStore 安裝到 iPhone
1. 在 Windows 安裝 [AltStore](https://altstore.io/)（或使用無線續簽的 [SideStore](https://sidestore.io/)）。
2. 將下載好的 `GlassLedger.ipa` 傳到 iPhone（透過 AirDrop / iCloud Drive / 檔案 App）。
3. 打開手機上的 AltStore / SideStore → 點左上角 **+** 選擇 `GlassLedger.ipa` 即可自動以免費 Apple ID 簽章並安裝。

---

## 首次啟動快速設定（3 分鐘）

1. **填入 AI API Key**：開啟 GlassLedger →「設定」→ 貼上你的 [Google AI Studio Gemini API Key](https://aistudio.google.com/apikey)（或切換為自訂 OpenAI 相容端點），點「測試 AI 連線」確認通過。
2. **設定三大捷徑自動化**：進入「設定 → iOS 捷徑自動化設定教學」，照畫面步驟配置：
   - **Apple Pay**：捷徑 → 自動化 → 交易 → 立即執行 → GlassLedger「記錄 Apple Pay 交易」。
   - **微信 / 支付寶截圖**：捷徑 → 新增捷徑（擷取螢幕截圖 → GlassLedger「識別付款截圖並記賬」）→ 綁定到 iPhone「設定 → 輔助使用 → 觸控 → 背面輕點 → 點兩下」。
   - **銀行簡訊 / 郵件**：捷徑 → 自動化 → 訊息 / 電子郵件 → 立即執行 → GlassLedger「識別銀行簡訊／郵件並記賬」。
3. **立即試跑**：在引導頁底部點擊「模擬 Apple Pay」與「模擬銀行簡訊」，無需實際消費即可驗證自動入賬與通知。

---

## 未來升級付費開發者帳號（開啟 iCloud 同步 & TestFlight）

1. 在 `GlassLedger/GlassLedger.entitlements` 加入 iCloud (`com.apple.developer.icloud-services` = `CloudKit`)。
2. 將 `GlassLedger/Storage/PersistenceController.swift` 中的 `cloudKitSyncEnabled` 改為 `true`。
3. 所有 SwiftData `@Model` 均已符合 CloudKit 規範（無 `@Attribute(.unique)`、全欄位預設值），現有本機資料可無痛升級同步。
