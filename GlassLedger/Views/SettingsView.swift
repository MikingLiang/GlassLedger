import SwiftUI
import SwiftData
import UniformTypeIdentifiers
import UIKit

struct SettingsView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(FXRateService.self) private var fxService
    @Environment(\.modelContext) private var modelContext

    @State private var geminiKey: String = KeychainStore.load(for: .geminiAPIKey)
    @State private var openAIKey: String = KeychainStore.load(for: .openAIAPIKey)
    @State private var connectionStatus: String = ""
    @State private var isTestingAI: Bool = false

    @State private var exportJSONDoc: ExportTextDocument?
    @State private var exportCSVDoc: ExportTextDocument?
    @State private var isExportingJSON = false
    @State private var isExportingCSV = false
    @State private var isImportingJSON = false
    @State private var backupMessage: String = ""

    private var l10n: L10n { settings.l10n }

    var body: some View {
        @Bindable var bindableSettings = settings

        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    // 1. Shortcuts Onboarding Banner
                    NavigationLink {
                        ShortcutsGuideView()
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "bolt.horizontal.circle.fill")
                                .font(.title2)
                                .foregroundStyle(Color.accentColor)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(l10n.shortcutsGuideTitle)
                                    .font(.subheadline.weight(.bold))
                                    .foregroundStyle(.primary)
                                Text("Apple Pay · 敲背面截圖微信 · 銀行簡訊自動化")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption.bold())
                                .foregroundStyle(.secondary)
                        }
                        .padding(16)
                        .liquidGlass(cornerRadius: 22, tint: .accentColor, interactive: true)
                    }
                    .buttonStyle(.plain)

                    // 2. Language & Currency
                    LiquidGlassCard(cornerRadius: 24, padding: 16) {
                        VStack(alignment: .leading, spacing: 14) {
                            Text(l10n.settingsGeneral)
                                .font(.headline)

                            HStack {
                                Text(l10n.languageLabel)
                                    .font(.subheadline)
                                Spacer()
                                Picker("", selection: $bindableSettings.language) {
                                    ForEach(AppLanguage.allCases) { lang in
                                        Text(lang.displayName).tag(lang)
                                    }
                                }
                                .pickerStyle(.menu)
                            }

                            Divider().opacity(0.25)

                            HStack {
                                Text(l10n.displayCurrencyLabel)
                                    .font(.subheadline)
                                Spacer()
                                Picker("", selection: $bindableSettings.displayCurrency) {
                                    ForEach(SupportedCurrency.allCases) { cur in
                                        Text("\(cur.rawValue) (\(cur.symbol))").tag(cur.rawValue)
                                    }
                                }
                                .pickerStyle(.menu)
                            }

                            Divider().opacity(0.25)

                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(fxService.hkdToCNYRateString())
                                        .font(.caption.weight(.semibold).monospacedDigit())
                                    if let updated = fxService.lastUpdated {
                                        Text(updated.formatted(date: .abbreviated, time: .shortened))
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                Spacer()
                                Button {
                                    Task { await fxService.refreshNow() }
                                } label: {
                                    if fxService.isRefreshing {
                                        ProgressView().controlSize(.small)
                                    } else {
                                        Text(l10n.refreshFXNow)
                                            .font(.caption.weight(.semibold))
                                    }
                                }
                                .buttonStyle(LiquidGlassPillButtonStyle(tint: .accentColor))
                            }
                        }
                    }

                    // 3. AI Engine
                    LiquidGlassCard(cornerRadius: 24, padding: 16) {
                        VStack(alignment: .leading, spacing: 14) {
                            Text(l10n.settingsAI)
                                .font(.headline)

                            Picker(l10n.aiProviderLabel, selection: $bindableSettings.aiProvider) {
                                ForEach(AIProviderType.allCases) { p in
                                    Text(p.displayName).tag(p)
                                }
                            }
                            .pickerStyle(.segmented)

                            if settings.aiProvider == .gemini {
                                VStack(alignment: .leading, spacing: 6) {
                                    Text(l10n.apiKeyLabel)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                    SecureField("AIza...", text: $geminiKey)
                                        .textInputAutocapitalization(.never)
                                        .autocorrectionDisabled()
                                        .padding(10)
                                        .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))
                                        .onChange(of: geminiKey) { _, val in
                                            KeychainStore.save(val, for: .geminiAPIKey)
                                        }
                                }

                                VStack(alignment: .leading, spacing: 6) {
                                    Text(l10n.modelNameLabel)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                    TextField("gemini-helium", text: $bindableSettings.geminiModel)
                                        .textInputAutocapitalization(.never)
                                        .autocorrectionDisabled()
                                        .padding(10)
                                        .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))
                                    Text("推薦：gemini-helium（預設高速多模態）或 gemini-3.5-flash-lite")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                            } else {
                                VStack(alignment: .leading, spacing: 6) {
                                    Text(l10n.baseURLLabel)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                    TextField("https://api.openai.com/v1", text: $bindableSettings.openAIBaseURL)
                                        .textInputAutocapitalization(.never)
                                        .autocorrectionDisabled()
                                        .keyboardType(.URL)
                                        .padding(10)
                                        .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))
                                }

                                VStack(alignment: .leading, spacing: 6) {
                                    Text(l10n.apiKeyLabel)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                    SecureField("sk-...", text: $openAIKey)
                                        .textInputAutocapitalization(.never)
                                        .autocorrectionDisabled()
                                        .padding(10)
                                        .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))
                                        .onChange(of: openAIKey) { _, val in
                                            KeychainStore.save(val, for: .openAIAPIKey)
                                        }
                                }

                                VStack(alignment: .leading, spacing: 6) {
                                    Text(l10n.modelNameLabel)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                    TextField("gpt-4o-mini", text: $bindableSettings.openAIModel)
                                        .textInputAutocapitalization(.never)
                                        .autocorrectionDisabled()
                                        .padding(10)
                                        .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))
                                }
                            }

                            HStack {
                                Button {
                                    Task { await runConnectionTest() }
                                } label: {
                                    if isTestingAI {
                                        ProgressView().controlSize(.small)
                                    } else {
                                        Label(l10n.testConnection, systemImage: "network")
                                            .font(.caption.weight(.semibold))
                                    }
                                }
                                .buttonStyle(LiquidGlassPillButtonStyle(tint: .accentColor))
                                .disabled(isTestingAI)

                                Spacer()
                            }

                            if !connectionStatus.isEmpty {
                                Text(connectionStatus)
                                    .font(.caption)
                                    .foregroundStyle(connectionStatus.hasPrefix("OK") ? .green : .orange)
                            }
                        }
                    }

                    // 4. Automation & Categories
                    LiquidGlassCard(cornerRadius: 24, padding: 16) {
                        VStack(alignment: .leading, spacing: 14) {
                            Text(l10n.settingsAutomation)
                                .font(.headline)

                            Toggle(l10n.autoNotifyToggle, isOn: $bindableSettings.autoNotify)
                                .font(.subheadline)

                            Stepper(
                                "\(l10n.dedupWindowLabel): \(settings.dedupWindowMinutes)",
                                value: $bindableSettings.dedupWindowMinutes,
                                in: 1...30
                            )
                            .font(.subheadline)

                            Divider().opacity(0.25)

                            NavigationLink {
                                CategoryManagerView()
                            } label: {
                                HStack {
                                    Text(l10n.manageCategoriesRules)
                                        .font(.subheadline.weight(.medium))
                                        .foregroundStyle(.primary)
                                    Spacer()
                                    Image(systemName: "chevron.right")
                                        .font(.caption.bold())
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    }

                    // 5. Backup & Storage
                    LiquidGlassCard(cornerRadius: 24, padding: 16) {
                        VStack(alignment: .leading, spacing: 12) {
                            Text(l10n.settingsBackup)
                                .font(.headline)

                            Text(l10n.storageModeLocal)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(Color.accentColor)
                            Text(l10n.storageModeCloudNote)
                                .font(.caption2)
                                .foregroundStyle(.secondary)

                            HStack(spacing: 10) {
                                Button {
                                    prepareJSONExport()
                                } label: {
                                    Text(l10n.exportJSON)
                                        .font(.caption.weight(.semibold))
                                        .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(LiquidGlassPillButtonStyle(tint: .blue))

                                Button {
                                    prepareCSVExport()
                                } label: {
                                    Text(l10n.exportCSV)
                                        .font(.caption.weight(.semibold))
                                        .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(LiquidGlassPillButtonStyle(tint: .green))
                            }

                            Button {
                                isImportingJSON = true
                            } label: {
                                Label(l10n.importJSON, systemImage: "square.and.arrow.down")
                                    .font(.caption.weight(.semibold))
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(LiquidGlassPillButtonStyle())

                            if !backupMessage.isEmpty {
                                Text(backupMessage)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 108)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .toolbarBackground(.ultraThinMaterial, for: .navigationBar)
            .navigationTitle(l10n.tabSettings)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("完成") {
                        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                    }
                }
            }
            .fileExporter(
                isPresented: $isExportingJSON,
                document: exportJSONDoc,
                contentType: .json,
                defaultFilename: "GlassLedger-Backup"
            ) { result in
                if case .success = result {
                    backupMessage = "JSON 備份匯出成功"
                }
            }
            .fileExporter(
                isPresented: $isExportingCSV,
                document: exportCSVDoc,
                contentType: .commaSeparatedText,
                defaultFilename: "GlassLedger-Transactions"
            ) { result in
                if case .success = result {
                    backupMessage = "CSV 報表匯出成功"
                }
            }
            .fileImporter(
                isPresented: $isImportingJSON,
                allowedContentTypes: [.json]
            ) { result in
                switch result {
                case .success(let url):
                    let granted = url.startAccessingSecurityScopedResource()
                    defer { if granted { url.stopAccessingSecurityScopedResource() } }
                    do {
                        let data = try Data(contentsOf: url)
                        let count = try DataBackupService.importJSON(data, context: modelContext)
                        backupMessage = "已成功匯入 \(count) 筆交易記錄"
                        CapturePipeline.reloadWidgets()
                    } catch {
                        backupMessage = "匯入失敗：\(error.localizedDescription)"
                    }
                case .failure(let error):
                    backupMessage = "選取檔案失敗：\(error.localizedDescription)"
                }
            }
        }
    }

    private func runConnectionTest() async {
        isTestingAI = true
        connectionStatus = ""
        defer { isTestingAI = false }
        do {
            connectionStatus = try await AIParserService.shared.testConnection(settings: settings)
        } catch {
            connectionStatus = error.localizedDescription
        }
    }

    private func prepareJSONExport() {
        do {
            let data = try DataBackupService.exportJSON(context: modelContext)
            exportJSONDoc = ExportTextDocument(data: data)
            isExportingJSON = true
        } catch {
            backupMessage = error.localizedDescription
        }
    }

    private func prepareCSVExport() {
        do {
            let csv = try DataBackupService.exportCSV(context: modelContext, language: settings.language)
            exportCSVDoc = ExportTextDocument(data: Data(csv.utf8))
            isExportingCSV = true
        } catch {
            backupMessage = error.localizedDescription
        }
    }
}

struct ExportTextDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json, .commaSeparatedText, .plainText] }
    var data: Data

    init(data: Data) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        self.data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}
