import Foundation

public enum AppLanguage: String, CaseIterable, Identifiable, Codable, Sendable {
    case zhHant = "zh-Hant"
    case zhHans = "zh-Hans"
    case en = "en"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .zhHant: return "繁體中文"
        case .zhHans: return "简体中文"
        case .en: return "English"
        }
    }
}

public struct L10n: Sendable {
    public let lang: AppLanguage

    public init(_ lang: AppLanguage) {
        self.lang = lang
    }

    private func t(_ hant: String, _ hans: String, _ en: String) -> String {
        switch lang {
        case .zhHant: return hant
        case .zhHans: return hans
        case .en: return en
        }
    }

    // Tabs
    public var tabOverview: String { t("總覽", "总览", "Overview") }
    public var tabLedger: String { t("明細", "明细", "Ledger") }
    public var tabInsights: String { t("統計", "统计", "Insights") }
    public var tabSettings: String { t("設定", "设置", "Settings") }

    // Overview
    public var thisMonthExpense: String { t("本月支出", "本月支出", "This Month") }
    public var thisMonthIncome: String { t("本月收入", "本月收入", "Income") }
    public var todaySpend: String { t("今日消費", "今日消费", "Today") }
    public var netBalance: String { t("本月結餘", "本月结余", "Net") }
    public var recentTransactions: String { t("最近交易", "最近交易", "Recent") }
    public var topCategories: String { t("消費分類排行", "消费分类排行", "Top Categories") }
    public var viewAll: String { t("查看全部", "查看全部", "See All") }
    public var quickAdd: String { t("記一筆", "记一笔", "Add") }
    public var fxLiveTag: String { t("實時匯率", "实时汇率", "Live FX") }
    public var switchCurrencyHint: String { t("點擊切換 HKD ⇄ CNY", "点击切换 HKD ⇄ CNY", "Tap to toggle HKD ⇄ CNY") }
    public var noTransactionsYet: String { t("還沒有消費記錄", "还没有消费记录", "No transactions yet") }
    public var noTransactionsSubtitle: String { t("刷 Apple Pay、敲背面截圖微信付款，或點右下角手動記一筆。", "刷 Apple Pay、敲背面截图微信付款，或点右下角手动记一笔。", "Pay with Apple Pay, back-tap screenshot WeChat Pay, or tap + to add.") }

    // Pending Review
    public var pendingReviewTitle: String { t("待確認收件匣", "待确认收件箱", "Pending Review") }
    public func pendingBanner(_ count: Int) -> String {
        t("有 \(count) 筆自動記錄待確認或重試", "有 \(count) 笔自动记录待确认或重试", "\(count) auto-captured item(s) need review")
    }
    public var confirmAction: String { t("確認入賬", "确认入账", "Confirm") }
    public var retryAIAction: String { t("重新 AI 解析", "重新 AI 解析", "Retry AI") }
    public var suspectedDuplicateBadge: String { t("疑似重複", "疑似重复", "Possible Duplicate") }
    public var lowConfidenceBadge: String { t("AI 低信心度", "AI 低置信度", "Low Confidence") }
    public var offlineQueueSection: String { t("離線／解析失敗待重試", "离线／解析失败待重试", "Offline / Failed Queue") }
    public var reviewTransactionsSection: String { t("待人工核對交易", "待人工核对交易", "Transactions to Verify") }
    public var allClear: String { t("全部都已核對完成", "全部都已核对完成", "All caught up") }

    // Editor
    public var newTransaction: String { t("新增記賬", "新增记账", "New Transaction") }
    public var editTransaction: String { t("編輯記賬", "编辑记账", "Edit Transaction") }
    public var expense: String { t("支出", "支出", "Expense") }
    public var income: String { t("收入", "收入", "Income") }
    public var amount: String { t("金額", "金额", "Amount") }
    public var currency: String { t("幣別", "币别", "Currency") }
    public var merchant: String { t("商家／項目", "商家／项目", "Merchant") }
    public var merchantPlaceholder: String { t("例如：星巴克、麥當勞、地鐵", "例如：星巴克、麦当劳、地铁", "e.g., Starbucks, MTR, WeChat") }
    public var category: String { t("分類", "分类", "Category") }
    public var paymentMethod: String { t("支付方式", "支付方式", "Payment Method") }
    public var dateLabel: String { t("日期時間", "日期时间", "Date & Time") }
    public var notes: String { t("備註", "备注", "Notes") }
    public var notesPlaceholder: String { t("補充備註（選填）", "补充备注（选填）", "Optional notes") }
    public var receiptPhoto: String { t("收據／付款截圖", "收据／付款截图", "Receipt / Screenshot") }
    public var addPhoto: String { t("選擇照片", "选择照片", "Choose Photo") }
    public var removePhoto: String { t("移除照片", "移除照片", "Remove Photo") }
    public var learnRuleToggle: String { t("記住此商家的分類規則（下次自動套用）", "记住此商家的分类规则（下次自动套用）", "Remember merchant category rule") }
    public var save: String { t("儲存", "保存", "Save") }
    public var cancel: String { t("取消", "取消", "Cancel") }
    public var delete: String { t("刪除", "删除", "Delete") }

    // Ledger
    public var searchPlaceholder: String { t("搜尋商家、分類、備註或支付方式", "搜索商家、分类、备注或支付方式", "Search merchant, category, notes...") }
    public var filterAll: String { t("全部", "全部", "All") }
    public var filterPending: String { t("待確認", "待确认", "Pending") }

    // Insights
    public var categoryBreakdown: String { t("分類支出佔比", "分类支出占比", "Category Breakdown") }
    public var dailyTrend: String { t("每日支出趨勢", "每日支出趋势", "Daily Spending Trend") }
    public var paymentBreakdown: String { t("支付方式分佈", "支付方式分布", "By Payment Method") }
    public var transactionsCount: String { t("筆數", "笔数", "Count") }

    // Settings
    public var settingsGeneral: String { t("語言與顯示幣別", "语言与显示币别", "Language & Currency") }
    public var languageLabel: String { t("介面語言", "界面语言", "Language") }
    public var displayCurrencyLabel: String { t("預設主幣別", "默认主币别", "Primary Currency") }
    public var refreshFXNow: String { t("立即更新實時匯率", "立即更新实时汇率", "Refresh Live FX Rates") }
    public var settingsAI: String { t("AI 解析引擎", "AI 解析引擎", "AI Parsing Engine") }
    public var aiProviderLabel: String { t("API 協議", "API 协议", "Provider") }
    public var apiKeyLabel: String { t("API Key（存於 Keychain）", "API Key（存于 Keychain）", "API Key (Keychain)") }
    public var modelNameLabel: String { t("模型名稱", "模型名称", "Model") }
    public var baseURLLabel: String { t("自訂 Base URL", "自定义 Base URL", "Custom Base URL") }
    public var testConnection: String { t("測試 AI 連線", "测试 AI 连接", "Test Connection") }
    public var settingsAutomation: String { t("自動記賬與通知", "自动记账与通知", "Automation & Alerts") }
    public var shortcutsGuideTitle: String { t("iOS 捷徑自動化設定教學", "iOS 快捷指令自动化设置教程", "Shortcuts Setup Guide") }
    public var autoNotifyToggle: String { t("靜默入賬後發送通知回報", "静默入账后发送通知回报", "Notify after silent capture") }
    public var dedupWindowLabel: String { t("防重複比對時間窗（分鐘）", "防重复比对时间窗（分钟）", "Dedup Window (minutes)") }
    public var settingsRules: String { t("分類與商家記憶規則", "分类与商家记忆规则", "Categories & Merchant Rules") }
    public var manageCategoriesRules: String { t("管理自訂分類與商家規則", "管理自定义分类与商家规则", "Manage Categories & Rules") }
    public var settingsBackup: String { t("資料備份與同步", "数据备份与同步", "Data & Backup") }
    public var exportJSON: String { t("匯出完整 JSON 備份", "导出完整 JSON 备份", "Export Full JSON Backup") }
    public var exportCSV: String { t("匯出 CSV 報表", "导出 CSV 报表", "Export CSV") }
    public var importJSON: String { t("從 JSON 備份還原", "从 JSON 备份还原", "Import JSON Backup") }
    public var storageModeLocal: String { t("目前模式：本機儲存（AltStore 免費簽章相容）", "当前模式：本地存储（AltStore 免费签名兼容）", "Storage: Local (AltStore Free Signing Ready)") }
    public var storageModeCloudNote: String { t("資料結構已預留 CloudKit 相容設計，升級付費開發者帳號後即可開啟 iCloud 同步。", "数据结构已预留 CloudKit 兼容设计，升级付费开发者账号后即可开启 iCloud 同步。", "Schema is CloudKit-ready. Enable iCloud Sync once upgraded to a paid Developer account.") }

    // Sources
    public func sourceName(_ source: CaptureSource) -> String {
        switch source {
        case .applePay: return "Apple Pay"
        case .screenshot: return t("截圖識別", "截图识别", "Screenshot AI")
        case .smsEmail: return t("簡訊／郵件", "短信／邮件", "SMS / Email")
        case .manual: return t("手動記賬", "手动记账", "Manual")
        case .imported: return t("匯入", "导入", "Imported")
        }
    }

    // Notifications
    public func notificationTitle(merchant: String, formattedAmount: String) -> String {
        t("已自動記賬：\(merchant) \(formattedAmount)", "已自动记账：\(merchant) \(formattedAmount)", "Logged: \(merchant) \(formattedAmount)")
    }
    public func notificationBody(category: String, method: String, needsReview: Bool) -> String {
        if needsReview {
            return t("\(category) · \(method)（建議點擊核對）", "\(category) · \(method)（建议点击核对）", "\(category) · \(method) (Tap to verify)")
        }
        return t("\(category) · \(method) · 點擊可修改分類", "\(category) · \(method) · 点击可修改分类", "\(category) · \(method) · Tap to edit")
    }
    public func notificationMissingAmountTitle(merchant: String) -> String {
        t("Apple Pay 待補金額：\(merchant)", "Apple Pay 待补金额：\(merchant)", "Apple Pay Needs Amount: \(merchant)")
    }
    public func notificationMissingAmountBody(category: String, method: String) -> String {
        t("\(category) · \(method) · 系統未回傳金額，點擊 2 秒補填", "\(category) · \(method) · 系统未回传金额，点击 2 秒补填", "\(category) · \(method) · Tap to enter amount")
    }
    public var notificationUndo: String { t("撤銷此筆", "撤销此笔", "Undo") }
    public var notificationEdit: String { t("修改分類", "修改分类", "Edit Category") }
}
