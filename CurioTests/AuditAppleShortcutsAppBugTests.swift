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
        var byIDsIntent = CurioGetDocumentsByIDsIntent()
        byIDsIntent.documentIDs = [contractDoc.shortID]
        let byIDs: [CurioDocumentEntity] = try await byIDsIntent.perform().value ?? []

        // 3. CurioGetDocumentValueIntent
        store.lockAllProtectedCollections()
        let rawTextVal: String = try await CurioGetDocumentValueIntent(document: docParamEntity, fieldName: "Amount").perform().value ?? ""

        // 4. CurioGetDecimalValueIntent
        store.lockAllProtectedCollections()
        var decIntent = CurioGetDecimalValueIntent()
        decIntent.document = docParamEntity
        decIntent.fieldName = "Amount"
        let decVal: Double? = (try await decIntent.perform().value).flatMap { $0 }

        // 5. CurioGetIntegerValueIntent
        store.lockAllProtectedCollections()
        var intIntent = CurioGetIntegerValueIntent()
        intIntent.document = docParamEntity
        intIntent.fieldName = "Seats"
        let intVal: Int? = (try await intIntent.perform().value).flatMap { $0 }

        // 6. CurioGetBooleanValueIntent
        store.lockAllProtectedCollections()
        var boolIntent = CurioGetBooleanValueIntent()
        boolIntent.document = docParamEntity
        boolIntent.fieldName = "Active"
        let boolVal: Bool = try await boolIntent.perform().value ?? false

        // 7. CurioGetDateValueIntent
        store.lockAllProtectedCollections()
        var dateIntent = CurioGetDateValueIntent()
        dateIntent.document = docParamEntity
        dateIntent.fieldName = "SignedOn"
        let dateVal: Date? = (try await dateIntent.perform().value).flatMap { $0 }

        // 8. CurioGetTimeValueIntent
        store.lockAllProtectedCollections()
        var timeIntent = CurioGetTimeValueIntent()
        timeIntent.document = docParamEntity
        timeIntent.fieldName = "Duration"
        timeIntent.unit = .seconds
        let timeVal: Double? = (try await timeIntent.perform().value).flatMap { $0 }

        // 9. CurioGetLinkedDocumentValueIntent
        store.lockAllProtectedCollections()
        var linkOneIntent = CurioGetLinkedDocumentValueIntent()
        linkOneIntent.document = docParamEntity
        linkOneIntent.fieldName = "PrimaryVendor"
        let linkOneVal: CurioDocumentEntity? = (try await linkOneIntent.perform().value).flatMap { $0 }

        // 10. CurioGetLinkedDocumentsValueIntent
        store.lockAllProtectedCollections()
        var linkManyIntent = CurioGetLinkedDocumentsValueIntent()
        linkManyIntent.document = docParamEntity
        linkManyIntent.fieldName = "AllVendors"
        let linkManyVal: [CurioDocumentEntity] = try await linkManyIntent.perform().value ?? []

        // 11. CurioGetGroupValuesIntent
        store.lockAllProtectedCollections()
        var groupIntent = CurioGetGroupValuesIntent()
        groupIntent.document = docParamEntity
        groupIntent.fieldName = "Tags"
        let groupVal: [String] = try await groupIntent.perform().value ?? []

        // 12. CurioGetImageOrFileValueIntent
        store.lockAllProtectedCollections()
        var imgIntent = CurioGetImageOrFileValueIntent()
        imgIntent.document = docParamEntity
        imgIntent.fieldName = "Cover"
        let imgVal: IntentFile? = (try await imgIntent.perform().value).flatMap { $0 }

        // 13. CurioGetLocationValueIntent
        store.lockAllProtectedCollections()
        var locIntent = CurioGetLocationValueIntent()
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
        var upsertFieldIntent = CurioUpsertCollectionFieldIntent()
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
}
