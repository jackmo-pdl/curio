import AppIntents
import CurioCore
import SwiftUI
import UIKit
import UniformTypeIdentifiers

// MARK: - Subpage 3B: `Privacy & Security` + Dedicated Progressive-Disclosure Subpages

struct PrivacyAndSecuritySettingsPage: View {
    @Bindable var store: MobileWorkspaceStore

    var body: some View {
        let _ = store.privacyRefreshRevision
        let policy = CurioPrivacyPolicy.shared

        return List {
            Section {
                Toggle("Offline Mode", isOn: Binding(
                    get: { policy.isOfflineModeEnabled },
                    set: { val in
                        policy.isOfflineModeEnabled = val
                        store.privacyRefreshRevision &+= 1
                    }
                ))

                NavigationLink("Outbound Network Activity") {
                    OutboundNetworkActivityPage(store: store)
                }

                NavigationLink {
                    MobileCatalogPacksSettingsPage(store: store)
                } label: {
                    LabeledContent("Offline Catalog Packs") {
                        Text("\(store.coreStore.localCatalogIndex.totalIndexedItems().formatted())")
                            .foregroundStyle(.secondary)
                    }
                }
            }

            Section {
                NavigationLink("Decryption Key") {
                    VaultDecryptionKeyPage(store: store)
                }

                Picker("Auto-Lock", selection: Binding(
                    get: { policy.autoLockTimeoutSeconds },
                    set: { val in
                        policy.autoLockTimeoutSeconds = val
                        store.privacyRefreshRevision &+= 1
                    }
                )) {
                    Text("Immediately").tag(1)
                    Text("After 1 Minute").tag(60)
                    Text("After 5 Minutes").tag(300)
                    Text("After 15 Minutes").tag(900)
                    Text("Never").tag(0)
                }

                Button("Lock Protected Collections") {
                    store.lockAllProtectedCollections()
                    store.showToast("Locked protected collections")
                }
            } header: {
                CurioMobileSectionHeader("Encryption & Sync")
            }
            .textCase(nil)

            Section {
                ForEach(store.collections) { col in
                    Toggle(isOn: Binding(
                        get: { col.isLocked },
                        set: { val in
                            var copy = col
                            copy.isLocked = val
                            store.updateCollection(copy)
                        }
                    )) {
                        HStack(spacing: 10) {
                            CurioMobileBadgeIcon(systemName: col.iconName, colorHex: col.accentHex, size: 26)
                            Text(col.name)
                        }
                    }
                }
            } header: {
                CurioMobileSectionHeader("Protected Collections")
            }
            .textCase(nil)

            Section {
                Toggle("Strip Photo GPS & Metadata", isOn: Binding(
                    get: { policy.stripImageMetadataOnImport },
                    set: { policy.stripImageMetadataOnImport = $0; store.privacyRefreshRevision &+= 1 }
                ))

                Toggle("Blur Protected Views in Background", isOn: Binding(
                    get: { policy.blurWhenInactive },
                    set: { policy.blurWhenInactive = $0; store.privacyRefreshRevision &+= 1 }
                ))

                Toggle("Exclude from System Backups", isOn: Binding(
                    get: { policy.excludeFromSystemBackups },
                    set: { policy.excludeFromSystemBackups = $0; store.applyBackupExclusionPolicy() }
                ))

                NavigationLink("Verifiable Privacy Proof") {
                    VerifiablePrivacyProofPage(store: store)
                }

                NavigationLink("Local Diagnostics") {
                    LocalDiagnosticsPage(store: store)
                }
            } header: {
                CurioMobileSectionHeader("Data Hygiene & Access")
            }
            .textCase(nil)
        }
        .listStyle(.insetGrouped)
        .curioMobileListEdgeBlur()
        .navigationTitle("Privacy & Security")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                MobileInfoGuideButton(
                    title: "Privacy & Security",
                    summary: "Curio runs locally on your device with zero accounts, zero cloud servers, and zero telemetry.",
                    steps: [
                        ("Offline Mode", "Blocks all outbound internet requests until you explicitly allow catalog auto-fill."),
                        ("AES-256-GCM Protected Collections", "Encrypts every document value and media attachment on disk, gated by Face ID or your RAM-Only Passphrase."),
                        ("Forensic Hygiene", "SQLite secure_delete overwrites deleted rows, and photo EXIF/GPS metadata is stripped on import.")
                    ]
                )
            }
        }
    }
}

struct OutboundNetworkActivityPage: View {
    @Bindable var store: MobileWorkspaceStore
    @State private var refreshTick: Int = 0

    var body: some View {
        let _ = refreshTick
        let _ = store.privacyRefreshRevision
        let policy = CurioPrivacyPolicy.shared

        return List {
            Section {
                ForEach(CatalogProviderID.allCases) { provider in
                    Toggle(provider.displayName, isOn: Binding(
                        get: { policy.isProviderEnabled(provider) },
                        set: {
                            policy.setProviderEnabled($0, for: provider)
                            refreshTick &+= 1
                            store.privacyRefreshRevision &+= 1
                        }
                    ))
                }
            } header: {
                CurioMobileSectionHeader("Allowed Online Catalog Providers")
            }
            .textCase(nil)

            Section {
                if policy.recentOutboundRequests.isEmpty {
                    Text("Zero outbound connections in this session.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(policy.recentOutboundRequests) { entry in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(entry.host)
                                    .font(.system(.footnote, design: .monospaced))
                                Text(entry.outcome)
                                    .font(.caption)
                                    .foregroundStyle(entry.wasBlocked ? .orange : .secondary)
                            }
                            Spacer()
                            Text(entry.timestamp.formatted(date: .omitted, time: .shortened))
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(.tertiary)
                        }
                    }

                    Button("Clear Log") {
                        policy.clearOutboundRequestLog()
                        refreshTick &+= 1
                    }
                }
            } header: {
                CurioMobileSectionHeader("Session Outbound Log")
            }
            .textCase(nil)
        }
        .listStyle(.insetGrouped)
        .curioMobileListEdgeBlur()
        .navigationTitle("Outbound Network Activity")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct VaultDecryptionKeyPage: View {
    @Bindable var store: MobileWorkspaceStore

    @State private var revealedKey: String?
    @State private var newPassphrase: String = ""
    @State private var recoveryInput: String = ""

    var body: some View {
        Form {
            Section {
                if let key = revealedKey {
                    Text(key)
                        .font(.system(.subheadline, design: .monospaced))
                        .textSelection(.enabled)

                    Button {
                        store.copySensitiveSecret(key)
                    } label: {
                        Label("Copy Key (Clears in 30s)", systemImage: "doc.on.doc")
                    }

                    Button {
                        revealedKey = nil
                    } label: {
                        Label("Hide Key", systemImage: "eye.slash")
                    }
                    .help("Hide")
                } else {
                    Button {
                        Task {
                            let ok = await store.authenticateBiometricsOrPasscode(reason: "Reveal your 28-character Decryption Key")
                            guard ok else { return }
                            revealedKey = try? store.vaultKeyManager.ensureProvisionedAndReadRecoveryKey()
                        }
                    } label: {
                        Label("Reveal Decryption Key…", systemImage: "eye")
                    }
                    .help("Reveal")
                    .disabled(store.vaultKeyManager.isRAMOnlyPassphraseMode)
                }
            } header: {
                CurioMobileSectionHeader("28-Character Decryption Key")
            }
            .textCase(nil)

            Section {
                if store.vaultKeyManager.isRAMOnlyPassphraseMode {
                    LabeledContent("Mode", value: "RAM-Only Active")

                    TextField("28-character Decryption Key", text: $recoveryInput)
                        .font(.system(.footnote, design: .monospaced))
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()

                    Button("Restore Face ID Keychain Mode") {
                        do {
                            try store.vaultKeyManager.restoreKeychainMode(withRecoveryKey: recoveryInput)
                            recoveryInput = ""
                            store.privacyRefreshRevision &+= 1
                            store.showToast("Restored Face ID Keychain mode")
                        } catch {
                            store.showToast(error.localizedDescription)
                        }
                    }
                    .disabled(recoveryInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                } else {
                    SecureField("Set Passphrase (min 6 characters)", text: $newPassphrase)

                    Button("Enable RAM-Only Passphrase Mode") {
                        Task {
                            let ok = await store.authenticateBiometricsOrPasscode(reason: "Enable RAM-Only Passphrase Mode")
                            guard ok else { return }
                            do {
                                _ = try store.vaultKeyManager.ensureProvisionedAndReadRecoveryKey()
                                try store.vaultKeyManager.enableRAMOnlyPassphrase(newPassphrase)
                                newPassphrase = ""
                                revealedKey = nil
                                store.privacyRefreshRevision &+= 1
                                store.showToast("Enabled RAM-Only Passphrase Mode")
                            } catch {
                                store.showToast(error.localizedDescription)
                            }
                        }
                    }
                    .disabled(newPassphrase.trimmingCharacters(in: .whitespacesAndNewlines).count < 6)
                }
            } header: {
                CurioMobileSectionHeader("RAM-Only Passphrase Mode")
            }
            .textCase(nil)
        }
        .curioMobileListEdgeBlur()
        .navigationTitle("Decryption Key")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                MobileInfoGuideButton(
                    title: "Decryption Key",
                    summary: "Store your 28-character Decryption Key in a safe offline place. Because Curio has zero servers, nobody else can recover encrypted collections without your key or passphrase.",
                    steps: [
                        ("Face ID Keychain Mode", "Stores your decryption key in ThisDeviceOnly Keychain gated by Face ID or device passcode."),
                        ("RAM-Only Passphrase Mode", "Removes the unwrapped key from Keychain so your decryption key exists in RAM only while unlocked.")
                    ]
                )
            }
        }
    }
}

struct VerifiablePrivacyProofPage: View {
    @Bindable var store: MobileWorkspaceStore

    var body: some View {
        let _ = store.privacyRefreshRevision
        let policy = CurioPrivacyPolicy.shared

        return List {
            Section {
                LabeledContent("Cloud Accounts & Telemetry", value: "None")
                LabeledContent("Network Lockdown", value: policy.isOfflineModeEnabled ? "Offline" : "Catalog Allowed")
                LabeledContent(
                    "Encryption Key Storage",
                    value: store.vaultKeyManager.isRAMOnlyPassphraseMode ? "RAM-Only Passphrase" : "ThisDeviceOnly Keychain"
                )
                LabeledContent("Document & Media Cipher", value: "AES-256-GCM")
                LabeledContent("SQLite secure_delete", value: store.database.isSecureDeleteEnabled ? "Enabled" : "Standard")
                LabeledContent("Photo Metadata Stripping", value: policy.stripImageMetadataOnImport ? "Enabled" : "Off")
                LabeledContent(
                    "Apple Shortcuts & Siri",
                    value: policy.allowAppleShortcutsAccess ? "Per-Collection Policy" : "Disabled"
                )
                LabeledContent(
                    "Encrypted iCloud Relay",
                    value: CurioSyncSettings.shared.isEncryptediCloudRelayEnabled ? "Enabled (Zero-Knowledge)" : "Off"
                )
            } header: {
                CurioMobileSectionHeader("Live Runtime Posture")
            }
            .textCase(nil)
        }
        .listStyle(.insetGrouped)
        .curioMobileListEdgeBlur()
        .navigationTitle("Verifiable Privacy Proof")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                MobileInfoGuideButton(
                    title: "Verifiable Privacy Proof",
                    summary: "Curio embeds zero analytics, crash reporters, or third-party SDKs, and runs entirely inside your local device sandbox."
                )
            }
        }
    }
}

struct LocalDiagnosticsPage: View {
    @Bindable var store: MobileWorkspaceStore
    @State private var report: String = ""

    var body: some View {
        List {
            Section {
                Text(report)
                    .font(.system(size: 11.5, design: .monospaced))
                    .textSelection(.enabled)
                    .padding(.vertical, 4)
            } header: {
                CurioMobileSectionHeader("Inspectable Report")
            }
            .textCase(nil)

            Section {
                Button("Copy Report") {
                    UIPasteboard.general.string = report
                    store.showToast("Copied scrubbed report")
                }

                ShareLink(item: report) {
                    Text("Share Report…")
                }

                Button("Clear Diagnostics", role: .destructive) {
                    ZeroTelemetryDiagnostics.shared.clearAll()
                    report = store.generateInspectableDiagnosticReport()
                }
            }
        }
        .listStyle(.insetGrouped)
        .curioMobileListEdgeBlur()
        .navigationTitle("Local Diagnostics")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                MobileInfoGuideButton(
                    title: "Local Diagnostics",
                    summary: "Curio never uploads diagnostics automatically. File paths, UUIDs, keys, and collection or document names are scrubbed locally before inspection."
                )
            }
        }
        .onAppear {
            report = store.generateInspectableDiagnosticReport()
        }
    }
}

// MARK: - Subpage 3C: `Storage Usage`

struct StorageUsageSettingsPage: View {
    @Bindable var store: MobileWorkspaceStore

    var body: some View {
        let dbBytes = store.databaseSizeBytes
        let mediaBytes = store.mediaVaultSizeBytes

        return List {
            Section {
                LabeledContent("Collections", value: "\(store.collections.count)")
                LabeledContent("Documents", value: "\(store.orderedDocumentIDs.count)")
                LabeledContent("Lists", value: "\(store.picklists.count)")
            }

            Section {
                LabeledContent("Database Size", value: ByteCountFormatter.string(fromByteCount: dbBytes, countStyle: .file))
                LabeledContent("Media Attachments Size", value: ByteCountFormatter.string(fromByteCount: mediaBytes, countStyle: .file))

                Button("Compact Database") {
                    do {
                        try store.database.compactAndWipeFreeSpace()
                        store.privacyRefreshRevision &+= 1
                        store.showToast("Compacted database")
                    } catch {
                        store.showToast(error.localizedDescription)
                    }
                }

                Button("Add Example Collections…") {
                    store.requestInstallExampleCollectionsConfirmation()
                }
            } header: {
                CurioMobileSectionHeader("On-Device Storage")
            }
            .textCase(nil)
        }
        .listStyle(.insetGrouped)
        .curioMobileListEdgeBlur()
        .navigationTitle("Storage Usage")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                MobileInfoGuideButton(
                    title: "Storage Usage",
                    summary: "Your workspace is stored locally in SQLite WAL mode with PRAGMA secure_delete = ON alongside content-addressed encrypted media attachments."
                )
            }
        }
    }
}

// MARK: - Subpage 3D & Modal Sheet: `Curio Pro` (1:1 Mac Verbiage: `documents`)

struct CurioProSettingsPage: View {
    @Bindable var store: MobileWorkspaceStore

    var body: some View {
        MobileProPaywallContent(
            proStore: store.proStore,
            activeCollectionName: store.activeCollection?.name,
            activeCollectionDocCount: store.activeCollection.map { store.documents(in: $0.id).count }
        )
        .navigationTitle("Curio Pro")
        .navigationBarTitleDisplayMode(.inline)
    }
}

public struct MobileProPaywallSheet: View {
    @Bindable var proStore: CurioProStore
    public var activeCollectionName: String?
    public var activeCollectionDocCount: Int?
    @Environment(\.dismiss) private var dismiss

    public init(
        proStore: CurioProStore,
        activeCollectionName: String? = nil,
        activeCollectionDocCount: Int? = nil
    ) {
        self.proStore = proStore
        self.activeCollectionName = activeCollectionName
        self.activeCollectionDocCount = activeCollectionDocCount
    }

    public var body: some View {
        NavigationStack {
            MobileProPaywallContent(
                proStore: proStore,
                activeCollectionName: activeCollectionName,
                activeCollectionDocCount: activeCollectionDocCount
            )
            .navigationTitle("Curio Pro")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        dismiss()
                    } label: {
                        CurioAppleToolbarIcon("xmark")
                    }
                    .accessibilityLabel("Close")
                }
            }
        }
    }
}

struct MobileProPaywallContent: View {
    @Bindable var proStore: CurioProStore
    var activeCollectionName: String?
    var activeCollectionDocCount: Int?

    var body: some View {
        List {
            Section {
                VStack(spacing: 12) {
                    CurioMobileBadgeIcon(systemName: "crown.fill", colorHex: "#5856D6", size: 52)
                        .padding(.top, 6)

                    Text("Curio Pro")
                        .font(.title2.weight(.bold))

                    Text(
                        proStore.isProUnlocked
                            ? "Unlimited documents are unlocked across iPhone, iPad, and Mac."
                            : "Up to \(CurioProStore.freeDocumentCapPerCollection) documents per collection are free. Unlock unlimited documents with one lifetime purchase."
                    )
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
            }

            if !proStore.isProUnlocked,
               let colName = activeCollectionName,
               let count = activeCollectionDocCount {
                Section {
                    LabeledContent(colName, value: "\(count) / \(CurioProStore.freeDocumentCapPerCollection) documents")
                }
            }

            Section {
                Label("Unlimited documents in every collection", systemImage: "infinity")
                Label("All 23 field types, Group fields & live formulas", systemImage: "function")
                Label("Encrypted Device Sync & Protected Collections", systemImage: "lock.shield.fill")
                Label("Universal Purchase + Family Sharing", systemImage: "person.2.fill")
            } header: {
                CurioMobileSectionHeader("Included in Curio Pro")
            }
            .textCase(nil)

            Section {
                if proStore.isProUnlocked {
                    Label("Lifetime Active", systemImage: "checkmark.seal.fill")
                        .foregroundStyle(.green)
                        .fontWeight(.semibold)
                    if let summary = proStore.activeEntitlementSummary {
                        LabeledContent("Entitlement", value: summary)
                    }
                } else {
                    Button {
                        Task { await proStore.purchaseLifetimeUnlock() }
                    } label: {
                        Text(proStore.isPurchasing ? "Purchasing…" : "Unlock Lifetime Pro — \(proStore.formattedLifetimePrice)")
                            .fontWeight(.semibold)
                            .frame(maxWidth: .infinity)
                    }
                    .disabled(proStore.isPurchasing || proStore.isRestoring)

                    Button(proStore.isRestoring ? "Restoring…" : "Restore Purchase") {
                        Task { await proStore.restorePurchases() }
                    }
                    .disabled(proStore.isPurchasing || proStore.isRestoring)
                }

                if let status = proStore.purchaseStatusMessage, !status.isEmpty {
                    Label(status, systemImage: "checkmark.circle.fill")
                        .font(.footnote)
                        .foregroundStyle(.green)
                } else if let err = proStore.purchaseErrorMessage, !err.isEmpty {
                    Label(err, systemImage: "exclamationmark.triangle.fill")
                        .font(.footnote)
                        .foregroundStyle(.orange)
                }
            } footer: {
                HStack(spacing: 12) {
                    Link("Privacy Policy", destination: URL(string: "https://curiodb.app/privacy.html")!)
                    Text("·")
                    Link("Terms of Use", destination: URL(string: "https://curiodb.app/terms.html")!)
                }
                .font(.caption)
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.top, 6)
            }
        }
        .listStyle(.insetGrouped)
        .curioMobileListEdgeBlur()
        .task {
            if proStore.lifetimeProduct == nil {
                await proStore.refreshStoreKitState()
            }
        }
    }
}

// MARK: - Subpage 4: `Quick Guide` (Clean List of 6 Topics -> Separate Detail Page per Topic)

enum MobileQuickGuideTopic: String, CaseIterable, Identifiable {
    case collections
    case fieldsAndFormulas
    case documentsAndLinks
    case summaryExplorerCharts
    case spreadsheetsImportExport
    case shortcutsAndDeepLinks

    var id: String { rawValue }

    var numberTitle: String {
        switch self {
        case .collections: return "1. Collections & Sub-collections"
        case .fieldsAndFormulas: return "2. Fields, Dividers & Formulas"
        case .documentsAndLinks: return "3. Documents & Cross-References"
        case .summaryExplorerCharts: return "4. Summary, Explorer & Charts"
        case .spreadsheetsImportExport: return "5. Spreadsheets, Import & Export"
        case .shortcutsAndDeepLinks: return "6. Siri Shortcuts & Deep Links"
        }
    }

    var shortTitle: String {
        switch self {
        case .collections: return "Collections & Sub-collections"
        case .fieldsAndFormulas: return "Fields, Dividers & Formulas"
        case .documentsAndLinks: return "Documents & Cross-References"
        case .summaryExplorerCharts: return "Summary, Explorer & Charts"
        case .spreadsheetsImportExport: return "Spreadsheets, Import & Export"
        case .shortcutsAndDeepLinks: return "Shortcuts & Deep Links"
        }
    }

    var iconName: String {
        switch self {
        case .collections: return "folder.fill.badge.plus"
        case .fieldsAndFormulas: return "slider.horizontal.3"
        case .documentsAndLinks: return "link.circle.fill"
        case .summaryExplorerCharts: return "chart.pie.fill"
        case .spreadsheetsImportExport: return "tablecells.fill"
        case .shortcutsAndDeepLinks: return "sparkles.rectangle.stack.fill"
        }
    }

    var colorHex: String {
        switch self {
        case .collections: return "#007AFF"
        case .fieldsAndFormulas: return "#5856D6"
        case .documentsAndLinks: return "#34C759"
        case .summaryExplorerCharts: return "#FF9500"
        case .spreadsheetsImportExport: return "#00C7BE"
        case .shortcutsAndDeepLinks: return "#AF52DE"
        }
    }

    var overview: String {
        switch self {
        case .collections:
            return "Organize books, subscriptions, research, inventory, or media into structured collections — and nest sub-collections cleanly inside parent folders."
        case .fieldsAndFormulas:
            return "Customize every collection with 23 specialized field types — including repeating Group fields, Conditional Visibility rules, live Formulas, and cross-collection Summary rollups."
        case .documentsAndLinks:
            return "Capture rich documents with cover art, encrypted passwords, and two-way relational links that connect documents across collections."
        case .summaryExplorerCharts:
            return "Aggregate live totals in the Summary card, switch between List, Gallery, Table, and Board views, or open the Charts modal."
        case .spreadsheetsImportExport:
            return "Round-trip tables effortlessly with Apple Numbers, Excel, and Google Sheets without creating duplicate rows, or back up your entire workspace."
        case .shortcutsAndDeepLinks:
            return "Automate Curio with 12 native Apple Shortcuts actions and zero-code curio:// quick-capture and deep-link URLs."
        }
    }

    var steps: [(heading: String, detail: String)] {
        switch self {
        case .collections:
            return [
                ("Create a Collection", "Tap + in Collections to start from a custom schema, import a CSV file, or pick a curated template."),
                ("Nest Sub-collections", "Set Location to any parent collection when creating or editing a collection."),
                ("Protect Sensitive Data", "Enable 'Protect with password / Face ID' for AES-256-GCM encryption at rest, or 'Keep on this device only' to exclude a collection from sync."),
                ("Pin Key Documents", "Swipe right on any document or tap the pin icon so important items stay handy in the Pinned tab.")
            ]
        case .fieldsAndFormulas:
            return [
                ("Open Fields", "Open any collection or document and tap ⋯ → Fields to add, edit, or reorder fields."),
                ("Repeating Group Fields", "Add a Group field to capture either a fixed number of numbered slots or a dynamic '+ Add' list of any item type."),
                ("Conditional Field Visibility", "Enable 'Show Only When Conditions Match' on any field to dynamically show or hide fields based on visual rules or formulas."),
                ("Write Live Formulas", "Add a Formula field and tap field tokens like {Amount} to compute math, conditionals, or cross-link expressions."),
                ("Aggregate with Summary Fields", "Add a Summary field pointing to a Document, Documents, or Inverse Relationship field to calculate Count, Sum, Average, Min, or Max.")
            ]
        case .documentsAndLinks:
            return [
                ("Add & Edit Documents", "Tap the compose icon (pencil in a square) in a collection or document to create a new document, or tap the dials icon next to it inside a document to edit that document."),
                ("Link Across Collections", "Add a Document (single link) or Documents (multi-link) field targeting another collection."),
                ("Automatic Two-Way Relationships", "Keep 'Add Inverse Relationship' enabled so the target collection automatically lists every back-linked document."),
                ("Auto-Fill & Barcode Scan", "Enable 'Auto fill from online catalog' on a collection to scan ISBN/EAN barcodes or search public catalogs.")
            ]
        case .summaryExplorerCharts:
            return [
                ("Configure Summary", "Tap ⋯ → Summary in a collection to show live document counts, Sums, Averages, Mins, or Maxes."),
                ("Switch View Modes", "Tap the View Mode button in the toolbar to switch cleanly between List, Gallery, Table, and Board."),
                ("Open Charts Modal", "Tap the Charts button or ⋯ → Charts to open Bar, Donut, and Trend Swift Charts in a popup sheet.")
            ]
        case .spreadsheetsImportExport:
            return [
                ("Copy & Paste Tables", "Open Settings → Spreadsheets, Import & Export to copy a collection for Numbers, Excel, or Google Sheets."),
                ("Idempotent Sync", "Paste & Sync Rows or Sync Spreadsheet File matches rows by Short ID or Title — updating existing documents cleanly without duplicates."),
                ("Encrypted Backups", "Export a zero-knowledge AES-256-GCM encrypted .curioarchive or lossless JSON backup anytime.")
            ]
        case .shortcutsAndDeepLinks:
            return [
                ("Apple Shortcuts", "Search for 'Curio' in Apple Shortcuts to automate Add Document, Find Documents, Calculate Summary, and Sync Spreadsheet."),
                ("Instant URL Capture", "Open curio://add?collection=Name&title=Item&Field=Value links from notes, launchers, or bookmarklets.")
            ]
        }
    }

    var example: String {
        switch self {
        case .collections:
            return "Collections → + → Custom / Import CSV / Templates"
        case .fieldsAndFormulas:
            return "IF({Duration} == \"Year\", {Amount} / 12, {Amount})\nROUND({Price} * 1.0825, 2)"
        case .documentsAndLinks:
            return "curio://open?id=AB12CD"
        case .summaryExplorerCharts:
            return "View Mode → List • Gallery • Table • Board  |  ⋯ → Charts"
        case .spreadsheetsImportExport:
            return "Matched columns on Paste/Sync: Short ID, Title, and Field Names"
        case .shortcutsAndDeepLinks:
            return "curio://add?collection=Subscriptions&title=Linear&Amount=10"
        }
    }
}

struct QuickGuideSettingsPage: View {
    var body: some View {
        List {
            Section {
                ForEach(MobileQuickGuideTopic.allCases) { topic in
                    NavigationLink {
                        QuickGuideTopicDetailPage(topic: topic)
                    } label: {
                        HStack(spacing: 12) {
                            CurioMobileBadgeIcon(systemName: topic.iconName, colorHex: topic.colorHex)
                            Text(topic.numberTitle)
                                .font(.body)
                        }
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .curioMobileListEdgeBlur()
        .navigationTitle("Quick Guide")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct QuickGuideTopicDetailPage: View {
    let topic: MobileQuickGuideTopic

    var body: some View {
        List {
            Section {
                HStack(alignment: .top, spacing: 12) {
                    CurioMobileBadgeIcon(systemName: topic.iconName, colorHex: topic.colorHex, size: 34)
                    Text(topic.overview)
                        .font(.subheadline)
                }
                .padding(.vertical, 4)
            }

            Section {
                ForEach(Array(topic.steps.enumerated()), id: \.offset) { idx, step in
                    HStack(alignment: .top, spacing: 12) {
                        Text("\(idx + 1)")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(Color(hex: topic.colorHex))
                            .frame(width: 22, height: 22)
                            .background(Color(hex: topic.colorHex).opacity(0.14), in: Circle())

                        VStack(alignment: .leading, spacing: 3) {
                            Text(step.heading)
                                .font(.subheadline.weight(.semibold))
                            Text(step.detail)
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 2)
                }
            } header: {
                CurioMobileSectionHeader("How to Use It")
            }
            .textCase(nil)

            Section {
                Text(topic.example)
                    .font(.system(.footnote, design: .monospaced))
                    .textSelection(.enabled)
                    .padding(.vertical, 2)
            } header: {
                CurioMobileSectionHeader("Example")
            }
            .textCase(nil)
        }
        .listStyle(.insetGrouped)
        .curioMobileListEdgeBlur()
        .navigationTitle(topic.shortTitle)
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Subpage: `Offline Catalog Packs` (iOS Local FTS5 Index & HTTPS Shard Sync)

struct MobileCatalogPacksSettingsPage: View {
    @Bindable var store: MobileWorkspaceStore
    @State private var refreshNonce: Int = 0
    @State private var showPackFileImporter: Bool = false
    @State private var manifestURLInput: String = LocalCatalogIndex.defaultOfficialManifestURLString
    @State private var fetchedManifest: CurioCatalogManifest?
    @State private var fetchedManifestURL: URL?
    @State private var isFetchingManifest: Bool = false
    @State private var installingPackID: String?
    @State private var pendingRemovalPack: CurioCatalogPackMetadata?

    var body: some View {
        let _ = store.coreStore.dataRevision
        let _ = refreshNonce
        let index = store.coreStore.localCatalogIndex
        let totalItems = index.totalIndexedItems()
        let categoryCounts = index.categoryItemCounts()
        let packs = index.installedPacks()

        List {
            Section {
                LabeledContent("Indexed Local Items") {
                    Text(totalItems.formatted())
                        .font(.subheadline.weight(.semibold))
                }

                ForEach(CatalogCategory.allCases.filter { $0 != .customREST }, id: \.id) { cat in
                    let count = categoryCounts[cat] ?? 0
                    if count > 0 {
                        LabeledContent {
                            Text(count.formatted())
                                .foregroundStyle(.secondary)
                        } label: {
                            Label(cat.shortName, systemImage: cat.symbolName)
                        }
                    }
                }

                Button {
                    showPackFileImporter = true
                } label: {
                    Label("Import Pack File (.json / .gz)…", systemImage: "shippingbox.and.arrow.backward")
                }
            } header: {
                CurioMobileSectionHeader("Local FTS5 Index")
            } footer: {
                Text("Searches run locally on your device in under 2 ms with zero network requests, even while Offline Mode is enabled.")
            }
            .textCase(nil)

            Section {
                ForEach(packs) { pack in
                    HStack(alignment: .center, spacing: 12) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(pack.packName)
                                .font(.subheadline.weight(.semibold))
                            Text(packSubtitle(for: pack))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        Spacer(minLength: 8)

                        if pack.packID == LocalCatalogIndex.bundledCorePackID {
                            Text("Built-In")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(Color.primary.opacity(0.08), in: Capsule())
                        } else {
                            Button(role: .destructive) {
                                pendingRemovalPack = pack
                            } label: {
                                Text(pack.packID == LocalCatalogIndex.onlineCachePackID ? "Clear" : "Remove")
                                    .font(.caption.weight(.semibold))
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                            .accessibilityLabel("Remove \(pack.packName)")
                        }
                    }
                    .padding(.vertical, 2)
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        if pack.packID != LocalCatalogIndex.bundledCorePackID {
                            Button(role: .destructive) {
                                pendingRemovalPack = pack
                            } label: {
                                Label(
                                    pack.packID == LocalCatalogIndex.onlineCachePackID ? "Clear" : "Remove",
                                    systemImage: "trash"
                                )
                            }
                        }
                    }
                }
            } header: {
                CurioMobileSectionHeader("Installed Packs")
            }
            .textCase(nil)

            Section {
                HStack(spacing: 10) {
                    TextField("https://…/packs/v1/manifest.json", text: $manifestURLInput)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.go)
                        .onSubmit { fetchRemoteManifest() }

                    if isFetchingManifest {
                        ProgressView()
                    } else {
                        Button("Fetch") {
                            fetchRemoteManifest()
                        }
                        .disabled(manifestURLInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }

                if let manifest = fetchedManifest, let baseURL = fetchedManifestURL {
                    let downloadable = manifest.packs.filter { $0.packID != LocalCatalogIndex.bundledCorePackID }
                    if downloadable.isEmpty {
                        Text("No additional domain packs listed in this manifest.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(downloadable) { descriptor in
                            let installedMatch = packs.first { $0.packID == descriptor.packID }
                            let isUpToDate = installedMatch?.sha256.lowercased() == descriptor.sha256.lowercased()

                            HStack(alignment: .center, spacing: 12) {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(descriptor.packName)
                                        .font(.subheadline.weight(.semibold))
                                    Text("\(descriptor.itemCount.formatted()) items · \(ByteCountFormatter.string(fromByteCount: Int64(descriptor.byteCount), countStyle: .file))")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                    if let desc = descriptor.description, !desc.isEmpty {
                                        Text(desc)
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                    }
                                }

                                Spacer(minLength: 8)

                                if installingPackID == descriptor.packID {
                                    ProgressView()
                                } else if isUpToDate {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(.green)
                                        .accessibilityLabel("Installed and up to date")
                                } else {
                                    Button(installedMatch == nil ? "Install" : "Update") {
                                        installRemoteDescriptor(descriptor, relativeTo: baseURL)
                                    }
                                    .buttonStyle(.borderedProminent)
                                    .controlSize(.small)
                                    .disabled(installingPackID != nil)
                                }
                            }
                            .padding(.vertical, 3)
                        }
                    }
                }
            } header: {
                CurioMobileSectionHeader("Sync from HTTPS Manifest")
            } footer: {
                Text("Remote packs verify SHA-256 digests before decompressing. Turn off Offline Mode in Privacy & Security before syncing over HTTPS.")
            }
            .textCase(nil)
        }
        .listStyle(.insetGrouped)
        .curioMobileListEdgeBlur()
        .navigationTitle("Offline Catalog Packs")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                MobileInfoGuideButton(
                    title: "Offline Catalog Packs",
                    summary: "Domain catalog packs extend Curio's local SQLite FTS5 index with tens of thousands of pre-cleaned movies, games, museum artworks, instruments, and CVE advisories.",
                    steps: [
                        ("Air-Gap File Import", "Import .curiocatalog.json or .curiocatalog.json.gz files from Files or AirDrop without turning off Offline Mode."),
                        ("SHA-256 Integrity Verification", "Every remote manifest shard is verified with CryptoKit SHA-256 and bounded gzip decompression before indexing.")
                    ]
                )
            }
        }
        .fileImporter(
            isPresented: $showPackFileImporter,
            allowedContentTypes: [.json, .gzip, .data],
            allowsMultipleSelection: true
        ) { result in
            handleImportedFiles(result)
        }
        .confirmationDialog(
            pendingRemovalPack?.packID == LocalCatalogIndex.onlineCachePackID
                ? "Clear Cached Online Lookups?"
                : "Remove Catalog Pack?",
            isPresented: Binding(
                get: { pendingRemovalPack != nil },
                set: { if !$0 { pendingRemovalPack = nil } }
            ),
            titleVisibility: .visible
        ) {
            if let target = pendingRemovalPack {
                Button(
                    target.packID == LocalCatalogIndex.onlineCachePackID ? "Clear Cache" : "Remove \(target.packName)",
                    role: .destructive
                ) {
                    removePack(target)
                    pendingRemovalPack = nil
                }
            }
            Button("Cancel", role: .cancel) {
                pendingRemovalPack = nil
            }
        } message: {
            if let target = pendingRemovalPack {
                Text("Removes \(target.itemCount.formatted()) entries from the local catalog index. Your saved collection documents remain untouched.")
            }
        }
    }

    private func packSubtitle(for pack: CurioCatalogPackMetadata) -> String {
        if pack.packID == LocalCatalogIndex.onlineCachePackID {
            return "\(pack.itemCount.formatted()) cached items · \(pack.sourcePipeline)"
        }
        let shortSHA = String(pack.sha256.prefix(10))
        return "\(pack.itemCount.formatted()) items · SHA-256 ✓ \(shortSHA)…"
    }

    private func handleImportedFiles(_ result: Result<[URL], Error>) {
        switch result {
        case .failure(let error):
            store.showToast(error.localizedDescription)
        case .success(let urls):
            guard !urls.isEmpty else { return }
            var totalImported = 0
            for url in urls {
                do {
                    let meta = try store.coreStore.importCatalogPackFile(from: url)
                    totalImported += meta.itemCount
                } catch {
                    store.showToast(error.localizedDescription)
                    return
                }
            }
            refreshNonce &+= 1
            store.showToast("Indexed \(totalImported.formatted()) catalog items")
        }
    }

    private func removePack(_ pack: CurioCatalogPackMetadata) {
        do {
            let removed = try store.coreStore.removeCatalogPack(packID: pack.packID)
            refreshNonce &+= 1
            store.showToast("Removed \(removed.formatted()) catalog items")
        } catch {
            store.showToast(error.localizedDescription)
        }
    }

    private func fetchRemoteManifest() {
        let trimmed = manifestURLInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if CurioPrivacyPolicy.shared.isOfflineModeEnabled {
            store.showToast("Offline Mode is on — import a local file or turn off Offline Mode first")
            return
        }
        isFetchingManifest = true
        Task { @MainActor in
            defer { isFetchingManifest = false }
            do {
                let (manifest, url) = try await store.coreStore.fetchRemoteCatalogManifest(from: trimmed)
                fetchedManifest = manifest
                fetchedManifestURL = url
            } catch {
                store.showToast(error.localizedDescription)
            }
        }
    }

    private func installRemoteDescriptor(_ descriptor: CurioCatalogManifestPackDescriptor, relativeTo baseURL: URL) {
        installingPackID = descriptor.packID
        Task { @MainActor in
            defer { installingPackID = nil }
            do {
                let meta = try await store.coreStore.installRemoteCatalogPack(descriptor, relativeTo: baseURL)
                refreshNonce &+= 1
                store.showToast("Installed \(meta.packName) (\(meta.itemCount.formatted()) items)")
            } catch {
                store.showToast(error.localizedDescription)
            }
        }
    }
}
