import CurioCore
import Foundation

/// Shared `@MainActor` coordinator ensuring the macOS app window, Siri / Apple Shortcuts (`AppIntents`),
/// and URL deep links (`curio://`) all operate on the exact same live `WorkspaceStore`.
@MainActor
public final class CurioAppEnvironment {
    public static let shared = CurioAppEnvironment()

    public private(set) var store: WorkspaceStore
    private var testingStoreOverride: WorkspaceStore?

    private init() {
        let isRunningTests = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
        if isRunningTests {
            let testRoot = FileManager.default.temporaryDirectory
                .appendingPathComponent("CurioHostSandbox-\(UUID().uuidString)", isDirectory: true)
            let memSecrets = InMemorySecretStore()
            let sandboxStore = WorkspaceStore.makeRecoverable(storageRootURL: testRoot, secretStore: memSecrets)
            self.store = sandboxStore
        } else {
            let resolvedStore = WorkspaceStore.makeRecoverable()
            self.store = resolvedStore
        }
        CurioShortcutsRuntimeRegistry.shared.activeStore = self.store
    }

    /// Returns the active `WorkspaceStore` (or the isolated test override during unit test execution).
    public var activeStore: WorkspaceStore {
        testingStoreOverride ?? store
    }

    /// Temporarily binds an isolated `WorkspaceStore` so `AppIntents` can be unit-tested end-to-end without touching user data.
    public func setTestingStoreOverride(_ overrideStore: WorkspaceStore?) {
        self.testingStoreOverride = overrideStore
        CurioShortcutsRuntimeRegistry.shared.activeStore = overrideStore ?? store
    }
}

#if DEBUG
/// Debug-only dataset switcher (`break-ui`) for previewing Empty, 1-Item, Worst-Case Strings/Tags/URLs,
/// and 1,284-Row High-Volume states without shipping fixture code in Release or AppStoreRelease builds.
public enum CurioDebugDatasetMode: String, CaseIterable, Sendable, Identifiable {
    case normalShowcase = "Normal Showcase"
    case emptyState = "Empty State (0 Items)"
    case singleItem = "Single Item (1 Item)"
    case worstCaseValues = "Worst-Case Strings, Tags & URLs"
    case largeVolume1284 = "High-Volume (1,284 Items)"

    public var id: String { rawValue }
}

@MainActor
public enum CurioDebugDatasetSeeder {
    public static func apply(_ mode: CurioDebugDatasetMode, to store: WorkspaceStore) throws {
        switch mode {
        case .normalShowcase:
            _ = try store.installExampleCollections(overwriteExisting: true)
            return

        case .emptyState, .singleItem, .worstCaseValues, .largeVolume1284:
            break
        }

        let colName: String = (mode == .worstCaseValues)
            ? "Unternehmenssoftware-Abonnements & Lizenzverwaltung Q4 — Global Enterprise Operations"
            : "Stress & UI Verification (\(mode.rawValue))"

        let col = CollectionSchema(
            name: colName,
            subtitle: mode == .worstCaseValues
                ? "العربية —日本語— 👨‍👩‍👧‍👦🏳️‍🌈 Extreme Edge-Case Surface Verification"
                : "Debug dataset fixture",
            iconName: "hammer.fill",
            accentHex: mode == .worstCaseValues ? "#FFCC00" : "#007AFF",
            showSummaryRibbon: true
        )

        let titleF = FieldDefinition(collectionID: col.id, name: "Title", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        let statusF = FieldDefinition(
            collectionID: col.id,
            name: "Operational Lifecycle Stage & Governance Status",
            kind: .select,
            sortOrder: 1,
            showInTable: true,
            showInCard: true,
            configuration: FieldConfiguration(inlineOptions: [
                PicklistOption(name: "Active", colorHex: "#34C759"),
                PicklistOption(name: "Needs Extended Architecture Review", colorHex: "#FFCC00"),
                PicklistOption(name: "Deprecated", colorHex: "#FF3B30")
            ])
        )
        let tagsF = FieldDefinition(collectionID: col.id, name: "Tags", kind: .multiSelect, sortOrder: 2, showInTable: true, showInCard: true)
        let amountF = FieldDefinition(
            collectionID: col.id,
            name: "Annual Spend",
            kind: .currency,
            sortOrder: 3,
            showInTable: true,
            showInCard: true,
            configuration: FieldConfiguration(currencyCode: "USD")
        )
        let urlF = FieldDefinition(collectionID: col.id, name: "Endpoint URL", kind: .url, sortOrder: 4, showInTable: true)
        let emailF = FieldDefinition(collectionID: col.id, name: "Owner Email", kind: .email, sortOrder: 5, showInTable: true)
        let codeF = FieldDefinition(
            collectionID: col.id,
            name: "Runbook Snippet",
            kind: .codeBlock,
            sortOrder: 6,
            configuration: FieldConfiguration(codeLanguage: "sql", showCodeLineNumbers: true)
        )
        let notesF = FieldDefinition(collectionID: col.id, name: "Notes", kind: .multilineText, sortOrder: 7)
        let dateF = FieldDefinition(collectionID: col.id, name: "Renewal Date", kind: .date, sortOrder: 8, showInTable: true)
        let fields = [titleF, statusF, tagsF, amountF, urlF, emailF, codeF, notesF, dateF]

        var schemaWithSummary = col
        schemaWithSummary.summaryEntries = [
            CollectionSummaryEntry(title: "Total Spend", fieldID: amountF.id, function: .sum),
            CollectionSummaryEntry(title: "Average", fieldID: amountF.id, function: .average)
        ]

        var docs: [DocumentRecord] = []
        let now = Date(timeIntervalSince1970: 1_780_000_000)

        switch mode {
        case .normalShowcase:
            break

        case .emptyState:
            docs = []

        case .singleItem:
            docs = [
                DocumentRecord(
                    collectionID: col.id,
                    isFavorite: true,
                    createdAt: now,
                    updatedAt: now,
                    values: [
                        titleF.id: .text("A"),
                        statusF.id: .select("Active"),
                        tagsF.id: .multiSelect(["solo"]),
                        amountF.id: .decimal(0.0),
                        dateF.id: .date(now)
                    ]
                )
            ]

        case .worstCaseValues:
            let eighteenTags = (1...17).map { "enterprise-tag-\(String(format: "%02d", $0))" }
                + ["customer-feedback-from-enterprise-onboarding-2026"]
            let thirtyLineSQL = (1...32)
                .map { "SELECT id, short_id, updated_at, 'extremely_long_unbroken_identifier_column_segment_\($0)_with_horizontal_wrap_pressure' FROM documents WHERE batch = \($0);" }
                .joined(separator: "\n")

            var v1: [UUID: FieldValue] = [:]
            v1[titleF.id] = .text("Supercalifragilisticexpialidocious_UnbrokenTokenWithoutWhitespace_0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ — العربية 東京 👨‍👩‍👧‍👦🏳️‍🌈")
            v1[statusF.id] = .select("Needs Extended Architecture Review")
            v1[tagsF.id] = .multiSelect(eighteenTags)
            v1[amountF.id] = .decimal(9_876_543.21)
            v1[urlF.id] = .text("https://staging-eu-central-1.internal.example.co.uk/orgs/acme-global/webhooks/deliveries/01J9Z8K4M2N6P8Q0R2S4T6V8W0?signature=sha256_deadbeef")
            v1[emailF.id] = .text("alexandria.wolfeschlegelsteinhausenbergerdorff@engineering-platform.example.org")
            v1[codeF.id] = .text("```sql\n\(thirtyLineSQL)\n```")
            v1[notesF.id] = .text(String(repeating: "Long multi-paragraph stress note verifying vertical scroll, line-height rhythm, and inspector legibility across light and dark appearances. ", count: 16))
            v1[dateF.id] = .date(Date(timeIntervalSince1970: -2_208_988_800)) // 1900-01-01

            var v2: [UUID: FieldValue] = [:]
            v2[titleF.id] = .text("") // Empty optional title -> Untitled (ShortID) fallback
            v2[statusF.id] = .select("Deprecated")
            v2[amountF.id] = .decimal(-48_291.75)
            v2[urlF.id] = .text("https://staging-eu-central-1.internal.example.co.uk/orgs/acme-global/webhooks/deliveries/99ZZZ999999999999999999999")
            v2[dateF.id] = .date(Date(timeIntervalSince1970: 4_102_444_800)) // 2100-01-01

            docs = [
                DocumentRecord(collectionID: col.id, isFavorite: true, createdAt: now, updatedAt: now, values: v1),
                DocumentRecord(collectionID: col.id, isFavorite: false, createdAt: now.addingTimeInterval(-86_400), updatedAt: now.addingTimeInterval(-3_600), values: v2)
            ]

        case .largeVolume1284:
            docs.reserveCapacity(1_284)
            let stages = ["Active", "Needs Extended Architecture Review", "Deprecated"]
            for i in 0..<1_284 {
                var vals: [UUID: FieldValue] = [:]
                vals[titleF.id] = .text("Catalog Specimen \(String(format: "%04d", i)) — High-Count Virtualization Probe")
                vals[statusF.id] = .select(stages[i % stages.count])
                vals[tagsF.id] = .multiSelect(["Cohort-\(i % 16)", "Region-\(i % 5)"])
                vals[amountF.id] = .decimal(Double((i % 250) + 1) * 19.95)
                vals[dateF.id] = .date(now.addingTimeInterval(Double(-i * 43_200)))
                let t = now.addingTimeInterval(Double(-i * 60))
                docs.append(
                    DocumentRecord(
                        collectionID: col.id,
                        isFavorite: i.isMultiple(of: 50),
                        createdAt: t,
                        updatedAt: t,
                        values: vals
                    )
                )
            }
        }

        for existing in store.collections {
            try store.database.deleteCollection(id: existing.id)
        }
        let archive = CurioWorkspaceArchive(
            collections: [schemaWithSummary],
            picklists: [],
            fields: fields,
            savedViews: [],
            documents: docs
        )
        try store.importWorkspaceArchive(archive)
        store.selectCollection(schemaWithSummary.id, selectingDocumentID: docs.first?.id)
    }
}
#endif
