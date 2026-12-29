import Foundation
import SwiftData

public enum PersistenceController {
    public static let appGroupID = "group.com.glassledger.app"

    /// Flip to `true` when building with a paid Apple Developer account & iCloud CloudKit entitlement.
    public static let cloudKitSyncEnabled = false

    public static let schema = Schema([
        Transaction.self,
        Category.self,
        MerchantRule.self,
        PendingCapture.self
    ])

    @MainActor
    public static let sharedContainer: ModelContainer = {
        makeContainer(inMemory: false)
    }()

    @MainActor
    public static func makeContainer(inMemory: Bool = false) -> ModelContainer {
        do {
            let configuration: ModelConfiguration
            if inMemory {
                configuration = ModelConfiguration(
                    schema: schema,
                    isStoredInMemoryOnly: true,
                    cloudKitDatabase: .none
                )
            } else {
                let storeURL = sharedStoreURL()
                configuration = ModelConfiguration(
                    schema: schema,
                    url: storeURL,
                    cloudKitDatabase: cloudKitSyncEnabled ? .automatic : .none
                )
            }

            let container = try ModelContainer(for: schema, configurations: [configuration])
            seedDefaultCategoriesIfNeeded(in: container.mainContext)
            return container
        } catch {
            // Fallback to default local store if App Group container is unavailable under ad-hoc sideloading
            do {
                let fallback = ModelConfiguration(schema: schema, isStoredInMemoryOnly: inMemory, cloudKitDatabase: .none)
                let container = try ModelContainer(for: schema, configurations: [fallback])
                seedDefaultCategoriesIfNeeded(in: container.mainContext)
                return container
            } catch {
                fatalError("Failed to initialize SwiftData ModelContainer: \(error)")
            }
        }
    }

    private static func sharedStoreURL() -> URL {
        let baseDir: URL
        if let groupURL = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupID) {
            baseDir = groupURL
        } else {
            baseDir = URL.applicationSupportDirectory
        }
        let dir = baseDir.appendingPathComponent("GlassLedgerStore", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("GlassLedger.sqlite")
    }

    @MainActor
    public static func seedDefaultCategoriesIfNeeded(in context: ModelContext) {
        let descriptor = FetchDescriptor<Category>()
        let existing = (try? context.fetch(descriptor)) ?? []
        let existingIDs = Set(existing.map(\.id))

        var inserted = false
        for seed in CategorySeed.defaults where !existingIDs.contains(seed.id) {
            let category = Category(
                id: seed.id,
                nameZhHant: seed.zhHant,
                nameZhHans: seed.zhHans,
                nameEn: seed.en,
                symbolName: seed.symbol,
                colorHex: seed.hex,
                kind: seed.kind,
                sortOrder: seed.order,
                isDefault: true
            )
            context.insert(category)
            inserted = true
        }
        if inserted {
            try? context.save()
        }
    }
}
