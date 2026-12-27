import AppIntents
import AppKit
import CoreGraphics
@testable import Curio
@testable import CurioCore
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers

@Suite("Audit Apple Shortcuts App-Layer Critical & High Bug Regressions", .serialized)
@MainActor
struct AuditAppleShortcutsAppBugTests {

    @MainActor
    private final class MockBiometricHostDelegate: CurioPlatformHostDelegate {
        var biometricsResult: Bool
        var canInsertDocumentsResult: Bool
        private(set) var biometricPromptCount: Int = 0

        init(biometricsResult: Bool = true, canInsertDocumentsResult: Bool = true) {
            self.biometricsResult = biometricsResult
            self.canInsertDocumentsResult = canInsertDocumentsResult
        }

        func vaultSessionRequestAuthenticateBiometrics(reason: String) async -> Bool {
            biometricPromptCount += 1
            return biometricsResult
        }

        func vaultSessionCanInsertDocuments(currentCountInCollection: Int, adding: Int) -> Bool {
            if canInsertDocumentsResult { return true }
            return (currentCountInCollection + adding) <= CurioProStore.freeDocumentCapPerCollection
        }
    }

    private static func makeTempWorkspace(
        biometricsResult: Bool = true,
        proUnlockedOverride: Bool? = true
    ) throws -> (url: URL, secrets: InMemorySecretStore, store: WorkspaceStore, delegate: MockBiometricHostDelegate) {
        let rootURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-audit-shortcuts-app-\(UUID().uuidString)", isDirectory: true)
        let secrets = InMemorySecretStore()
        let proStore = CurioProStore(
            channel: .appStore,
            secretStore: secrets,
            testingOverrideUnlocked: proUnlockedOverride
        )
        let store = try WorkspaceStore(
            storageRootURL: rootURL,
            secretStore: secrets,
            proStore: proStore
        )
        let delegate = MockBiometricHostDelegate(
            biometricsResult: biometricsResult,
            canInsertDocumentsResult: proStore.isProUnlocked
        )
        store.coreStore.hostDelegate = delegate
        CurioAppEnvironment.shared.setTestingStoreOverride(store)
        return (rootURL, secrets, store, delegate)
    }

    private static func make12x12PNGData() throws -> Data {
        var pixels = [UInt8](repeating: 180, count: 12 * 12 * 4)
        for idx in stride(from: 3, to: pixels.count, by: 4) {
            pixels[idx] = 255
        }
        let cs = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        let info = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        let ctx = try #require(
            CGContext(
                data: &pixels,
                width: 12,
                height: 12,
                bitsPerComponent: 8,
                bytesPerRow: 12 * 4,
                space: cs,
                bitmapInfo: info
            )
        )
        let cg = try #require(ctx.makeImage())
        let out = NSMutableData()
        let dest = try #require(CGImageDestinationCreateWithData(out, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(dest, cg, nil)
        #expect(CGImageDestinationFinalize(dest))
        return out as Data
    }

    // MARK: - CURIO-009: Blind Aliases & Pre-Auth Locked `.requireBiometrics` Collection Name Probing

    @Test("CURIO-009: CurioCollectionEntity, CurioCollectionEntityQuery, CurioFindCollectionsIntent, and lockedPlaceholder leak locked requireBiometrics titles before auth")
    func curio009_preAuthNameProbingAndEntityRedactionBypass() async throws {
        let prevAllow = CurioPrivacyPolicy.shared.allowAppleShortcutsAccess
        let prevBlind = CurioPrivacyPolicy.shared.useBlindShortcutAliases
        defer {
            CurioPrivacyPolicy.shared.allowAppleShortcutsAccess = prevAllow
            CurioPrivacyPolicy.shared.useBlindShortcutAliases = prevBlind
            CurioAppEnvironment.shared.setTestingStoreOverride(nil)
        }
        CurioPrivacyPolicy.shared.allowAppleShortcutsAccess = true
        CurioPrivacyPolicy.shared.useBlindShortcutAliases = true

        let (rootURL, _, store, delegate) = try Self.makeTempWorkspace(biometricsResult: false)
        defer {
            store.close()
            try? FileManager.default.removeItem(at: rootURL)
        }

        let taxCol = try store.coreStore.createBlankCollection(
            name: "Tax Audit 2026",
            subtitle: "Confidential IRS Schedule C",
            isLocked: true,
            shortcutsPolicy: .requireBiometrics
        )
        let taxDoc = try store.coreStore.shortcutsCreateDocument(
            in: taxCol.id,
            primaryTitle: "Schedule C Worksheet",
            namedFields: [:],
            isPinned: false
        )

        store.lockAllProtectedCollections()
        #expect(store.shortcutsIsCollectionUnlocked(taxCol) == false)

        // 1. `CurioCollectionEntity.from` emits raw `col.name` instead of `col.shortcutsAliasCode` while locked
        let colEntity = CurioCollectionEntity.from(collection: taxCol, in: store)

        // 2. `CurioCollectionEntityQuery.entities(matching:)` matches plaintext `col.name` without Touch ID
        let queryMatches = try await CurioCollectionEntityQuery().entities(matching: "Tax Audit")

        // 3. `CurioFindCollectionsIntent` matches plaintext `col.name` and `col.subtitle` without Touch ID
        let findMatches = try await CurioFindCollectionsIntent(query: "Tax Audit").perform().value ?? []

        // 4. `CurioDocumentEntityQuery.entities(for:)` (`lockedPlaceholder`) leaks `collectionName = "Tax Audit 2026"`
        let placeholderDocs = try await CurioDocumentEntityQuery().entities(for: [taxDoc.id])

        #expect(delegate.biometricPromptCount == 0)

        do {
            #expect(colEntity.name == taxCol.shortcutsAliasCode)
            #expect(queryMatches.isEmpty)
            #expect(findMatches.isEmpty)
            #expect(placeholderDocs.first?.collectionName == taxCol.shortcutsAliasCode)
        }
    }

    // MARK: - CURIO-029: Out-of-Process CurioLockVaultsIntent & Control Center Policy / Cold-Launch Routing

    @Test("CURIO-029: CurioControlQuickAddIntent bypasses allowAppleShortcutsAccess and disabled policy and drops cold-launch routing")
    func curio029_controlIntentsBypassShortcutsPolicyAndDropColdLaunchActions() async throws {
        let prevAllow = CurioPrivacyPolicy.shared.allowAppleShortcutsAccess
        let prevOpenNew = CurioWidgetActionRouter.shared.onOpenNewDocument
        let prevLockHook = CurioWidgetActionRouter.shared.onLockProtectedVaults
        defer {
            CurioPrivacyPolicy.shared.allowAppleShortcutsAccess = prevAllow
            CurioWidgetActionRouter.shared.onOpenNewDocument = prevOpenNew
            CurioWidgetActionRouter.shared.onLockProtectedVaults = prevLockHook
            CurioAppEnvironment.shared.setTestingStoreOverride(nil)
        }

        let (rootURL, _, store, _) = try Self.makeTempWorkspace(biometricsResult: true)
        defer {
            store.close()
            try? FileManager.default.removeItem(at: rootURL)
        }

        let hiddenCol = try store.coreStore.createBlankCollection(
            name: "Hidden Medical Notes",
            shortcutsPolicy: .disabled
        )

        var routedCollectionIDs: [UUID?] = []
        CurioWidgetActionRouter.shared.onOpenNewDocument = { targetID in
            routedCollectionIDs.append(targetID)
        }

        // Disable Apple Shortcuts globally and invoke Control Center Quick Add targeting a `.disabled` collection
        CurioPrivacyPolicy.shared.allowAppleShortcutsAccess = false
        CurioPrivacyPolicy.shared.clearShortcutsActivityLog()

        _ = try await CurioControlQuickAddIntent(collectionIDString: hiddenCol.id.uuidString).perform()

        do {
            #expect(routedCollectionIDs.isEmpty)
        }

        // Simulate cold-launch before UI attaches `CurioWidgetActionRouter.shared.onOpenNewDocument`
        CurioPrivacyPolicy.shared.allowAppleShortcutsAccess = true
        CurioWidgetActionRouter.shared.onOpenNewDocument = nil
        var lateAttachedReceived: [UUID?] = []

        let allowedCol = try store.coreStore.createBlankCollection(name: "Inbox", shortcutsPolicy: .allowed)
        _ = try await CurioControlQuickAddIntent(collectionIDString: allowedCol.id.uuidString).perform()
        CurioWidgetActionRouter.shared.onOpenNewDocument = { lateAttachedReceived.append($0) }

        do {
            #expect(lateAttachedReceived == [allowedCol.id])
        }
    }

    // MARK: - CURIO-034: 13 Read & Typed-Value AppIntents Capture Pre-Unlock Shell DocumentRecord

    @Test("CURIO-034: All 13 read and typed-value AppIntents return empty or nil after biometric unlock succeeds because they read pre-unlock shell DocumentRecord")
    func curio034_thirteenGetterIntentsCaptureStalePreUnlockShellDocument() async throws {
        let prevAllow = CurioPrivacyPolicy.shared.allowAppleShortcutsAccess
        let prevBlind = CurioPrivacyPolicy.shared.useBlindShortcutAliases
        defer {
            CurioPrivacyPolicy.shared.allowAppleShortcutsAccess = prevAllow
            CurioPrivacyPolicy.shared.useBlindShortcutAliases = prevBlind
            CurioAppEnvironment.shared.setTestingStoreOverride(nil)
        }
        CurioPrivacyPolicy.shared.allowAppleShortcutsAccess = true
        CurioPrivacyPolicy.shared.useBlindShortcutAliases = false

        let (rootURL, _, store, _) = try Self.makeTempWorkspace(biometricsResult: true)
        defer {
            store.close()
            try? FileManager.default.removeItem(at: rootURL)
        }

        let targetCol = try store.coreStore.createBlankCollection(name: "Vendors", shortcutsPolicy: .allowed)
        let vendorDoc = try store.coreStore.shortcutsCreateDocument(
            in: targetCol.id,
            primaryTitle: "Acme Cloud",
            namedFields: [:],
            isPinned: false
        )

        let bioCol = try store.coreStore.createBlankCollection(
            name: "Protected Contracts",
            isLocked: true,
            shortcutsPolicy: .requireBiometrics
        )
        _ = try store.coreStore.shortcutsUpsertField(in: bioCol.id, name: "Amount", kind: .decimal)
        _ = try store.coreStore.shortcutsUpsertField(in: bioCol.id, name: "Seats", kind: .integer)
        _ = try store.coreStore.shortcutsUpsertField(in: bioCol.id, name: "Active", kind: .checkbox)
        _ = try store.coreStore.shortcutsUpsertField(in: bioCol.id, name: "SignedOn", kind: .date)
        _ = try store.coreStore.shortcutsUpsertField(in: bioCol.id, name: "Duration", kind: .timeInterval)
        _ = try store.coreStore.shortcutsUpsertField(in: bioCol.id, name: "Tags", kind: .multiSelect, optionsOrSharedList: "Enterprise, Annual")
        let addrField = try store.coreStore.shortcutsUpsertField(in: bioCol.id, name: "HQ", kind: .address)
        _ = try store.coreStore.shortcutsUpsertField(in: bioCol.id, name: "Cover", kind: .image)
        _ = try store.coreStore.shortcutsUpsertField(
            in: bioCol.id,
            name: "PrimaryVendor",
            kind: .documentReference,
            targetCollectionID: targetCol.id,
            createReciprocalInverse: false
        )
        _ = try store.coreStore.shortcutsUpsertField(
            in: bioCol.id,
            name: "AllVendors",
            kind: .documents,
            targetCollectionID: targetCol.id,
            createReciprocalInverse: false
        )

        let contractDoc = try store.coreStore.shortcutsCreateDocument(
            in: bioCol.id,
            primaryTitle: "Enterprise Agreement",
            namedFields: [
                "Amount": "49.99",
                "Seats": "12",
                "Active": "true",
                "SignedOn": "2026-11-15",
                "Duration": "01:00:00",
                "Tags": "Enterprise, Annual",
                "PrimaryVendor": vendorDoc.shortID,
                "AllVendors": vendorDoc.shortID
            ],
            isPinned: true
        )
        try store.coreStore.updateDocumentValue(
            docID: contractDoc.id,
            fieldID: addrField.id,
            value: .address(AddressFieldValue(address: "One Infinite Loop", label: "HQ", latitude: 37.3318, longitude: -122.0312))
        )
        let png = try Self.make12x12PNGData()
        _ = try store.coreStore.shortcutsAttachImageToDocument(
            docID: contractDoc.id,
            fieldName: "Cover",
            imageData: png,
            filename: "contract.png"
        )

        let docParamEntity = CurioDocumentEntity(
            id: contractDoc.id,
            title: "Locked Document",
            shortID: contractDoc.shortID,
            collectionName: bioCol.shortcutsAliasCode,
            isPinned: false,
            summaryText: "",
            fieldsJSON: "{}"
        )

        // 1. CurioGetDocumentByIDIntent
        store.lockAllProtectedCollections()
        let byID: CurioDocumentEntity? = (try await CurioGetDocumentByIDIntent(documentID: contractDoc.shortID).perform().value).flatMap { $0 }

        // 2. CurioGetDocumentsByIDsIntent
        store.lockAllProtectedCollections()
        let byIDsIntent = CurioGetDocumentsByIDsIntent()
        byIDsIntent.documentIDs = [contractDoc.shortID]
        let byIDs: [CurioDocumentEntity] = try await byIDsIntent.perform().value ?? []

        // 3. CurioGetDocumentValueIntent
        store.lockAllProtectedCollections()
        let rawTextVal: String = try await CurioGetDocumentValueIntent(document: docParamEntity, fieldName: "Amount").perform().value ?? ""

        // 4. CurioGetDecimalValueIntent
        store.lockAllProtectedCollections()
        let decIntent = CurioGetDecimalValueIntent()
        decIntent.document = docParamEntity
        decIntent.fieldName = "Amount"
        let decVal: Double? = (try await decIntent.perform().value).flatMap { $0 }

        // 5. CurioGetIntegerValueIntent
        store.lockAllProtectedCollections()
        let intIntent = CurioGetIntegerValueIntent()
        intIntent.document = docParamEntity
        intIntent.fieldName = "Seats"
        let intVal: Int? = (try await intIntent.perform().value).flatMap { $0 }

        // 6. CurioGetBooleanValueIntent
        store.lockAllProtectedCollections()
        let boolIntent = CurioGetBooleanValueIntent()
        boolIntent.document = docParamEntity
        boolIntent.fieldName = "Active"
        let boolVal: Bool = try await boolIntent.perform().value ?? false

        // 7. CurioGetDateValueIntent
        store.lockAllProtectedCollections()
        let dateIntent = CurioGetDateValueIntent()
        dateIntent.document = docParamEntity
        dateIntent.fieldName = "SignedOn"
        let dateVal: Date? = (try await dateIntent.perform().value).flatMap { $0 }

        // 8. CurioGetTimeValueIntent
        store.lockAllProtectedCollections()
        let timeIntent = CurioGetTimeValueIntent()
        timeIntent.document = docParamEntity
        timeIntent.fieldName = "Duration"
        timeIntent.unit = .seconds
        let timeVal: Double? = (try await timeIntent.perform().value).flatMap { $0 }

        // 9. CurioGetLinkedDocumentValueIntent
        store.lockAllProtectedCollections()
        let linkOneIntent = CurioGetLinkedDocumentValueIntent()
        linkOneIntent.document = docParamEntity
        linkOneIntent.fieldName = "PrimaryVendor"
        let linkOneVal: CurioDocumentEntity? = (try await linkOneIntent.perform().value).flatMap { $0 }

        // 10. CurioGetLinkedDocumentsValueIntent
        store.lockAllProtectedCollections()
        let linkManyIntent = CurioGetLinkedDocumentsValueIntent()
        linkManyIntent.document = docParamEntity
        linkManyIntent.fieldName = "AllVendors"
        let linkManyVal: [CurioDocumentEntity] = try await linkManyIntent.perform().value ?? []

        // 11. CurioGetGroupValuesIntent
        store.lockAllProtectedCollections()
        let groupIntent = CurioGetGroupValuesIntent()
        groupIntent.document = docParamEntity
        groupIntent.fieldName = "Tags"
        let groupVal: [String] = try await groupIntent.perform().value ?? []

        // 12. CurioGetImageOrFileValueIntent
        store.lockAllProtectedCollections()
        let imgIntent = CurioGetImageOrFileValueIntent()
        imgIntent.document = docParamEntity
        imgIntent.fieldName = "Cover"
        let imgVal: IntentFile? = (try await imgIntent.perform().value).flatMap { $0 }

        // 13. CurioGetLocationValueIntent
        store.lockAllProtectedCollections()
        let locIntent = CurioGetLocationValueIntent()
        locIntent.document = docParamEntity
        locIntent.fieldName = "HQ"
        let locVal: CurioLocationEntity? = (try await locIntent.perform().value).flatMap { $0 }

        do {
            #expect(byID?.title == "Enterprise Agreement")
            #expect(byIDs.first?.title == "Enterprise Agreement")
            #expect(rawTextVal.contains("49.99"))
            #expect(decVal == 49.99)
            #expect(intVal == 12)
            #expect(boolVal == true)
            #expect(dateVal != nil)
            #expect(timeVal == 3600.0)
            #expect(linkOneVal?.id == vendorDoc.id)
            #expect(linkManyVal.map(\.id) == [vendorDoc.id])
            #expect(groupVal == ["Enterprise", "Annual"])
            #expect(imgVal != nil)
            #expect(locVal?.latitude == 37.3318)
            if let locID = locVal?.id {
                let idParts = locID.components(separatedBy: "::")
                #expect(idParts.count == 2)
                #expect(UUID(uuidString: idParts.last ?? "") != nil)
            }
        }
    }

    // MARK: - CURIO-035: Secret Enumeration in Field Entities & Secret Group Stripping Gaps

    @Test("CURIO-035: stripSecretFieldAssignments misses secret-group and field-UUID keys while CurioGetCollectionFieldsIntent enumerates .secret fields")
    func curio035_secretFieldEnumerationAndAssignmentStrippingGaps() async throws {
        let prevAllow = CurioPrivacyPolicy.shared.allowAppleShortcutsAccess
        defer {
            CurioPrivacyPolicy.shared.allowAppleShortcutsAccess = prevAllow
            CurioAppEnvironment.shared.setTestingStoreOverride(nil)
        }
        CurioPrivacyPolicy.shared.allowAppleShortcutsAccess = true

        let (rootURL, _, store, _) = try Self.makeTempWorkspace(biometricsResult: true)
        defer {
            store.close()
            try? FileManager.default.removeItem(at: rootURL)
        }

        let col = try store.coreStore.createCollectionFromTemplate(BuiltInTemplates.smartHomeMatterTemplate)
        let pairingField = try #require(store.coreStore.fields(for: col.id).first(where: { $0.kind == .secret }))
        let secretGroupField = FieldDefinition(
            collectionID: col.id,
            name: "Recovery Slots",
            kind: .group,
            sortOrder: 50,
            configuration: FieldConfiguration(groupItemKind: .secret)
        )
        try store.coreStore.saveField(secretGroupField)

        let rawAssignments: [String: String] = [
            pairingField.name: "by-name-secret",
            pairingField.id.uuidString: "by-uuid-secret",
            secretGroupField.name: "by-secret-group"
        ]
        let stripped = stripSecretFieldAssignments(rawAssignments, fields: store.coreStore.fields(for: col.id))

        let colEntity = CurioCollectionEntity.from(collection: col, in: store)
        let listedFields = try await CurioGetCollectionFieldsIntent(collection: colEntity).perform().value ?? []
        let queriedFields = try await CurioFieldEntityQuery().entities(matching: "Pairing")

        do {
            #expect(stripped[pairingField.id.uuidString] == nil)
            #expect(stripped[secretGroupField.name] == nil)
            #expect(!listedFields.contains(where: { $0.id == pairingField.id }))
            #expect(!queriedFields.contains(where: { $0.id == pairingField.id }))
        }
    }

    // MARK: - CURIO-036 & CURIO-037: Cross-Collection Authorization & Unscoped `.requireBiometrics` Queries

    @Test("CURIO-036 & CURIO-037: CurioUpsertCollectionFieldIntent skips targetCollection auth and unscoped View/Field queries bypass requireBiometrics")
    func curio036_037_targetCollectionReciprocalBypassAndUnscopedBiometricQueryLeak() async throws {
        let prevAllow = CurioPrivacyPolicy.shared.allowAppleShortcutsAccess
        defer {
            CurioPrivacyPolicy.shared.allowAppleShortcutsAccess = prevAllow
            CurioAppEnvironment.shared.setTestingStoreOverride(nil)
        }
        CurioPrivacyPolicy.shared.allowAppleShortcutsAccess = true

        let (rootURL, _, store, delegate) = try Self.makeTempWorkspace(biometricsResult: false)
        defer {
            store.close()
            try? FileManager.default.removeItem(at: rootURL)
        }

        let bioTargetCol = try store.coreStore.createBlankCollection(
            name: "Confidential Payroll",
            isLocked: false,
            shortcutsPolicy: .requireBiometrics
        )
        _ = try store.coreStore.shortcutsUpsertField(
            in: bioTargetCol.id,
            name: "BonusFormula",
            kind: .formula,
            formulaExpression: "{Salary} * 0.25"
        )
        let gatedView = SavedViewDefinition(collectionID: bioTargetCol.id, name: "Top Bonus Tier", layout: .table)
        try store.coreStore.saveSavedView(gatedView)

        let openCol = try store.coreStore.createBlankCollection(name: "Public Directory", shortcutsPolicy: .allowed)

        // 1. `CurioUpsertCollectionFieldIntent` injects reciprocal field into `.requireBiometrics` target even when biometrics are rejected (`biometricsResult = false`)
        let upsertFieldIntent = CurioUpsertCollectionFieldIntent()
        upsertFieldIntent.collection = CurioCollectionEntity.from(collection: openCol, in: store)
        upsertFieldIntent.fieldName = "PayrollRef"
        upsertFieldIntent.fieldType = .documentReference
        upsertFieldIntent.targetCollection = CurioCollectionEntity.from(collection: bioTargetCol, in: store)
        upsertFieldIntent.createReciprocalInverse = true
        upsertFieldIntent.showInTable = true
        upsertFieldIntent.isSubtitle = false
        _ = try await upsertFieldIntent.perform()

        // 2. Unscoped `CurioFindViewsIntent(collection: nil)` and `CurioFieldEntityQuery` leak `.requireBiometrics` views & formula expressions with 0 biometric prompts
        let leakedViews = try await CurioFindViewsIntent(query: "", collection: nil).perform().value ?? []
        let leakedFields = try await CurioFieldEntityQuery().entities(matching: "BonusFormula")

        #expect(delegate.biometricPromptCount == 0)

        do {
            #expect(!store.coreStore.fields(for: bioTargetCol.id).contains(where: { $0.kind == .inverseRelationship }))
            #expect(!leakedViews.contains(where: { $0.id == gatedView.id }))
            #expect(leakedFields.isEmpty)
        }
    }

    // MARK: - CURIO-038: Shared List AppIntents Bypass Lock/Policy & Omit Read Audit Log

    @Test("CURIO-038: Shared List EntityQueries and AppIntents bypass locked disabled collections and CurioGetListItemsIntent omits audit logging")
    func curio038_sharedListIntentsBypassPolicyAndOmitReadAuditLog() async throws {
        let prevAllow = CurioPrivacyPolicy.shared.allowAppleShortcutsAccess
        defer {
            CurioPrivacyPolicy.shared.allowAppleShortcutsAccess = prevAllow
            CurioAppEnvironment.shared.setTestingStoreOverride(nil)
        }
        CurioPrivacyPolicy.shared.allowAppleShortcutsAccess = true

        let (rootURL, _, store, _) = try Self.makeTempWorkspace(biometricsResult: false)
        defer {
            store.close()
            try? FileManager.default.removeItem(at: rootURL)
        }

        let secretList = try store.coreStore.shortcutsCreateList(
            name: "NDA Counterparties",
            initialItems: ["Project Mercury", "Project Gemini"]
        )
        let lockedDisabledCol = try store.coreStore.createBlankCollection(
            name: "Board Deals",
            isLocked: true,
            shortcutsPolicy: .disabled
        )
        try store.coreStore.saveField(
            FieldDefinition(
                collectionID: lockedDisabledCol.id,
                name: "Counterparty",
                kind: .select,
                sortOrder: 1,
                configuration: FieldConfiguration(sharedPicklistID: secretList.id)
            )
        )
        store.lockAllProtectedCollections()

        let foundLists = try await CurioFindListsIntent(query: "NDA").perform().value ?? []
        let listEntity = CurioListEntity(picklist: secretList)

        CurioPrivacyPolicy.shared.clearShortcutsActivityLog()
        let readItems = try await CurioGetListItemsIntent(list: listEntity).perform().value ?? []
        let auditEntriesAfterGet = CurioPrivacyPolicy.shared.shortcutsActivityLog

        do {
            #expect(foundLists.isEmpty)
            #expect(readItems.isEmpty)
            #expect(!auditEntriesAfterGet.isEmpty)
        }
    }

    // MARK: - CURIO-039: Cold-Launch CurioProStore Entitlement Race

    @Test("CURIO-039: CurioProStore starts with hasPurchasedStoreKitPro == false without Keychain entitlement cache on cold launch")
    func curio039_coldLaunchProStoreLacksCachedEntitlementAndBlocks101stShortcutInsert() async throws {
        let prevAllow = CurioPrivacyPolicy.shared.allowAppleShortcutsAccess
        defer {
            CurioPrivacyPolicy.shared.allowAppleShortcutsAccess = prevAllow
            CurioAppEnvironment.shared.setTestingStoreOverride(nil)
        }
        CurioPrivacyPolicy.shared.allowAppleShortcutsAccess = true

        // `proUnlockedOverride: nil` mirrors production cold launch before async StoreKit 2 `checkCurrentEntitlements()` completes
        let (rootURL, _, store, _) = try Self.makeTempWorkspace(biometricsResult: true, proUnlockedOverride: nil)
        defer {
            store.close()
            try? FileManager.default.removeItem(at: rootURL)
        }

        #expect(store.proStore.hasPurchasedStoreKitPro == false)
        #expect(store.proStore.isProUnlocked == false)

        let col = try store.coreStore.createBlankCollection(name: "Receipts", shortcutsPolicy: .allowed)
        var csv = ["Title"]
        for idx in 1...100 {
            csv.append("Receipt \(idx)")
        }
        _ = try store.coreStore.upsertSpreadsheetData(Data(csv.joined(separator: "\n").utf8), into: col.id, addNewColumns: false)
        #expect(store.totalDocumentCount(in: col.id) == 100)

        let colEntity = CurioCollectionEntity.from(collection: col, in: store)
        await #expect(throws: (any Error).self) {
            _ = try await CurioAddDocumentIntent(
                collection: colEntity,
                title: "Paid Pro Cold-Launch Item 101"
            ).perform()
        }
    }

    // MARK: - CURIO-040: CurioCalculateSummaryIntent Non-Existent Field & `.percentTrue` Checkbox Bugs

    @Test("CURIO-040: CurioCalculateSummaryIntent returns document count for non-existent fields, ignores .checkbox on percentTrue, and skips .count in overview")
    func curio040_calculateSummaryIntentSilentCountFallbackAndPercentTrueBug() async throws {
        let prevAllow = CurioPrivacyPolicy.shared.allowAppleShortcutsAccess
        defer {
            CurioPrivacyPolicy.shared.allowAppleShortcutsAccess = prevAllow
            CurioAppEnvironment.shared.setTestingStoreOverride(nil)
        }
        CurioPrivacyPolicy.shared.allowAppleShortcutsAccess = true

        let (rootURL, _, store, _) = try Self.makeTempWorkspace(biometricsResult: true)
        defer {
            store.close()
            try? FileManager.default.removeItem(at: rootURL)
        }

        var expensesCol = try store.coreStore.createBlankCollection(name: "Expenses", shortcutsPolicy: .allowed)
        let amountField = try store.coreStore.shortcutsUpsertField(in: expensesCol.id, name: "Amount", kind: .currency, currencyCode: "USD")
        _ = try store.coreStore.shortcutsUpsertField(in: expensesCol.id, name: "TaxDeductible", kind: .checkbox)

        expensesCol.summaryEntries = [
            CollectionSummaryEntry(title: "Total Items", fieldID: nil, function: .count),
            CollectionSummaryEntry(title: "Total Spend", fieldID: amountField.id, function: .sum)
        ]
        try store.coreStore.updateCollection(expensesCol)

        for idx in 1...5 {
            _ = try store.coreStore.shortcutsCreateDocument(
                in: expensesCol.id,
                primaryTitle: "Expense \(idx)",
                namedFields: [
                    "Amount": "50.00",
                    "TaxDeductible": idx <= 4 ? "true" : "false"
                ],
                isPinned: false
            )
        }

        let colEntity = CurioCollectionEntity.from(collection: expensesCol, in: store)

        // 1. Non-existent `fieldName = "Price"` silently returns `"5"` instead of throwing `fieldNotFound("Price")`
        do {
            await #expect(throws: CurioShortcutsActionError.fieldNotFound("Price")) {
                _ = try await CurioCalculateSummaryIntent(
                    collection: colEntity,
                    metric: .sum,
                    fieldName: "Price"
                ).perform()
            }
        }

        // 2. `metric = .percentTrue` with blank `fieldName` picks `.currency` (`Amount`) instead of `.checkbox` (`TaxDeductible`, 80%)
        let percentResult = try await CurioCalculateSummaryIntent(
            collection: colEntity,
            metric: .percentTrue,
            fieldName: nil
        ).perform().value ?? ""

        // 3. `metric = .overview` skips `.count` summary entries where `fieldID == nil`
        let overviewResult = try await CurioCalculateSummaryIntent(
            collection: colEntity,
            metric: .overview,
            fieldName: nil
        ).perform().value ?? ""

        do {
            #expect(percentResult.contains("80"))
            #expect(overviewResult.contains("Total Items"))
        }
    }

    // MARK: - CURIO-041: CurioShortcutTemplateChoice Missing `notes` Template

    @Test("CURIO-041: CurioShortcutTemplateChoice omits the built-in notes template required by Smart Home Away workflow")
    func curio041_shortcutTemplateChoiceOmitsNotesTemplate() {
        let exposedTemplateIDs = Set(CurioShortcutTemplateChoice.allCases.compactMap(\.templateID))
        do {
            #expect(exposedTemplateIDs.contains("notes"))
        }
    }

    // MARK: - CURIO-042: Full-App Biometric Lock Across EntityQueries, Headless & Foreground AppIntents, Widgets, and Deep Links

    @Test("CURIO-042: Full-App Biometric Lock gates all Shortcuts EntityQueries, headless & foreground AppIntents, Widget snapshots, and curio:// deep links")
    func curio042_fullAppBiometricLockGatesEntityQueriesIntentsWidgetsAndDeepLinks() async throws {
        let prevAllow = CurioPrivacyPolicy.shared.allowAppleShortcutsAccess
        let prevBlind = CurioPrivacyPolicy.shared.useBlindShortcutAliases
        let prevAppLock = CurioPrivacyPolicy.shared.isAppLockEnabled
        defer {
            CurioPrivacyPolicy.shared.allowAppleShortcutsAccess = prevAllow
            CurioPrivacyPolicy.shared.useBlindShortcutAliases = prevBlind
            CurioPrivacyPolicy.shared.isAppLockEnabled = prevAppLock
            CurioAppEnvironment.shared.setTestingStoreOverride(nil)
        }
        CurioPrivacyPolicy.shared.allowAppleShortcutsAccess = true
        CurioPrivacyPolicy.shared.useBlindShortcutAliases = false
        CurioPrivacyPolicy.shared.isAppLockEnabled = true

        let (rootURL, _, store, delegate) = try Self.makeTempWorkspace(biometricsResult: true)
        defer {
            store.close()
            try? FileManager.default.removeItem(at: rootURL)
        }

        var openCol = try store.coreStore.createBlankCollection(
            name: "Board Compensation",
            shortcutsPolicy: .allowed
        )
        let bonusField = try store.coreStore.shortcutsUpsertField(
            in: openCol.id,
            name: "Bonus",
            kind: .currency,
            currencyCode: "USD"
        )
        let officeField = try store.coreStore.shortcutsUpsertField(
            in: openCol.id,
            name: "Office",
            kind: .address
        )
        openCol.summaryEntries = [
            CollectionSummaryEntry(title: "Total Bonus", fieldID: bonusField.id, function: .sum)
        ]
        try store.coreStore.updateCollection(openCol)

        let boardDoc = try store.coreStore.shortcutsCreateDocument(
            in: openCol.id,
            primaryTitle: "CEO Grant 2026",
            namedFields: ["Bonus": "175000"],
            isPinned: true
        )
        try store.coreStore.updateDocumentValue(
            docID: boardDoc.id,
            fieldID: officeField.id,
            value: .address(AddressFieldValue(address: "1 Apple Park Way", label: "HQ", latitude: 37.3349, longitude: -122.0090))
        )

        let hiddenCol = try store.coreStore.createBlankCollection(
            name: "Disabled Secret HR",
            shortcutsPolicy: .disabled
        )
        let vaultCol = try store.coreStore.createBlankCollection(
            name: "Encrypted M&A Targets",
            isLocked: true,
            shortcutsPolicy: .requireBiometrics
        )
        _ = try store.coreStore.shortcutsUpsertField(in: vaultCol.id, name: "DealSize", kind: .integer)
        let vaultDoc = try store.coreStore.shortcutsCreateDocument(
            in: vaultCol.id,
            primaryTitle: "Project Horizon",
            namedFields: ["DealSize": "950"],
            isPinned: false
        )

        let picklist = try store.coreStore.shortcutsCreateList(
            name: "Confidential Tiers",
            initialItems: ["Tier Alpha", "Tier Beta"]
        )
        let firstOpt = try #require(picklist.options.first)
        let compositeOptID = "\(picklist.id.uuidString)::\(firstOpt.id.uuidString)"

        let savedView = SavedViewDefinition(
            collectionID: openCol.id,
            name: "Executive Grants View",
            layout: .table
        )
        try store.coreStore.saveSavedView(savedView, scheduleSync: false)
        let summarySnapshot = try #require(store.coreStore.shortcutsEvaluatedSummaries().first)

        // Activate Full-App Lock (also locks protected collections and dismisses transient modal sheets)
        store.showNewCollectionSheet = true
        store.lockAllProtectedCollections()
        store.isAppLocked = true

        #expect(store.isAppLocked == true)
        #expect(store.shortcutsIsAppLocked == true)
        #expect(store.showNewCollectionSheet == false)

        // 1. All EntityQueries return empty suggestions/search results and redacted appLockedPlaceholders without prompting biometrics
        #expect(try await CurioCollectionEntityQuery().suggestedEntities().isEmpty)
        #expect(try await CurioCollectionEntityQuery().entities(matching: "Board").isEmpty)
        let lockedCols = try await CurioCollectionEntityQuery().entities(for: [openCol.id, hiddenCol.id])
        #expect(lockedCols.count == 1)
        #expect(lockedCols.first?.name == "Locked Collection")
        #expect(lockedCols.first?.deepLinkURL == nil)

        #expect(try await CurioDocumentEntityQuery().suggestedEntities().isEmpty)
        #expect(try await CurioDocumentEntityQuery().entities(matching: "CEO").isEmpty)
        let lockedDocs = try await CurioDocumentEntityQuery().entities(for: [boardDoc.id])
        let placeholderDoc = try #require(lockedDocs.first)
        #expect(placeholderDoc.title == "Locked Document")
        #expect(placeholderDoc.shortID.isEmpty)
        #expect(placeholderDoc.collectionName == "Locked Collection")
        #expect(placeholderDoc.deepLinkURL == nil)

        #expect(try await CurioListEntityQuery().suggestedEntities().isEmpty)
        #expect(try await CurioListEntityQuery().entities(matching: "Confidential").isEmpty)
        let placeholderList = try #require(try await CurioListEntityQuery().entities(for: [picklist.id]).first)
        #expect(placeholderList.name == "Locked List")
        #expect(placeholderList.itemCount == 0)

        #expect(try await CurioListItemEntityQuery().suggestedEntities().isEmpty)
        #expect(try await CurioListItemEntityQuery().entities(matching: "Alpha").isEmpty)
        let placeholderItem = try #require(try await CurioListItemEntityQuery().entities(for: [compositeOptID]).first)
        #expect(placeholderItem.name == "Locked Item")
        #expect(placeholderItem.listName == "Locked List")

        #expect(try await CurioSavedViewEntityQuery().suggestedEntities().isEmpty)
        #expect(try await CurioSavedViewEntityQuery().entities(matching: "Executive").isEmpty)
        let placeholderView = try #require(try await CurioSavedViewEntityQuery().entities(for: [savedView.id]).first)
        #expect(placeholderView.name == "Locked View")
        #expect(placeholderView.collectionName == "Locked Collection")

        #expect(try await CurioSummaryEntityQuery().suggestedEntities().isEmpty)
        #expect(try await CurioSummaryEntityQuery().entities(matching: "Bonus").isEmpty)
        #expect(try await CurioSummaryEntityQuery().entities(for: [summarySnapshot.id]).isEmpty)

        #expect(try await CurioFieldEntityQuery().suggestedEntities().isEmpty)
        #expect(try await CurioFieldEntityQuery().entities(matching: "Bonus").isEmpty)
        let placeholderField = try #require(try await CurioFieldEntityQuery().entities(for: [bonusField.id]).first)
        #expect(placeholderField.name == "Locked Field")
        #expect(placeholderField.collectionName == "Locked Collection")

        #expect(try await CurioLocationEntityQuery().suggestedEntities().isEmpty)
        #expect(try await CurioLocationEntityQuery().entities(for: [boardDoc.id.uuidString]).isEmpty)
        #expect(delegate.biometricPromptCount == 0)

        // 2. Cancelled / failed biometrics blocks headless AppIntents and keeps App Lock sealed
        delegate.biometricsResult = false
        await #expect(throws: CurioSecurityError.authenticationCancelled) {
            _ = try await CurioGetDocumentValueIntent(document: placeholderDoc, fieldName: "Bonus").perform()
        }
        #expect(delegate.biometricPromptCount == 1)
        #expect(store.isAppLocked == true)
        #expect(store.shortcutsIsAppLocked == true)

        // 3. Successful headless AppIntents hydrate post-unlock data in a single biometric prompt and immediately re-lock on return
        delegate.biometricsResult = true
        let bonusText = try await CurioGetDocumentValueIntent(document: placeholderDoc, fieldName: "Bonus").perform().value ?? ""
        #expect(bonusText.contains("175"))
        #expect(delegate.biometricPromptCount == 2)
        #expect(store.isAppLocked == true)
        #expect(store.shortcutsIsAppLocked == true)

        let docsByViewIntent = CurioGetDocumentsByViewIntent()
        docsByViewIntent.savedView = placeholderView
        let viewDocs = try await docsByViewIntent.perform().value ?? []
        #expect(viewDocs.map(\.title) == ["CEO Grant 2026"])
        #expect(delegate.biometricPromptCount == 3)
        #expect(store.shortcutsIsAppLocked == true)

        let listItems = try await CurioGetListItemsIntent(list: placeholderList).perform().value ?? []
        #expect(listItems.map(\.name) == ["Tier Alpha", "Tier Beta"])
        #expect(delegate.biometricPromptCount == 4)
        #expect(store.shortcutsIsAppLocked == true)

        // Accessing an encrypted `.requireBiometrics` vault while App-Locked prompts biometrics ONCE (not twice!) and re-locks immediately
        let vaultPlaceholder = try #require(try await CurioDocumentEntityQuery().entities(for: [vaultDoc.id]).first)
        let promptsBeforeVault = delegate.biometricPromptCount
        let dealVal = try await CurioGetDocumentValueIntent(document: vaultPlaceholder, fieldName: "DealSize").perform().value ?? ""
        #expect(dealVal == "950")
        #expect(delegate.biometricPromptCount == promptsBeforeVault + 1)
        #expect(store.isAppLocked == true)
        #expect(store.shortcutsIsAppLocked == true)
        #expect(store.coreStore.isCollectionUnlocked(vaultCol) == false)

        // 4. Widget snapshot & Binder widget presentation redact all titles, counts, and cached target names while App-Locked
        let lockedSnap = store.coreStore.buildWidgetSnapshot()
        #expect(lockedSnap.isAppLockEnabled == true)
        #expect(lockedSnap.unlockedCollections.isEmpty)
        #expect(lockedSnap.pinnedItems.isEmpty)
        #expect(lockedSnap.galleryItems.isEmpty)
        #expect(lockedSnap.webClipsItems.isEmpty)
        #expect(lockedSnap.collections.allSatisfy { $0.isPrivacyRedacted })
        #expect(!lockedSnap.collections.map(\.displayTitle).contains("Board Compensation"))

        let cachedTarget = CurioBinderSourceEntity(
            id: openCol.id,
            title: "Board Compensation",
            subtitle: "1 item",
            iconName: "folder.fill"
        )
        let binderPresentation = CurioResolvedBinderPresentation.resolve(
            snapshot: lockedSnap,
            configuration: CurioBinderWidgetConfigurationIntent(target: cachedTarget),
            maxRows: 4
        )
        #expect(binderPresentation.headerTitle == "Locked Collection")
        #expect(binderPresentation.items.isEmpty)

        // 5. `curio://` deep link does not bypass App Lock while locked
        let prevSelectedCol = store.selectedCollectionID
        store.selectCollection(hiddenCol.id, recordHistory: false)
        store.handleIncomingURL(URL(string: "curio://collection/\(openCol.id.uuidString)")!)
        #expect(store.selectedCollectionID == hiddenCol.id)
        if let prevSelectedCol {
            store.selectCollection(prevSelectedCol, recordHistory: false)
        }

        // 6. Foreground navigation AppIntent (`persistForegroundUnlock: true`) unlocks the foreground app after biometrics
        let openViewIntent = CurioOpenSavedViewIntent()
        openViewIntent.savedView = placeholderView
        _ = try await openViewIntent.perform()
        #expect(store.isAppLocked == false)
        #expect(store.shortcutsIsAppLocked == false)
        #expect(store.selectedCollectionID == openCol.id)
    }

    @Test("SEC-01: WorkspaceStore blocks CSV/JSON export & Settings modal while App-Locked and defers curio:// + file:// URLs until unlock")
    func sec01_workspaceStoreDefersIncomingURLsAndBlocksExportAndSettingsWhileAppLocked() throws {
        let prevAppLock = CurioPrivacyPolicy.shared.isAppLockEnabled
        let prevExternal = CurioPrivacyPolicy.shared.allowExternalURLScheme
        defer {
            CurioPrivacyPolicy.shared.isAppLockEnabled = prevAppLock
            CurioPrivacyPolicy.shared.allowExternalURLScheme = prevExternal
            CurioAppEnvironment.shared.setTestingStoreOverride(nil)
        }
        CurioPrivacyPolicy.shared.isAppLockEnabled = true
        CurioPrivacyPolicy.shared.allowExternalURLScheme = true

        let (rootURL, _, store, _) = try Self.makeTempWorkspace(biometricsResult: true)
        store.coreStore.hostDelegate = store
        defer {
            store.close()
            try? FileManager.default.removeItem(at: rootURL)
        }

        let recoveryKey = try #require(try store.vaultKeyManager.ensureProvisionedAndReadRecoveryKey())
        let colA = try store.coreStore.createBlankCollection(name: "Collection Alpha")
        let colB = try store.coreStore.createBlankCollection(name: "Collection Beta")
        _ = try store.coreStore.shortcutsCreateDocument(in: colA.id, primaryTitle: "Alpha Doc", namedFields: [:], isPinned: false)

        store.selectCollection(colA.id, recordHistory: false)
        store.isAppLocked = true

        // 1. Export & Settings modal entrypoints are blocked while App-Locked
        store.openSettingsModal(subpage: "security")
        #expect(store.showAppSettingsSheet == false)
        #expect(store.exportActiveCollectionCSV(for: colA.id) == nil)
        #expect(throws: CurioSecurityError.vaultLocked) {
            _ = try store.exportFullWorkspaceArchiveData()
        }
        #expect(throws: CurioSecurityError.vaultLocked) {
            _ = try store.exportEncryptedWorkspaceArchiveData(secret: "ValidPassphrase123!")
        }

        // 2. Incoming `curio://` deep link is deferred while locked and replayed upon unlock
        let deepLink = try #require(URL(string: "curio://collection/\(colB.id.uuidString)"))
        store.handleIncomingURL(deepLink)
        #expect(store.selectedCollectionID == colA.id)
        #expect(store.pendingDeferredIncomingURL == deepLink)

        #expect(store.unlockAppWithFallbackSecret(recoveryKey) == true)
        #expect(store.isAppLocked == false)
        #expect(store.pendingDeferredIncomingURL == nil)
        #expect(store.selectedCollectionID == colB.id)

        // 3. Incoming `file://` `.curioarchive` URL is deferred while locked (no decrypt sheet shown) and replayed upon unlock
        let archiveData = try store.exportEncryptedWorkspaceArchiveData(secret: "ArchiveSecret123!")
        let archiveFileURL = rootURL.appendingPathComponent("deferred-backup.curioarchive")
        try archiveData.write(to: archiveFileURL, options: .atomic)
        store.isAppLocked = true
        store.handleIncomingURL(archiveFileURL)
        #expect(store.showEncryptedRestorePromptSheet == false)
        #expect(store.pendingEncryptedRestoreData == nil)
        #expect(store.pendingDeferredIncomingURL != nil)

        #expect(store.unlockAppWithFallbackSecret(recoveryKey) == true)
        #expect(store.pendingDeferredIncomingURL == nil)
        #expect(store.showEncryptedRestorePromptSheet == true)
        #expect(store.pendingEncryptedRestoreData != nil)

        // 4. Multiple incoming URLs while App-Locked queue in bounded FIFO order (without overwriting earlier URLs or leaking staged files),
        //    and locking scrubs fileImporter dialog flags & `pendingFirstTimeDecryptionKey`.
        store.showEncryptedRestorePromptSheet = false
        store.pendingEncryptedRestoreData = nil
        store.requestCSVImportDialog = true
        store.requestSpreadsheetSyncDialog = true
        store.requestWorkspaceImportDialog = true
        store.pendingFirstTimeDecryptionKey = recoveryKey

        store.lockAppNow()
        #expect(store.requestCSVImportDialog == false)
        #expect(store.requestSpreadsheetSyncDialog == false)
        #expect(store.requestWorkspaceImportDialog == false)
        #expect(store.pendingFirstTimeDecryptionKey == nil)

        let linkToA = try #require(URL(string: "curio://collection/\(colA.id.uuidString)"))
        let linkToB = try #require(URL(string: "curio://collection/\(colB.id.uuidString)"))
        store.handleIncomingURL(linkToA)
        store.handleIncomingURL(linkToB)
        #expect(store.pendingDeferredIncomingURLs == [linkToA, linkToB])

        #expect(store.unlockAppWithFallbackSecret(recoveryKey) == true)
        #expect(store.pendingDeferredIncomingURLs.isEmpty)
        #expect(store.selectedCollectionID == colB.id)
    }
}
