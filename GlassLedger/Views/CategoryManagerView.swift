import SwiftUI
import SwiftData

struct CategoryManagerView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(\.modelContext) private var modelContext

    @Query(sort: \Category.sortOrder) private var categories: [Category]
    @Query(sort: \MerchantRule.updatedAt, order: .reverse) private var rules: [MerchantRule]

    @State private var showingAddCategory = false
    @State private var newName = ""
    @State private var newSymbol = "star.fill"
    @State private var newColorHex = "#3D8BFF"
    @State private var newKind: TransactionKind = .expense

    private let symbolOptions = [
        "fork.knife", "cup.and.saucer.fill", "cart.fill", "tram.fill", "bag.fill",
        "gamecontroller.fill", "heart.fill", "airplane", "pawprint.fill", "book.fill",
        "dumbbell.fill", "music.note", "house.fill", "gift.fill", "star.fill"
    ]
    private let colorOptions = [
        "#3D8BFF", "#FF7A59", "#34C759", "#AF52DE", "#FF2D55",
        "#00C7BE", "#FFCC00", "#5856D6", "#C58940", "#FF3B30"
    ]

    private var categoryMap: [String: Category] {
        Dictionary(uniqueKeysWithValues: categories.map { ($0.id, $0) })
    }

    var body: some View {
        ZStack {
            AmbientMeshBackground()

            ScrollView {
                VStack(spacing: 16) {
                    // Custom Categories
                    LiquidGlassCard(cornerRadius: 24, padding: 16) {
                        VStack(alignment: .leading, spacing: 12) {
                            HStack {
                                Text(settings.l10n.category)
                                    .font(.headline)
                                Spacer()
                                Button {
                                    showingAddCategory = true
                                } label: {
                                    Label("新增分類", systemImage: "plus")
                                        .font(.caption.weight(.semibold))
                                }
                                .buttonStyle(LiquidGlassPillButtonStyle(tint: .accentColor))
                            }

                            ForEach(categories) { cat in
                                HStack(spacing: 12) {
                                    CategoryBadge(symbolName: cat.symbolName, colorHex: cat.colorHex, size: 34)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(cat.localizedName(for: settings.language))
                                            .font(.subheadline.weight(.medium))
                                        Text(cat.kind == .expense ? settings.l10n.expense : settings.l10n.income)
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    if !cat.isDefault {
                                        Button(role: .destructive) {
                                            modelContext.delete(cat)
                                            try? modelContext.save()
                                        } label: {
                                            Image(systemName: "trash")
                                                .font(.caption)
                                        }
                                    }
                                }
                                if cat.id != categories.last?.id {
                                    Divider().opacity(0.25)
                                }
                            }
                        }
                    }

                    // Learned Merchant Rules
                    LiquidGlassCard(cornerRadius: 24, padding: 16) {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("已學習的商家記憶規則 (\(rules.count))")
                                .font(.headline)
                            Text("手動修改任何一筆消費的分類後，GlassLedger 會記住該商家，下次刷 Apple Pay 或截圖時自動套用且不耗費 AI 額度。")
                                .font(.caption)
                                .foregroundStyle(.secondary)

                            if rules.isEmpty {
                                Text("尚未建立商家規則")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .padding(.vertical, 8)
                            } else {
                                ForEach(rules) { rule in
                                    let cat = categoryMap[rule.categoryId]
                                    HStack(spacing: 10) {
                                        CategoryBadge(
                                            symbolName: cat?.symbolName ?? "tag.fill",
                                            colorHex: cat?.colorHex ?? "#5E9EFF",
                                            size: 32
                                        )
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(rule.displayName)
                                                .font(.subheadline.weight(.medium))
                                            Text("\(cat?.localizedName(for: settings.language) ?? rule.categoryId) · 命中 \(rule.hitCount) 次")
                                                .font(.caption2)
                                                .foregroundStyle(.secondary)
                                        }
                                        Spacer()
                                        Button(role: .destructive) {
                                            modelContext.delete(rule)
                                            try? modelContext.save()
                                        } label: {
                                            Image(systemName: "trash")
                                                .font(.caption)
                                        }
                                    }
                                    if rule.id != rules.last?.id {
                                        Divider().opacity(0.25)
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(16)
            }
        }
        .navigationTitle(settings.l10n.settingsRules)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showingAddCategory) {
            NavigationStack {
                Form {
                    Picker("類型", selection: $newKind) {
                        Text(settings.l10n.expense).tag(TransactionKind.expense)
                        Text(settings.l10n.income).tag(TransactionKind.income)
                    }
                    .pickerStyle(.segmented)

                    TextField("分類名稱（例如：寵物、健身）", text: $newName)

                    Section("圖示") {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 42))], spacing: 10) {
                            ForEach(symbolOptions, id: \.self) { sym in
                                Button {
                                    newSymbol = sym
                                } label: {
                                    Image(systemName: sym)
                                        .frame(width: 36, height: 36)
                                        .background(newSymbol == sym ? Color.accentColor.opacity(0.2) : Color.clear, in: Circle())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    Section("顏色") {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 36))], spacing: 10) {
                            ForEach(colorOptions, id: \.self) { hex in
                                Circle()
                                    .fill(Color(hex: hex))
                                    .frame(width: 28, height: 28)
                                    .overlay(
                                        Circle().stroke(newColorHex == hex ? Color.primary : Color.clear, lineWidth: 2)
                                    )
                                    .onTapGesture { newColorHex = hex }
                            }
                        }
                    }
                }
                .navigationTitle("新增自訂分類")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(settings.l10n.cancel) { showingAddCategory = false }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button(settings.l10n.save) {
                            let clean = newName.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !clean.isEmpty else { return }
                            let cat = Category(
                                id: "custom_\(UUID().uuidString.prefix(8))",
                                nameZhHant: clean,
                                nameZhHans: clean,
                                nameEn: clean,
                                symbolName: newSymbol,
                                colorHex: newColorHex,
                                kind: newKind,
                                sortOrder: (categories.map(\.sortOrder).max() ?? 10) + 1,
                                isDefault: false
                            )
                            modelContext.insert(cat)
                            try? modelContext.save()
                            newName = ""
                            showingAddCategory = false
                        }
                        .disabled(newName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
            }
        }
    }
}
