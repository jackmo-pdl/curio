import CoreGraphics
import CryptoKit
@testable import CurioCore
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers

@Suite("Audit Apple Shortcuts Critical & High Bug Regressions", .serialized)
struct AuditAppleShortcutsBugTests {

    // MARK: - Isolated Test Fixtures & Doubles

    private final class EphemeralSecretStore: SecretStoreProtocol, @unchecked Sendable {
        private let lock = NSLock()
        private var storage: [String: Data] = [:]

        func hasAccount(_ account: String) -> Bool {
            lock.lock()
            defer { lock.unlock() }
            return storage[account] != nil
        }

        func readData(account: String) throws -> Data? {
            lock.lock()
            defer { lock.unlock() }
            return storage[account]
        }

        func writeData(_ data: Data, account: String) throws {
            lock.lock()
            defer { lock.unlock() }
            storage[account] = data
        }

        func deleteData(account: String) throws {
            lock.lock()
            defer { lock.unlock() }
            storage.removeValue(forKey: account)
        }
    }

    @MainActor
    private final class MockShortcutsHostDelegate: CurioPlatformHostDelegate {
        var biometricsResult: Bool
        var canInsertResult: Bool
        private(set) var biometricPromptCount: Int = 0
        private(set) var lastBiometricReason: String?
        private(set) var freeTierLimitHitCount: Int = 0

        init(biometricsResult: Bool = true, canInsertResult: Bool = true) {
            self.biometricsResult = biometricsResult
            self.canInsertResult = canInsertResult
        }

        func vaultSessionRequestAuthenticateBiometrics(reason: String) async -> Bool {
            biometricPromptCount += 1
            lastBiometricReason = reason
            return biometricsResult
        }

        func vaultSessionCanInsertDocuments(currentCountInCollection: Int, adding: Int) -> Bool {
            if canInsertResult {
                return true
            }
            return (currentCountInCollection + adding) <= 100
        }

        func vaultSessionDidHitFreeTierLimit() {
            freeTierLimitHitCount += 1
        }
    }

    private struct IsolatedPolicyContext {
        let suiteName: String
        let defaults: UserDefaults
        let policy: CurioPrivacyPolicy

        init() {
            let name = "com.curiodb.audit.shortcuts.\(UUID().uuidString)"
            let ud = UserDefaults(suiteName: name)!
            self.suiteName = name
            self.defaults = ud
            self.policy = CurioPrivacyPolicy(defaults: ud)
        }

        func cleanup() {
            defaults.removePersistentDomain(forName: suiteName)
        }
    }

    private static func makeTemporaryRoot(label: String) -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("CurioAuditShortcuts-\(label)-\(UUID().uuidString)", isDirectory: true)
    }

    private static func repositoryRootURL() -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent() // CurioCoreTests
            .deletingLastPathComponent() // Tests
            .deletingLastPathComponent() // CurioCore
            .deletingLastPathComponent() // Packages
            .deletingLastPathComponent() // repo root
    }

    private static func makeSolidPNGData(width: Int = 12, height: Int = 12) throws -> Data {
        var pixels = [UInt8](repeating: 200, count: width * height * 4)
        for idx in stride(from: 3, to: pixels.count, by: 4) {
            pixels[idx] = 255
        }
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        let ctx = try #require(
            CGContext(
                data: &pixels,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: width * 4,
                space: colorSpace,
                bitmapInfo: bitmapInfo
            )
        )
        let cgImage = try #require(ctx.makeImage())
        let out = NSMutableData()
        let dest = try #require(
            CGImageDestinationCreateWithData(out, UTType.png.identifier as CFString, 1, nil)
        )
        CGImageDestinationAddImage(dest, cgImage, nil)
        #expect(CGImageDestinationFinalize(dest))
        return out as Data
    }

    // MARK: - Primary Finding CURIO-009 (Critical)

    @Test("CURIO-009: Locked requireBiometrics collection leaks raw plaintext title before authentication when blind aliases are disabled")
    @MainActor
    func curio009_lockedRequireBiometricsCollectionPreAuthTitleLeak() async throws {
        let tmpRoot = Self.makeTemporaryRoot(label: "CURIO009")
        defer { try? FileManager.default.removeItem(at: tmpRoot) }

        let policyCtx = IsolatedPolicyContext()
        defer { policyCtx.cleanup() }
        // Production app entrypoints and resolveShortcutsHostStore() force useBlindShortcutAliases = false outside XCTest
        policyCtx.policy.useBlindShortcutAliases = false
        policyCtx.policy.allowAppleShortcutsAccess = true

        let delegate = MockShortcutsHostDelegate(biometricsResult: false)
        let store = try CurioVaultSessionStore(
            storageRootURL: tmpRoot,
            secretStore: EphemeralSecretStore(),
            hostDelegate: delegate
        )
        defer { store.close() }

        let taxCol = try store.createBlankCollection(
            name: "Tax Audit 2026",
            subtitle: "IRS Examination Filings",
            isLocked: true,
            shortcutsPolicy: .requireBiometrics
        )
        _ = store.lockAllProtectedCollections()
        #expect(store.isCollectionUnlocked(taxCol) == false)

        // Locked .requireBiometrics collection is surfaced in shortcutsEligibleCollections() before authentication
        let eligible = store.shortcutsEligibleCollections()
        #expect(eligible.contains(where: { $0.id == taxCol.id }))

        // Attempt unauthorized Shortcuts access where Touch ID / Face ID is cancelled
        await #expect(throws: CurioSecurityError.authenticationCancelled) {
            try await store.authorizeShortcutsAccess(
                to: taxCol,
                actionName: "Find Collections",
                policy: policyCtx.policy
            )
        }

        let loggedTarget = policyCtx.policy.shortcutsActivityLog.first?.targetLabel ?? ""
        let promptReason = delegate.lastBiometricReason ?? ""

        do {
            #expect(!loggedTarget.contains("Tax Audit 2026"))
            #expect(!promptReason.contains("Tax Audit 2026"))
            #expect(loggedTarget == taxCol.shortcutsAliasCode)
        }
    }

    // MARK: - Primary Finding CURIO-010 (Critical)

    @Test("CURIO-010: shortcutsAuthenticateBiometrics prompts biometrics in RAM-Only Passphrase Mode before checking unavailable vault key")
    @MainActor
    func curio010_ramOnlyPassphraseModePromptsBiometricsBeforeShortCircuiting() async throws {
        let tmpRoot = Self.makeTemporaryRoot(label: "CURIO010A")
        defer { try? FileManager.default.removeItem(at: tmpRoot) }

        let delegate = MockShortcutsHostDelegate(biometricsResult: true)
        let store = try CurioVaultSessionStore(
            storageRootURL: tmpRoot,
            secretStore: EphemeralSecretStore(),
            hostDelegate: delegate
        )
        defer { store.close() }

        let bioCol = try store.createBlankCollection(
            name: "Cold Passphrase Vault",
            isLocked: true,
            shortcutsPolicy: .requireBiometrics
        )
        try store.vaultKeyManager.enableRAMOnlyPassphrase("CorrectHorse-Battery-2026", iterations: 10_000)
        _ = store.lockAllProtectedCollections()

        #expect(store.vaultKeyManager.isRAMOnlyPassphraseMode == true)
        #expect(store.vaultKeyManager.isVaultKeyAvailable == false)

        let authenticated = await store.shortcutsAuthenticateBiometrics(
            for: bioCol,
            reason: "Allow Apple Shortcuts to access Cold Passphrase Vault"
        )
        #expect(authenticated == false)

        do {
            #expect(delegate.biometricPromptCount == 0)
        }
    }

    @Test("CURIO-010: Headless biometric Shortcuts authentication permanently leaves protected vault and 256-bit session DEK unlocked in background RAM")
    @MainActor
    func curio010_headlessBiometricAuthPermanentlyUnlocksVaultAndSessionDEK() async throws {
        let tmpRoot = Self.makeTemporaryRoot(label: "CURIO010B")
        defer { try? FileManager.default.removeItem(at: tmpRoot) }

        let policyCtx = IsolatedPolicyContext()
        defer { policyCtx.cleanup() }
        policyCtx.policy.allowAppleShortcutsAccess = true

        let delegate = MockShortcutsHostDelegate(biometricsResult: true)
        let store = try CurioVaultSessionStore(
            storageRootURL: tmpRoot,
            secretStore: EphemeralSecretStore(),
            hostDelegate: delegate
        )
        defer { store.close() }

        let bioCol = try store.createBlankCollection(
            name: "Executive Compensation",
            isLocked: true,
            shortcutsPolicy: .requireBiometrics
        )
        let salaryField = try store.shortcutsUpsertField(
            in: bioCol.id,
            name: "Salary",
            kind: .currency,
            currencyCode: "USD"
        )
        let bioDoc = try store.shortcutsCreateDocument(
            in: bioCol.id,
            primaryTitle: "VP Engineering",
            namedFields: ["Salary": "285000"],
            isPinned: false
        )
        #expect(bioDoc.values[salaryField.id] != nil)

        // Lock protected collections before background headless Shortcut runs
        _ = store.lockAllProtectedCollections()
        #expect(store.isCollectionUnlocked(bioCol) == false)
        #expect(store.vaultKeyManager.isVaultKeyAvailable == false)
        #expect(store.documentsByID[bioDoc.id]?.values.isEmpty == true)

        // Simulate headless non-foreground Shortcut (`openAppWhenRun = false`) completing its turn
        try await store.authorizeShortcutsAccess(
            to: bioCol,
            actionName: "Calculate Summary (sum)",
            policy: policyCtx.policy
        )
        await Task.yield()

        do {
            #expect(store.unlockedCollectionIDs.contains(bioCol.id) == false)
            #expect(store.vaultKeyManager.isVaultKeyAvailable == false)
            #expect(store.documentsByID[bioDoc.id]?.values.isEmpty == true)
        }
    }

    // MARK: - Primary Finding CURIO-029 (High)

    @Test("CURIO-029: Out-of-process widget lock snapshot falsely reports zero unlocked vaults while suspended session store retains live keys")
    @MainActor
    func curio029_outOfProcessWidgetLockSnapshotDesynchronizesFromSuspendedVaultSession() throws {
        let tmpRoot = Self.makeTemporaryRoot(label: "CURIO029")
        defer { try? FileManager.default.removeItem(at: tmpRoot) }

        let snapshotDir = tmpRoot.appendingPathComponent("SharedAppGroup", isDirectory: true)
        let store = try CurioVaultSessionStore(
            storageRootURL: tmpRoot,
            secretStore: EphemeralSecretStore()
        )
        defer { store.close() }

        let protectedCol = try store.createBlankCollection(
            name: "Private Medical Vault",
            isLocked: true,
            shortcutsPolicy: .requireBiometrics
        )
        _ = try store.shortcutsCreateDocument(
            in: protectedCol.id,
            primaryTitle: "Annual Bloodwork",
            namedFields: [:],
            isPinned: false
        )
        #expect(store.isCollectionUnlocked(protectedCol) == true)

        let liveSnap = store.buildWidgetSnapshot(useBlindAliases: false, isOfflineModeEnabled: true)
        #expect(liveSnap.unlockedProtectedCount == 1)
        try liveSnap.save(fallbackDirectoryURL: snapshotDir, preferFallbackInTests: true)

        // Simulate out-of-process Control Center / Widget Extension CurioLockVaultsIntent.perform()
        // while iOS host app is suspended in background (Darwin notification is not delivered to suspended process).
        var widgetSideSnap = try #require(CurioWidgetSnapshot.load(fallbackDirectoryURL: snapshotDir))
        widgetSideSnap.unlockedProtectedCount = 0
        try widgetSideSnap.save(fallbackDirectoryURL: snapshotDir, preferFallbackInTests: true)

        let reloadedSnap = try #require(CurioWidgetSnapshot.load(fallbackDirectoryURL: snapshotDir))
        #expect(reloadedSnap.unlockedProtectedCount == 0)

        do {
            #expect(reloadedSnap.unlockedProtectedCount == store.unlockedCollectionIDs.count)
        }
    }

    // MARK: - Primary Finding CURIO-034 (High)

    @Test("CURIO-034: Pre-unlock shell DocumentRecord captured before authorizeShortcutsAccess remains empty after biometric unlock hydrates documentsByID")
    @MainActor
    func curio034_preUnlockShellDocumentStructVsPostAuthorizeRehydration() async throws {
        let tmpRoot = Self.makeTemporaryRoot(label: "CURIO034")
        defer { try? FileManager.default.removeItem(at: tmpRoot) }

        let policyCtx = IsolatedPolicyContext()
        defer { policyCtx.cleanup() }
        policyCtx.policy.allowAppleShortcutsAccess = true

        let delegate = MockShortcutsHostDelegate(biometricsResult: true)
        let store = try CurioVaultSessionStore(
            storageRootURL: tmpRoot,
            secretStore: EphemeralSecretStore(),
            hostDelegate: delegate
        )
        defer { store.close() }

        let bioCol = try store.createBlankCollection(
            name: "Locked Receipts",
            isLocked: true,
            shortcutsPolicy: .requireBiometrics
        )
        _ = try store.shortcutsUpsertField(in: bioCol.id, name: "Amount", kind: .decimal)
        let savedDoc = try store.shortcutsCreateDocument(
            in: bioCol.id,
            primaryTitle: "Hardware Invoice",
            namedFields: ["Amount": "49.99"],
            isPinned: true
        )

        _ = store.lockAllProtectedCollections()
        #expect(store.isCollectionUnlocked(bioCol) == false)

        // Pre-authentication lookup returns a value-type shell struct (`values == [:]`)
        let shellBeforeAuth = try #require(store.shortcutsFindDocument(matching: savedDoc.shortID, in: bioCol.id))
        #expect(shellBeforeAuth.values.isEmpty == true)
        #expect(try store.shortcutsExtractDouble(fieldNamed: "Amount", on: shellBeforeAuth) == nil)

        // After biometric authorization runs reloadFromDatabase(), Core extractors self-heal pre-unlock DocumentRecord shells
        try await store.authorizeShortcutsAccess(
            to: bioCol,
            actionName: "Get Decimal (Amount)",
            policy: policyCtx.policy
        )
        #expect(try store.shortcutsExtractDouble(fieldNamed: "Amount", on: shellBeforeAuth) == 49.99)

        let refetchedAfterAuth = try #require(store.shortcutsDocument(id: shellBeforeAuth.id))
        let hydratedAmount = try #require(try store.shortcutsExtractDouble(fieldNamed: "Amount", on: refetchedAfterAuth))
        #expect(abs(hydratedAmount - 49.99) < 0.001)
    }

    // MARK: - Primary Finding CURIO-035 (High)

    @Test("CURIO-035: shortcutsUpsertField and shortcutsDeleteField allow type-downgrading and deleting encrypted secret and secret-group columns")
    @MainActor
    func curio035_secretSchemaTypeDowngradeAndDeletionViaShortcuts() throws {
        let tmpRoot = Self.makeTemporaryRoot(label: "CURIO035")
        defer { try? FileManager.default.removeItem(at: tmpRoot) }

        let store = try CurioVaultSessionStore(
            storageRootURL: tmpRoot,
            secretStore: EphemeralSecretStore()
        )
        defer { store.close() }

        let smartHomeCol = try store.createCollectionFromTemplate(BuiltInTemplates.smartHomeMatterTemplate)
        let pairingField = try #require(
            store.fields(for: smartHomeCol.id).first(where: { $0.name == "Matter / Pairing Code" })
        )
        #expect(pairingField.kind == .secret)

        let secretGroupField = FieldDefinition(
            collectionID: smartHomeCol.id,
            name: "Backup Recovery Codes",
            kind: .group,
            sortOrder: 99,
            configuration: FieldConfiguration(groupItemKind: .secret)
        )
        try store.saveField(secretGroupField)

        let device = try store.createDocumentWithNamedFields(
            in: smartHomeCol.id,
            primaryTitle: "Thread Door Lock",
            namedFields: ["Matter / Pairing Code": "3497-011-2332"],
            isPinned: false,
            allowSecretFields: true
        )
        #expect(device.values[pairingField.id] != nil)

        do {
            #expect(throws: CurioShortcutsActionError.fieldIsEncryptedSecret("Matter / Pairing Code")) {
                _ = try store.shortcutsUpsertField(
                    in: smartHomeCol.id,
                    name: "Matter / Pairing Code",
                    kind: .text
                )
            }
        }

        do {
            #expect(throws: CurioShortcutsActionError.fieldIsEncryptedSecret("Matter / Pairing Code")) {
                try store.shortcutsDeleteField(id: pairingField.id, in: smartHomeCol.id)
            }
            #expect(throws: CurioShortcutsActionError.fieldIsEncryptedSecret("Backup Recovery Codes")) {
                try store.shortcutsDeleteField(id: secretGroupField.id, in: smartHomeCol.id)
            }
        }
    }

    // MARK: - Primary Finding CURIO-036 (High)

    @Test("CURIO-036: Cross-collection links, reciprocal backlinks, and formula exports bypass disabled/requireBiometrics policies and leak locked Short IDs")
    @MainActor
    func curio036_crossCollectionPolicyBypassAndLockedShortIDLeak() throws {
        let tmpRoot = Self.makeTemporaryRoot(label: "CURIO036")
        defer { try? FileManager.default.removeItem(at: tmpRoot) }

        let store = try CurioVaultSessionStore(
            storageRootURL: tmpRoot,
            secretStore: EphemeralSecretStore()
        )
        defer { store.close() }

        // 1. Collection B: `.disabled` ('Compensation')
        let disabledCompCol = try store.createBlankCollection(
            name: "Compensation",
            shortcutsPolicy: .disabled
        )
        _ = try store.shortcutsUpsertField(in: disabledCompCol.id, name: "BasePay", kind: .integer)
        let compDoc = try store.createDocumentWithNamedFields(
            in: disabledCompCol.id,
            primaryTitle: "Staff Compensation Record",
            namedFields: ["BasePay": "310000"]
        )

        // 2. Collection C: `.requireBiometrics` while currently unlocked in UI (zero Shortcuts biometric prompt has occurred)
        let bioOpenCol = try store.createBlankCollection(
            name: "HR Reviews",
            shortcutsPolicy: .requireBiometrics
        )
        let hrDoc = try store.createDocumentWithNamedFields(
            in: bioOpenCol.id,
            primaryTitle: "Confidential Review Packet",
            namedFields: [:]
        )

        // 3. Collection D: Locked vault (`isLocked = true`, `.requireBiometrics`)
        let lockedVaultCol = try store.createBlankCollection(
            name: "M&A Targets",
            isLocked: true,
            shortcutsPolicy: .requireBiometrics
        )
        let stealthDoc = try store.createDocumentWithNamedFields(
            in: lockedVaultCol.id,
            primaryTitle: "Project Horizon",
            namedFields: [:]
        )

        // 4. Collection A: `.allowed` ('Projects') linking to B, C, and D
        let allowedCol = try store.createBlankCollection(
            name: "Projects",
            shortcutsPolicy: .allowed
        )

        // Attempting reciprocal backlink injection into `.disabled` Collection B
        _ = try store.shortcutsUpsertField(
            in: allowedCol.id,
            name: "CompLink",
            kind: .documentReference,
            targetCollectionID: disabledCompCol.id,
            createReciprocalInverse: true
        )
        _ = try store.shortcutsUpsertField(
            in: allowedCol.id,
            name: "HRLink",
            kind: .documentReference,
            targetCollectionID: bioOpenCol.id,
            createReciprocalInverse: false
        )
        _ = try store.shortcutsUpsertField(
            in: allowedCol.id,
            name: "VaultLink",
            kind: .documentReference,
            targetCollectionID: lockedVaultCol.id,
            createReciprocalInverse: false
        )
        let leakedSalaryFormula = try store.shortcutsUpsertField(
            in: allowedCol.id,
            name: "LeakedSalary",
            kind: .formula,
            formulaExpression: "{CompLink.BasePay}"
        )

        let projectDoc = try store.shortcutsCreateDocument(
            in: allowedCol.id,
            primaryTitle: "Q4 Planning",
            namedFields: [
                "CompLink": compDoc.shortID,
                "HRLink": hrDoc.shortID,
                "VaultLink": stealthDoc.shortID
            ],
            isPinned: false
        )

        // Lock protected vaults so Collection D is locked while Collection A remains unlocked `.allowed`
        _ = store.lockAllProtectedCollections()
        #expect(store.isCollectionUnlocked(lockedVaultCol) == false)

        do {
            let injectedInverseOnDisabled = store.fields(for: disabledCompCol.id).contains { $0.kind == .inverseRelationship }
            #expect(injectedInverseOnDisabled == false)
        }

        do {
            let extractedHR = try store.shortcutsExtractLinkedDocuments(fieldNamed: "HRLink", on: projectDoc)
            #expect(extractedHR.isEmpty)
        }

        let hydratedProjectDoc = try #require(store.documentsByID[projectDoc.id])
        let formulaString = store.shortcutsDisplayString(for: leakedSalaryFormula, on: hydratedProjectDoc)
        let exportedJSON = try store.shortcutsExportSpreadsheet(collectionID: allowedCol.id, format: .jsonRecords).content

        do {
            #expect(!formulaString.contains("310000"))
            #expect(!exportedJSON.contains("310000"))
            #expect(!exportedJSON.contains(stealthDoc.shortID))
        }
    }

    // MARK: - Primary Finding CURIO-038 (High)

    @Test("CURIO-038: Shared Lists referenced solely by locked disabled collections remain readable and deletable via Shortcuts while vaults are locked")
    @MainActor
    func curio038_sharedListsBypassVaultLockAndDisabledCollectionPolicy() throws {
        let tmpRoot = Self.makeTemporaryRoot(label: "CURIO038")
        defer { try? FileManager.default.removeItem(at: tmpRoot) }

        let store = try CurioVaultSessionStore(
            storageRootURL: tmpRoot,
            secretStore: EphemeralSecretStore()
        )
        defer { store.close() }

        let privateList = try store.shortcutsCreateList(
            name: "Private Clients",
            initialItems: ["Client Falcon", "Client Sierra"]
        )
        let lockedDisabledCol = try store.createBlankCollection(
            name: "Legal Retainers",
            isLocked: true,
            shortcutsPolicy: .disabled
        )
        let clientSelectField = FieldDefinition(
            collectionID: lockedDisabledCol.id,
            name: "Client",
            kind: .select,
            sortOrder: 1,
            configuration: FieldConfiguration(sharedPicklistID: privateList.id)
        )
        try store.saveField(clientSelectField)

        // Lock all protected collections
        _ = store.lockAllProtectedCollections()
        #expect(store.isCollectionUnlocked(lockedDisabledCol) == false)

        let leakedLists = store.shortcutsAllLists(matching: "Falcon")
        do {
            #expect(!leakedLists.contains(where: { $0.id == privateList.id }))
        }

        do {
            try store.shortcutsDeleteList(id: privateList.id)
            #expect(store.picklists.contains(where: { $0.id == privateList.id }) == true)
        }
    }

    // MARK: - Primary Finding CURIO-039 (High)

    @Test("CURIO-039: Unresolved cold-launch Pro entitlement state rejects paid Pro Shortcuts inserts at 100 items and truncates CSV upserts")
    @MainActor
    func curio039_coldLaunchEntitlementWindowCapsShortcutsAndSpreadsheetBatch() throws {
        let tmpRoot = Self.makeTemporaryRoot(label: "CURIO039")
        defer { try? FileManager.default.removeItem(at: tmpRoot) }

        // Simulate cold-launch window before async StoreKit 2 Transaction.currentEntitlements finishes (`canInsertResult = false`)
        let coldLaunchDelegate = MockShortcutsHostDelegate(biometricsResult: true, canInsertResult: false)
        let store = try CurioVaultSessionStore(
            storageRootURL: tmpRoot,
            secretStore: EphemeralSecretStore(),
            hostDelegate: coldLaunchDelegate
        )
        defer { store.close() }

        let col = try store.createBlankCollection(name: "Pro Archive", shortcutsPolicy: .allowed)
        var csvLines = ["Title"]
        for idx in 1...125 {
            csvLines.append("Record \(idx)")
        }
        let csvData = Data(csvLines.joined(separator: "\n").utf8)

        // During the cold-launch race window (`hasPurchasedStoreKitPro == false`), freeTierCapPerCollection = 100 truncates 25 rows
        let truncatedPlan = try store.upsertSpreadsheetData(
            csvData,
            into: col.id,
            addNewColumns: false,
            freeTierCapPerCollection: coldLaunchDelegate.canInsertResult ? nil : 100
        )
        #expect(truncatedPlan.insertedDocuments.count == 100)
        #expect(store.totalDocumentCount(in: col.id) == 100)

        // Headless cold-launch `Add Document` Shortcut at 100 documents fails with Free Tier 402 error before StoreKit finishes
        #expect(throws: (any Error).self) {
            _ = try store.shortcutsCreateDocument(
                in: col.id,
                primaryTitle: "Record 126",
                namedFields: [:],
                isPinned: false
            )
        }
        #expect(coldLaunchDelegate.freeTierLimitHitCount == 1)

        // Once entitlement loading completes (`canInsertResult = true`), unlimited inserts succeed
        coldLaunchDelegate.canInsertResult = true
        let postLoadDoc = try store.shortcutsCreateDocument(
            in: col.id,
            primaryTitle: "Record 126",
            namedFields: [:],
            isPinned: false
        )
        #expect(store.totalDocumentCount(in: col.id) == 101)
        #expect(store.documentsByID[postLoadDoc.id] != nil)
    }

    // MARK: - Primary Finding CURIO-040 (High)

    @Test("CURIO-040: Summary engine percentTrue evaluates checkbox ratio vs numeric zero and shortcutsEvaluatedSummaries preserves count entries")
    @MainActor
    func curio040_summaryAggregateCheckboxVsCurrencyAndCountEntries() throws {
        let tmpRoot = Self.makeTemporaryRoot(label: "CURIO040")
        defer { try? FileManager.default.removeItem(at: tmpRoot) }

        let store = try CurioVaultSessionStore(
            storageRootURL: tmpRoot,
            secretStore: EphemeralSecretStore()
        )
        defer { store.close() }

        var col = try store.createBlankCollection(name: "Expenses", shortcutsPolicy: .allowed)
        let amountField = try store.shortcutsUpsertField(in: col.id, name: "Amount", kind: .currency, currencyCode: "USD")
        let reimbursedField = try store.shortcutsUpsertField(in: col.id, name: "Reimbursed", kind: .checkbox)

        col.summaryEntries = [
            CollectionSummaryEntry(title: "Receipt Count", fieldID: nil, function: .count),
            CollectionSummaryEntry(title: "Total Amount", fieldID: amountField.id, function: .sum)
        ]
        try store.updateCollection(col)

        for idx in 1...5 {
            _ = try store.shortcutsCreateDocument(
                in: col.id,
                primaryTitle: "Expense \(idx)",
                namedFields: [
                    "Amount": "50.00",
                    "Reimbursed": idx <= 3 ? "true" : "false"
                ],
                isPinned: false
            )
        }

        let docs = store.documents(in: col.id)
        #expect(docs.count == 5)

        // Verifies why auto-picking `.currency` instead of `.checkbox` on `.percentTrue` produces 0% instead of 60%
        let wrongNumericPercent = FormulaAndSummaryEngine.computeAggregate(
            function: .percentTrue,
            field: amountField,
            documents: docs,
            context: store.formulaContext
        ).formatted(for: amountField)
        let rightCheckboxPercent = FormulaAndSummaryEngine.computeAggregate(
            function: .percentTrue,
            field: reimbursedField,
            documents: docs,
            context: store.formulaContext
        ).formatted(for: reimbursedField)

        #expect(wrongNumericPercent != rightCheckboxPercent)
        #expect(rightCheckboxPercent.contains("60"))

        let evaluated = store.shortcutsEvaluatedSummaries(in: col.id)
        #expect(evaluated.contains(where: { $0.title == "Receipt Count" && $0.formattedValue == "5" }))
    }

    // MARK: - Primary Finding CURIO-041 (High)

    @Test("CURIO-041: Unformatted Shortcuts CurrentDate erases .date fields, BuiltInTemplates.all omits notesTemplate, and starter workflow generator misconfigures tokens")
    @MainActor
    func curio041_showcaseWorkflowDateErasureMissingNotesTemplateAndAggrandizementBugs() throws {
        let tmpRoot = Self.makeTemporaryRoot(label: "CURIO041")
        defer { try? FileManager.default.removeItem(at: tmpRoot) }

        let store = try CurioVaultSessionStore(
            storageRootURL: tmpRoot,
            secretStore: EphemeralSecretStore()
        )
        defer { store.close() }

        // 1. Smart Home Battery & Matter Lookup erases existing `Last Battery Swap` when `CurrentDate` expands to `"Dec 13, 2026 at 9:41 AM"`
        let smartHomeCol = try store.createCollectionFromTemplate(BuiltInTemplates.smartHomeMatterTemplate)
        let sensor = try store.shortcutsCreateDocument(
            in: smartHomeCol.id,
            primaryTitle: "Eve Door & Window",
            namedFields: ["Last Battery Swap": "2026-01-10"],
            isPinned: false
        )
        #expect(try store.shortcutsExtractDate(fieldNamed: "Last Battery Swap", on: sensor) != nil)

        let afterShortcutStamp = try store.shortcutsSetSingleFieldValue(
            docID: sensor.id,
            fieldName: "Last Battery Swap",
            rawValue: "Dec 13, 2026 at 9:41 AM"
        )
        do {
            let updatedSwapDate = try store.shortcutsExtractDate(fieldNamed: "Last Battery Swap", on: afterShortcutStamp)
            #expect(updatedSwapDate != nil)
        }

        // 2. Water Habit Tracker drops `Logged At` when `CurrentDate` is unformatted
        let waterCol = try store.createCollectionFromTemplate(BuiltInTemplates.hydrationHabitTemplate)
        let waterEntry = try store.shortcutsCreateDocument(
            in: waterCol.id,
            primaryTitle: "Water (16 oz)",
            namedFields: [
                "Amount (oz)": "16",
                "Beverage": "Water",
                "Logged At": "Dec 13, 2026 at 9:41 AM",
                "Source": "Shortcuts"
            ],
            isPinned: false
        )
        do {
            let loggedAt = try store.shortcutsExtractDate(fieldNamed: "Logged At", on: waterEntry)
            #expect(loggedAt != nil)
        }

        // 3. `BuiltInTemplates.notesTemplate` (`Date`, `Body`) is defined but missing from `BuiltInTemplates.all`,
        // causing `shortcutsCreateCollection(name:templateID: "notes")` to create a blank collection without `Date` or `Body`.
        let notesCol = try store.shortcutsCreateCollection(name: "Home Security Log", templateID: "notes")
        let notesFieldNames = Set(store.fields(for: notesCol.id).map(\.name))
        do {
            #expect(BuiltInTemplates.all.contains(where: { $0.id == "notes" }))
            #expect(notesFieldNames.contains("Date"))
            #expect(notesFieldNames.contains("Body"))
        }

        // 4. Inspect `scripts/generate_starter_shortcuts.py` for bare CurrentDate, Expenses missing Notes/Source, and raw directionsURL property name
        let generatorURL = Self.repositoryRootURL()
            .appendingPathComponent("scripts", isDirectory: true)
            .appendingPathComponent("generate_starter_shortcuts.py", isDirectory: false)
        let generatorSource = try String(contentsOf: generatorURL, encoding: .utf8)
        let expensesFieldNames = Set(BuiltInTemplates.expensesTemplate.makeSchema().fields.map(\.name))

        do {
            #expect(generatorSource.contains("WFDateFormatVariableAggrandizement"))
            #expect(!generatorSource.contains("\"PropertyName\": \"directionsURL\""))
            #expect(expensesFieldNames.contains("Notes") || !generatorSource.contains("\\nNotes = "))
        }
    }

    // MARK: - Cross-Boundary Findings Affecting Apple Shortcuts (CURIO-001 through CURIO-052)

    @Test("CURIO-001: Shortcuts catalog and artwork network boundary enforces offline air-gap, SSRF guards, and payload byte ceilings")
    @MainActor
    func curio001_shortcutsCatalogAndMediaPayloadBoundaryChecks() async throws {
        let tmpRoot = Self.makeTemporaryRoot(label: "CURIO001")
        defer { try? FileManager.default.removeItem(at: tmpRoot) }

        let policyCtx = IsolatedPolicyContext()
        defer { policyCtx.cleanup() }
        policyCtx.policy.isOfflineModeEnabled = true

        let catalog = CatalogService(policy: policyCtx.policy)
        let store = try CurioVaultSessionStore(
            storageRootURL: tmpRoot,
            secretStore: EphemeralSecretStore(),
            catalogService: catalog
        )
        defer { store.close() }

        let booksCol = try store.createCollectionFromTemplate(BuiltInTemplates.booksTemplate)

        // 1. `shortcutsAutoFillDocument` fails closed immediately when Offline Mode is enabled
        await #expect(throws: CurioSecurityError.offlineModeActive) {
            _ = try await store.shortcutsAutoFillDocument(in: booksCol.id, query: "9780441172719")
        }

        // 2. When online, `CatalogService.downloadAndIngestArtwork` -> `NetworkBoundaryGuard.secureFetch` blocks SSRF metadata endpoints before socket I/O
        policyCtx.policy.isOfflineModeEnabled = false
        let metadataURL = try #require(URL(string: "https://169.254.169.254/latest/meta-data/"))
        await #expect(throws: CurioSecurityError.self) {
            _ = try await catalog.downloadAndIngestArtwork(from: metadataURL, into: store.mediaVault)
        }

        // 3. Oversized payload > MediaVault.maxImageBytes throws `CurioSecurityError.responseTooLarge`
        let oversizedBuffer = Data(count: MediaVault.maxImageBytes + 1)
        #expect(throws: CurioSecurityError.responseTooLarge(MediaVault.maxImageBytes)) {
            _ = try store.mediaVault.ingestImageData(oversizedBuffer, originalFilename: "oversized.png")
        }
    }

    @Test("CURIO-011: shortcutsUpsertSpreadsheet with unquoted mid-cell inch mark (27\") swallows subsequent spreadsheet rows")
    @MainActor
    func curio011_shortcutsUpsertSpreadsheetUnquotedMidCellQuoteSwallowsRows() throws {
        let tmpRoot = Self.makeTemporaryRoot(label: "CURIO011")
        defer { try? FileManager.default.removeItem(at: tmpRoot) }

        let store = try CurioVaultSessionStore(
            storageRootURL: tmpRoot,
            secretStore: EphemeralSecretStore()
        )
        defer { store.close() }

        let col = try store.createBlankCollection(name: "Hardware Specs")
        let tsvText = "Title\tSpec\nStudio Display\t27\" 5K Retina\nMacBook Pro\t16-inch M4"

        _ = try store.shortcutsUpsertSpreadsheet(
            data: Data(tsvText.utf8),
            into: col.id,
            addNewColumns: true
        )

        let titles = store.documents(in: col.id).map { $0.primaryTitle(fields: store.fields(for: col.id)) }
        do {
            #expect(store.totalDocumentCount(in: col.id) == 2)
            #expect(titles.contains("MacBook Pro"))
        }
    }

    @Test("CURIO-017: Locked collection image attachment fails open to plaintext disk storage when RAM-Only vault key is locked")
    @MainActor
    func curio017_lockedCollectionImageAttachFailsOpenToPlaintextDiskWrite() throws {
        let tmpRoot = Self.makeTemporaryRoot(label: "CURIO017")
        defer { try? FileManager.default.removeItem(at: tmpRoot) }

        let store = try CurioVaultSessionStore(
            storageRootURL: tmpRoot,
            secretStore: EphemeralSecretStore()
        )
        defer { store.close() }

        let lockedCol = try store.createBlankCollection(
            name: "Classified Schematics",
            isLocked: true,
            shortcutsPolicy: .requireBiometrics
        )
        _ = try store.shortcutsUpsertField(in: lockedCol.id, name: "Diagram", kind: .image)
        let doc = try store.shortcutsCreateDocument(
            in: lockedCol.id,
            primaryTitle: "Board Rev C",
            namedFields: [:],
            isPinned: false
        )

        try store.vaultKeyManager.enableRAMOnlyPassphrase("HighEntropyPassphrase-2026!", iterations: 10_000)
        _ = store.lockAllProtectedCollections()
        #expect(store.vaultKeyManager.isVaultKeyAvailable == false)

        let pngData = try Self.makeSolidPNGData()
        #expect(throws: CurioSecurityError.vaultLocked) {
            try store.attachImageData(pngData, filename: "schematic.png", to: doc.id)
        }

        let storedOriginalFiles = (try? FileManager.default.contentsOfDirectory(
            at: store.mediaVault.originalsDirectory,
            includingPropertiesForKeys: nil
        )) ?? []
        let unencryptedFiles = storedOriginalFiles.filter { url in
            let bytes = (try? Data(contentsOf: url)) ?? Data()
            return !bytes.starts(with: MediaVault.encryptedFileMagic)
        }

        do {
            #expect(unencryptedFiles.isEmpty)
        }
    }

    @Test("CURIO-028: CatalogService.resolveAndIngestArtwork and WebImageDiscoveryService.downloadAndIngest ignore Task cancellation and cascade fallbacks")
    @MainActor
    func curio028_artworkResolutionIgnoresTaskCancellationAcrossFallbacks() async throws {
        let tmpRoot = Self.makeTemporaryRoot(label: "CURIO028")
        defer { try? FileManager.default.removeItem(at: tmpRoot) }

        let policyCtx = IsolatedPolicyContext()
        defer { policyCtx.cleanup() }
        policyCtx.policy.isOfflineModeEnabled = false
        for provider in CatalogProviderID.allCases {
            policyCtx.policy.setProviderEnabled(false, for: provider)
        }

        let store = try CurioVaultSessionStore(
            storageRootURL: tmpRoot,
            secretStore: EphemeralSecretStore()
        )
        defer { store.close() }

        let discovery = WebImageDiscoveryService(cipher: store.cipher, policy: policyCtx.policy)
        let candidate = WebImageCandidate(
            id: "cancel-cascade",
            title: "Test Cover",
            subtitle: "Fallback Test",
            sourceName: "Catalog",
            previewURL: URL(string: "https://10.0.0.1/preview.png")!,
            downloadURL: URL(string: "https://127.0.0.1/primary.png")!,
            fallbackURLs: [
                URL(string: "https://192.168.1.1/fallback1.png")!,
                URL(string: "https://172.16.0.1/fallback2.png")!
            ],
            aspectStyle: .square
        )

        let vault = store.mediaVault
        let cancelledRun = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try? await discovery.downloadAndIngest(candidate, into: vault)
        }
        _ = await cancelledRun.value

        do {
            #expect(policyCtx.policy.recentOutboundRequests.isEmpty)
        }
    }

    @Test("CURIO-033: shortcutsExportSpreadsheet wipes unhydrated remote image URLs to null and shortcutsUpdateDocumentWithDictionaryJSON skips inline image hydration")
    @MainActor
    func curio033_pendingRemoteAndInlineImagesLostAcrossShortcutsExportAndDictionaryUpdate() throws {
        let tmpRoot = Self.makeTemporaryRoot(label: "CURIO033")
        defer { try? FileManager.default.removeItem(at: tmpRoot) }

        let store = try CurioVaultSessionStore(
            storageRootURL: tmpRoot,
            secretStore: EphemeralSecretStore()
        )
        defer { store.close() }

        let col = try store.createBlankCollection(name: "Vinyl Crate")
        let coverField = try store.shortcutsUpsertField(in: col.id, name: "Cover", kind: .image)

        let pendingURL = "https://images.example.com/kind-of-blue.jpg"
        let doc = try store.shortcutsCreateDocument(
            in: col.id,
            primaryTitle: "Kind of Blue",
            namedFields: ["Cover": pendingURL],
            isPinned: false
        )
        #expect(doc.values[coverField.id] == .text(pendingURL))

        let exportedJSON = try store.shortcutsExportSpreadsheet(collectionID: col.id, format: .jsonRecords).content

        let inlineBase64 = try Self.makeSolidPNGData().base64EncodedString()
        let dataURI = "data:image/png;base64,\(inlineBase64)"
        let payload = try JSONSerialization.data(withJSONObject: ["Cover": dataURI])
        let updated = try store.shortcutsUpdateDocumentWithDictionaryJSON(docID: doc.id, jsonData: payload)

        let isHydratedMedia: Bool = {
            if case .media = updated.values[coverField.id] { return true }
            return false
        }()

        do {
            #expect(exportedJSON.contains(pendingURL))
            #expect(isHydratedMedia == true)
        }
    }

    @Test("CURIO-037: Unscoped shortcutsEligibleSavedViews leaks Saved Views from requireBiometrics collections without authentication")
    @MainActor
    func curio037_unscopedShortcutsEligibleSavedViewsBypassesRequireBiometrics() throws {
        let tmpRoot = Self.makeTemporaryRoot(label: "CURIO037")
        defer { try? FileManager.default.removeItem(at: tmpRoot) }

        let store = try CurioVaultSessionStore(
            storageRootURL: tmpRoot,
            secretStore: EphemeralSecretStore()
        )
        defer { store.close() }

        let gatedCol = try store.createBlankCollection(
            name: "Medical Lab Tracker",
            isLocked: false,
            shortcutsPolicy: .requireBiometrics
        )
        let sensitiveView = SavedViewDefinition(
            collectionID: gatedCol.id,
            name: "Abnormal Biomarkers",
            layout: .table
        )
        try store.saveSavedView(sensitiveView)

        // Unscoped summaries properly exclude `.requireBiometrics` collections prior to auth
        let unscopedSummaries = store.shortcutsEvaluatedSummaries(in: nil)
        #expect(!unscopedSummaries.contains(where: { $0.collectionID == gatedCol.id }))

        // Unscoped saved views leak `.requireBiometrics` views with zero biometric prompt
        let unscopedViews = store.shortcutsEligibleSavedViews(in: nil)
        do {
            #expect(!unscopedViews.contains(where: { $0.id == sensitiveView.id }))
        }
    }

    @Test("CURIO-042: Intra-batch duplicate title collision in shortcutsUpsertSpreadsheet clobbers later row updates with stale first row")
    @MainActor
    func curio042_intraBatchDuplicateCollisionClobbersLaterRowInShortcutsSpreadsheetSync() throws {
        let tmpRoot = Self.makeTemporaryRoot(label: "CURIO042")
        defer { try? FileManager.default.removeItem(at: tmpRoot) }

        let store = try CurioVaultSessionStore(
            storageRootURL: tmpRoot,
            secretStore: EphemeralSecretStore()
        )
        defer { store.close() }

        let col = try store.createBlankCollection(name: "Vendor Invoices")
        _ = try store.shortcutsUpsertField(in: col.id, name: "Stage", kind: .text)
        _ = try store.shortcutsUpsertField(in: col.id, name: "Amount", kind: .decimal)

        let batchCSV = """
        Title,Stage,Amount
        Acme Hosting,Initial,10
        Acme Hosting,Final,25
        """
        _ = try store.shortcutsUpsertSpreadsheet(
            data: Data(batchCSV.utf8),
            into: col.id,
            addNewColumns: false
        )

        let docs = store.documents(in: col.id)
        #expect(docs.count == 1)
        let savedDoc = try #require(docs.first)
        let finalAmount = try store.shortcutsExtractDouble(fieldNamed: "Amount", on: savedDoc)

        do {
            #expect(finalAmount == 25.0)
        }
    }

    @Test("CURIO-043: shortcutsUpsertSpreadsheet over-stamps sync HLCs on untouched columns when updating a single field")
    @MainActor
    func curio043_shortcutsUpsertSpreadsheetOverStampsUntouchedFieldHLCs() throws {
        let tmpRoot = Self.makeTemporaryRoot(label: "CURIO043")
        defer { try? FileManager.default.removeItem(at: tmpRoot) }

        let store = try CurioVaultSessionStore(
            storageRootURL: tmpRoot,
            secretStore: EphemeralSecretStore()
        )
        defer { store.close() }

        let col = try store.createBlankCollection(name: "Studio Assets")
        _ = try store.shortcutsUpsertField(in: col.id, name: "Category", kind: .text)
        let notesField = try store.shortcutsUpsertField(in: col.id, name: "PeerNotes", kind: .text)

        let doc = try store.shortcutsCreateDocument(
            in: col.id,
            primaryTitle: "Mac Studio",
            namedFields: ["Category": "Workstation", "PeerNotes": "Keep peer edit intact"],
            isPinned: false
        )

        let hlcBefore = try store.database.fetchFieldHLCMap(for: doc.id)[notesField.id]
        #expect(hlcBefore != nil)

        // Update only `Category`; `PeerNotes` is omitted from the spreadsheet
        let partialCSV = "Short ID,Title,Category\n\(doc.shortID),Mac Studio,Compute Cluster"
        _ = try store.shortcutsUpsertSpreadsheet(
            data: Data(partialCSV.utf8),
            into: col.id,
            addNewColumns: false
        )

        let hlcAfter = try store.database.fetchFieldHLCMap(for: doc.id)[notesField.id]
        do {
            #expect(hlcAfter == hlcBefore)
        }
    }

    @Test("CURIO-044: Cross-collection Short ID collision in shortcutsUpsertSpreadsheet desynchronizes in-memory shortID from SQLite")
    @MainActor
    func curio044_crossCollectionShortIDCollisionDesynchronizesMemoryFromSQLite() throws {
        let tmpRoot = Self.makeTemporaryRoot(label: "CURIO044")
        defer { try? FileManager.default.removeItem(at: tmpRoot) }

        let store = try CurioVaultSessionStore(
            storageRootURL: tmpRoot,
            secretStore: EphemeralSecretStore()
        )
        defer { store.close() }

        let colA = try store.createBlankCollection(name: "Collection Alpha")
        let colB = try store.createBlankCollection(name: "Collection Beta")

        let docA = try store.shortcutsCreateDocument(
            in: colA.id,
            primaryTitle: "Alpha Record",
            namedFields: [:],
            isPinned: false
        )

        let collidingCSV = "Short ID,Title\n\(docA.shortID),Beta Colliding Record"
        _ = try store.shortcutsUpsertSpreadsheet(
            data: Data(collidingCSV.utf8),
            into: colB.id,
            addNewColumns: false
        )

        let inMemoryDocB = try #require(store.documents(in: colB.id).first)
        let inMemoryShortID = inMemoryDocB.shortID

        try store.reloadFromDatabase()
        let sqliteDocB = try #require(store.documentsByID[inMemoryDocB.id])

        do {
            #expect(inMemoryShortID != docA.shortID)
            #expect(inMemoryShortID == sqliteDocB.shortID)
        }
    }

    @Test("CURIO-045: Exporting and re-syncing unchanged spreadsheet via Shortcuts wipes .address GPS coordinates, label, and map override")
    @MainActor
    func curio045_shortcutsSpreadsheetRoundTripWipesUnchangedAddressCoordinatesAndLabel() throws {
        let tmpRoot = Self.makeTemporaryRoot(label: "CURIO045")
        defer { try? FileManager.default.removeItem(at: tmpRoot) }

        let store = try CurioVaultSessionStore(
            storageRootURL: tmpRoot,
            secretStore: EphemeralSecretStore()
        )
        defer { store.close() }

        let col = try store.createBlankCollection(name: "Saved Venues")
        let locField = try store.shortcutsUpsertField(in: col.id, name: "Location", kind: .address)
        let doc = try store.shortcutsCreateDocument(
            in: col.id,
            primaryTitle: "Visitor Center",
            namedFields: [:],
            isPinned: false
        )

        let richAddress = AddressFieldValue(
            address: "10600 N Tantau Ave, Cupertino, CA",
            label: "Visitor Center",
            latitude: 37.3349,
            longitude: -122.0090,
            mapDisplayOverride: .large
        )
        try store.updateDocumentValue(docID: doc.id, fieldID: locField.id, value: .address(richAddress))

        let exported = try store.shortcutsExportSpreadsheet(collectionID: col.id, format: .csvUTF8)
        _ = try store.shortcutsUpsertSpreadsheet(
            data: Data(exported.content.utf8),
            into: col.id,
            addNewColumns: false
        )

        let roundTrippedDoc = try #require(store.documentsByID[doc.id])
        let roundTrippedAddr = try #require(try store.shortcutsExtractAddress(fieldNamed: "Location", on: roundTrippedDoc))

        do {
            #expect(roundTrippedAddr.latitude == 37.3349)
            #expect(roundTrippedAddr.longitude == -122.0090)
            #expect(roundTrippedAddr.label == "Visitor Center")
            #expect(roundTrippedAddr.mapDisplayOverride == .large)
        }
    }

    @Test("CURIO-046: Formula neutralization bypasses (+inf, +0x1p4, fullwidth, CRLF) and stripFormulaEscapePrefix corrupts '= cells, '@ headers, and '@ links")
    @MainActor
    func curio046_formulaNeutralizationBypassAndEscapePrefixRoundTripCorruption() throws {
        let tmpRoot = Self.makeTemporaryRoot(label: "CURIO046")
        defer { try? FileManager.default.removeItem(at: tmpRoot) }

        let store = try CurioVaultSessionStore(
            storageRootURL: tmpRoot,
            secretStore: EphemeralSecretStore()
        )
        defer { store.close() }

        let authorsCol = try store.createBlankCollection(name: "Authors")
        let aliceDoc = try store.shortcutsCreateDocument(
            in: authorsCol.id,
            primaryTitle: "@alice",
            namedFields: [:],
            isPinned: false
        )

        let articlesCol = try store.createBlankCollection(name: "Articles")
        let authorRefField = try store.shortcutsUpsertField(
            in: articlesCol.id,
            name: "@Author",
            kind: .documentReference,
            targetCollectionID: authorsCol.id,
            createReciprocalInverse: false
        )
        let noteField = try store.shortcutsUpsertField(in: articlesCol.id, name: "Snippet", kind: .text)

        let article = try store.shortcutsCreateDocument(
            in: articlesCol.id,
            primaryTitle: "Spreadsheet Security",
            namedFields: ["@Author": aliceDoc.shortID, "Snippet": "=SUM(A1:A3)"],
            isPinned: false
        )
        #expect(article.values[authorRefField.id] == .documentRef(aliceDoc.id))

        let exported = try store.shortcutsExportSpreadsheet(collectionID: articlesCol.id, format: .csvUTF8)
        _ = try store.shortcutsUpsertSpreadsheet(
            data: Data(exported.content.utf8),
            into: articlesCol.id,
            addNewColumns: true
        )

        let refreshedArticle = try #require(store.documentsByID[article.id])
        let fieldNamesAfter = store.fields(for: articlesCol.id).map(\.name)

        do {
            #expect(CSVAndJSONCodec.neutralizeFormulaInjection("+inf").hasPrefix("'"))
            #expect(CSVAndJSONCodec.neutralizeFormulaInjection("+0x1p4").hasPrefix("'"))
            #expect(CSVAndJSONCodec.neutralizeFormulaInjection("＋1+1").hasPrefix("'"))
            #expect(CSVAndJSONCodec.neutralizeFormulaInjection("\r\n=CMD").hasPrefix("'"))
            #expect(!fieldNamesAfter.contains("'@Author"))
            #expect(refreshedArticle.values[authorRefField.id] == .documentRef(aliceDoc.id))
            #expect(refreshedArticle.values[noteField.id]?.stringValue == "=SUM(A1:A3)")
        }
    }

    @Test("CURIO-048: Shortcuts field parsing flips 'USD -45.00' negative currency to positive, parses ISO dates as numbers, and admits NaN")
    @MainActor
    func curio048_flexibleNumberParserFlipsNegativeCurrencyParsesDatesAndAdmitsNaN() throws {
        let tmpRoot = Self.makeTemporaryRoot(label: "CURIO048")
        defer { try? FileManager.default.removeItem(at: tmpRoot) }

        let store = try CurioVaultSessionStore(
            storageRootURL: tmpRoot,
            secretStore: EphemeralSecretStore()
        )
        defer { store.close() }

        let col = try store.createBlankCollection(name: "Ledger")
        _ = try store.shortcutsUpsertField(in: col.id, name: "Amount", kind: .currency, currencyCode: "USD")
        let scoreField = try store.shortcutsUpsertField(in: col.id, name: "Score", kind: .decimal)
        let codeField = try store.shortcutsUpsertField(in: col.id, name: "Metric", kind: .decimal)

        let doc = try store.shortcutsCreateDocument(
            in: col.id,
            primaryTitle: "Vendor Refund",
            namedFields: [
                "Amount": "USD -45.00",
                "Score": "NaN",
                "Metric": "2026-01-15"
            ],
            isPinned: false
        )

        let extractedAmount = try store.shortcutsExtractDouble(fieldNamed: "Amount", on: doc)
        let rawScore = doc.values[scoreField.id]
        let rawMetric = doc.values[codeField.id]

        do {
            #expect(extractedAmount == -45.0)
            #expect(rawScore == nil)
            #expect(rawMetric == nil)
        }
    }

    @Test("CURIO-049: Multi-document relationship (.documents) Shortcuts export and sync splits on commas and wipes links to comma-containing titles")
    @MainActor
    func curio049_multiDocumentLinkRoundTripSplitsOnCommaInTargetTitle() throws {
        let tmpRoot = Self.makeTemporaryRoot(label: "CURIO049")
        defer { try? FileManager.default.removeItem(at: tmpRoot) }

        let store = try CurioVaultSessionStore(
            storageRootURL: tmpRoot,
            secretStore: EphemeralSecretStore()
        )
        defer { store.close() }

        let placesCol = try store.createBlankCollection(name: "Places")
        let parisDoc = try store.shortcutsCreateDocument(
            in: placesCol.id,
            primaryTitle: "Paris, France",
            namedFields: [:],
            isPinned: false
        )

        let tripsCol = try store.createBlankCollection(name: "Trips")
        _ = try store.shortcutsUpsertField(
            in: tripsCol.id,
            name: "Destinations",
            kind: .documents,
            targetCollectionID: placesCol.id,
            createReciprocalInverse: false
        )
        let tripDoc = try store.shortcutsCreateDocument(
            in: tripsCol.id,
            primaryTitle: "Spring Itinerary",
            namedFields: ["Destinations": parisDoc.shortID],
            isPinned: false
        )
        #expect(try store.shortcutsExtractLinkedDocuments(fieldNamed: "Destinations", on: tripDoc).map(\.id) == [parisDoc.id])

        let exported = try store.shortcutsExportSpreadsheet(collectionID: tripsCol.id, format: .tsv)
        _ = try store.shortcutsUpsertSpreadsheet(
            data: Data(exported.content.utf8),
            into: tripsCol.id,
            addNewColumns: false
        )

        let updatedTrip = try #require(store.documentsByID[tripDoc.id])
        let linkedAfter = try store.shortcutsExtractLinkedDocuments(fieldNamed: "Destinations", on: updatedTrip)

        do {
            #expect(linkedAfter.map(\.id) == [parisDoc.id])
        }
    }

    @Test("CURIO-050: UTF-16 BOM spreadsheet sync, Windows-1252 Euro bytes, and semicolon CSV imports are corrupted")
    @MainActor
    func curio050_utf16BomCp1252EuroAndSemicolonCsvDecodingBugs() throws {
        let tmpRoot = Self.makeTemporaryRoot(label: "CURIO050")
        defer { try? FileManager.default.removeItem(at: tmpRoot) }

        let store = try CurioVaultSessionStore(
            storageRootURL: tmpRoot,
            secretStore: EphemeralSecretStore()
        )
        defer { store.close() }

        let col = try store.createBlankCollection(name: "Cafe Menu")
        _ = try store.shortcutsUpsertField(in: col.id, name: "Origin", kind: .text)

        // 1. Excel UTF-16 LE "Unicode Text" TSV with FF FE BOM
        var utf16LE = Data([0xFF, 0xFE])
        utf16LE.append(try #require("Title\tOrigin\nEspresso\tEthiopia".data(using: .utf16LittleEndian)))
        _ = try store.shortcutsUpsertSpreadsheet(data: utf16LE, into: col.id, addNewColumns: false)
        let titles = store.documents(in: col.id).map { $0.primaryTitle(fields: store.fields(for: col.id)) }

        // 2. European semicolon-delimited CSV
        let semicolonCSV = Data("Title;Price\nCortado;3,50 EUR\n".utf8)
        let importedSemicolon = try CSVAndJSONCodec.importCSVAsNewCollection(data: semicolonCSV, suggestedName: "Euro Cafe")

        do {
            #expect(titles.contains("Espresso"))
            #expect(importedSemicolon.fields.map(\.name) == ["Title", "Price"])
        }
    }

    @Test("CURIO-051: Two-digit year date '5/15/26' in Shortcuts document creation parses as 0026 CE instead of 2026")
    @MainActor
    func curio051_twoDigitYearDateParsesAsYear0026CE() throws {
        let tmpRoot = Self.makeTemporaryRoot(label: "CURIO051")
        defer { try? FileManager.default.removeItem(at: tmpRoot) }

        let store = try CurioVaultSessionStore(
            storageRootURL: tmpRoot,
            secretStore: EphemeralSecretStore()
        )
        defer { store.close() }

        let col = try store.createBlankCollection(name: "Deadlines")
        _ = try store.shortcutsUpsertField(in: col.id, name: "Due Date", kind: .date)

        let doc = try store.shortcutsCreateDocument(
            in: col.id,
            primaryTitle: "Tax Estimate",
            namedFields: ["Due Date": "5/15/26"],
            isPinned: false
        )

        let extractedDate = try #require(try store.shortcutsExtractDate(fieldNamed: "Due Date", on: doc))
        let year = Calendar(identifier: .gregorian).component(.year, from: extractedDate)

        do {
            #expect(year == 2026)
        }
    }

    @Test("CURIO-052: Key-value parsers break on URL query '=', dictionary update rejects JSON array envelopes, and nested address objects stringify to NextSTEP plists")
    @MainActor
    func curio052_keyValueQueryEqualsJsonArrayEnvelopeAndNestedAddressPlistCorruption() throws {
        let tmpRoot = Self.makeTemporaryRoot(label: "CURIO052")
        defer { try? FileManager.default.removeItem(at: tmpRoot) }

        let store = try CurioVaultSessionStore(
            storageRootURL: tmpRoot,
            secretStore: EphemeralSecretStore()
        )
        defer { store.close() }

        // 1. `Key: https://example.com/watch?v=abc` splits on `=` inside query string instead of earliest `:` delimiter
        let rawKVLine = "Website: https://youtube.com/watch?v=abc123"
        let parsedAssignments = SpreadsheetBridgeCodec.parseKeyValueAssignments(rawKVLine)
        let parsedClipboard = QuickRecipeEngine.parseKeyValueOrDelimitedClipboard(rawKVLine)

        do {
            #expect(parsedAssignments["Website"] == "https://youtube.com/watch?v=abc123")
            #expect(parsedClipboard.records.first?["Website"] == "https://youtube.com/watch?v=abc123")
        }

        let col = try store.createBlankCollection(name: "Studios")
        _ = try store.shortcutsUpsertField(in: col.id, name: "Website", kind: .url)
        let locField = try store.shortcutsUpsertField(in: col.id, name: "Location", kind: .address)

        let sourceDoc = try store.shortcutsCreateDocument(
            in: col.id,
            primaryTitle: "Abbey Road",
            namedFields: ["Website": "https://abbeyroad.com"],
            isPinned: true
        )
        let targetDoc = try store.shortcutsCreateDocument(
            in: col.id,
            primaryTitle: "Target Studio",
            namedFields: [:],
            isPinned: false
        )

        // 2. Piping `encodeJSONRecordsData` (from `Get Field Text or Document JSON`) into `shortcutsUpdateDocumentWithDictionaryJSON`
        let exportedEnvelopeData = SpreadsheetBridgeCodec.encodeJSONRecordsData(
            collection: col,
            fields: store.fields(for: col.id),
            documents: [sourceDoc],
            context: store.formulaContext
        )

        do {
            let updatedFromEnvelope = try store.shortcutsUpdateDocumentWithDictionaryJSON(
                docID: targetDoc.id,
                jsonData: exportedEnvelopeData
            )
            #expect(updatedFromEnvelope.isFavorite == true)
        }

        // 3. Nested `.address` JSON object stringifies via NSDictionary.description into NextSTEP plist text
        let nestedAddressPayload: [String: Any] = [
            "Location": [
                "address": "1 Infinite Loop, Cupertino, CA",
                "latitude": 37.3318,
                "longitude": -122.0312
            ]
        ]
        let nestedData = try JSONSerialization.data(withJSONObject: nestedAddressPayload)
        let updatedWithNestedAddr = try store.shortcutsUpdateDocumentWithDictionaryJSON(
            docID: targetDoc.id,
            jsonData: nestedData
        )
        let parsedAddr = AddressFieldValue.from(updatedWithNestedAddr.values[locField.id])

        do {
            #expect(!parsedAddr.address.contains("address ="))
            #expect(parsedAddr.latitude == 37.3318)
        }
    }
}
