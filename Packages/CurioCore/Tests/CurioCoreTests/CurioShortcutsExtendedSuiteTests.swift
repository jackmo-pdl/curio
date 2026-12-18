import CoreGraphics
@testable import CurioCore
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers

@Suite("Curio Extended Apple Shortcuts Engine Suite")
struct CurioShortcutsExtendedSuiteTests {

    private final class EphemeralSecretStore: SecretStoreProtocol, @unchecked Sendable {
        private let lock = NSLock()
        private var dict: [String: Data] = [:]
        func readData(account: String) throws -> Data? {
            lock.lock(); defer { lock.unlock() }
            return dict[account]
        }
        func writeData(_ data: Data, account: String) throws {
            lock.lock(); defer { lock.unlock() }
            dict[account] = data
        }
        func deleteData(account: String) throws {
            lock.lock(); defer { lock.unlock() }
            dict.removeValue(forKey: account)
        }
    }

    private static func make1x1PNGData() throws -> Data {
        var pixel: [UInt8] = [10, 132, 255, 255]
        let cs = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        let info = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        let ctx = try #require(
            CGContext(
                data: &pixel,
                width: 1,
                height: 1,
                bitsPerComponent: 8,
                bytesPerRow: 4,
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

    @Test("Schema fields, Shared Lists, Saved Views, Typed Value Getters, Dictionary Updates, and Image attachments work end-to-end")
    @MainActor
    func fullShortcutsSchemaListsViewsTypedGettersAndDictionaryUpdates() async throws {
        let tmpRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("CurioShortcutsSuite-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tmpRoot) }

        let store = try CurioVaultSessionStore(
            storageRootURL: tmpRoot,
            secretStore: EphemeralSecretStore()
        )
        defer { store.close() }

        // 1. Shared Lists & List Items (`Add List`, `Find or Add List Item`, `Delete List Item`, `Delete List`)
        let list = try store.shortcutsCreateList(name: "Smart Protocols", initialItems: ["Matter", "Thread"])
        #expect(list.options.count == 2)

        let (_, foundItem, wasCreated1) = try store.shortcutsAddOrFindListItem(in: list.id, itemName: "matter")
        #expect(wasCreated1 == false)
        #expect(foundItem.name == "Matter")

        let (_, addedItem, wasCreated2) = try store.shortcutsAddOrFindListItem(
            in: list.id,
            itemName: "HomeKit",
            colorHex: "#FF9500"
        )
        #expect(wasCreated2 == true)
        #expect(addedItem.colorHex == "#FF9500")
        #expect(store.shortcutsAllLists(matching: "HomeKit").count == 1)

        let afterItemDelete = try store.shortcutsDeleteListItem(in: list.id, itemID: addedItem.id)
        #expect(afterItemDelete.options.count == 2)

        // 2. Collections & Dynamic Schema Management (`Create Collection`, `Add or Configure Field`, Reciprocal Backlinks)
        let vendorsCol = try store.shortcutsCreateCollection(name: "Vendors", templateID: nil)
        let gearCol = try store.shortcutsCreateCollection(name: "Lab Sensors", templateID: nil)

        let tagsField = try store.shortcutsUpsertField(
            in: gearCol.id,
            name: "Protocols",
            kind: .multiSelect,
            optionsOrSharedList: "Smart Protocols"
        )
        #expect(tagsField.configuration.sharedPicklistID == list.id)

        let qtyField = try store.shortcutsUpsertField(in: gearCol.id, name: "Qty", kind: .integer)
        let priceField = try store.shortcutsUpsertField(
            in: gearCol.id,
            name: "Unit Cost",
            kind: .currency,
            currencyCode: "USD"
        )
        let totalFormula = try store.shortcutsUpsertField(
            in: gearCol.id,
            name: "Line Total",
            kind: .formula,
            formulaExpression: "ROUND({Qty} * {Unit Cost}, 2)",
            currencyCode: "USD"
        )
        let activeField = try store.shortcutsUpsertField(in: gearCol.id, name: "Active", kind: .checkbox)
        let installedDateField = try store.shortcutsUpsertField(in: gearCol.id, name: "Installed Date", kind: .date)
        let uptimeField = try store.shortcutsUpsertField(in: gearCol.id, name: "Uptime", kind: .timeInterval)
        let locationField = try store.shortcutsUpsertField(in: gearCol.id, name: "HQ Location", kind: .address)
        let notesGroupField = try store.shortcutsUpsertField(in: gearCol.id, name: "Checkpoints", kind: .group)
        let secretPinField = try store.shortcutsUpsertField(in: gearCol.id, name: "Pairing PIN", kind: .secret)
        let vendorLinkField = try store.shortcutsUpsertField(
            in: gearCol.id,
            name: "Vendor",
            kind: .documentReference,
            targetCollectionID: vendorsCol.id,
            createReciprocalInverse: true
        )
        _ = (qtyField, priceField, totalFormula, activeField, installedDateField, uptimeField, locationField, notesGroupField, vendorLinkField)

        // Verify reciprocal inverse backlink was auto-created on `Vendors`
        let vendorFields = store.fields(for: vendorsCol.id)
        #expect(vendorFields.contains(where: { $0.kind == .inverseRelationship }))

        // Primary Title field cannot be deleted
        let primaryField = try #require(store.fields(for: gearCol.id).first(where: { $0.isPrimaryTitle }))
        #expect(throws: CurioShortcutsActionError.cannotDeletePrimaryTitleField) {
            try store.shortcutsDeleteField(id: primaryField.id, in: gearCol.id)
        }

        // 3. Create linked documents, attach image, update via Dictionary JSON, and append Group/Multi-Select items
        let eveVendor = try store.shortcutsCreateDocument(
            in: vendorsCol.id,
            primaryTitle: "Eve Systems",
            namedFields: [:],
            isPinned: true
        )
        let sensorA = try store.createDocumentWithNamedFields(
            in: gearCol.id,
            primaryTitle: "Eve Weather",
            namedFields: [
                "Pairing PIN": "9981-220-441",
                "Uptime": "01:30:00"
            ],
            isPinned: false,
            allowSecretFields: true
        )
        let sensorB = try store.shortcutsCreateDocument(
            in: gearCol.id,
            primaryTitle: "Thread Border Plug",
            namedFields: ["Qty": "1", "Unit Cost": "39.95", "Active": "false"],
            isPinned: false
        )

        // Dictionary JSON update (including arrays for Multi-Select & Group, boolean `isPinned`, linked Short ID, and `.secret` attempt that must be ignored!)
        let dictPayload: [String: Any] = [
            "Qty": 3,
            "Unit Cost": 49.50,
            "Active": true,
            "Installed Date": "2026-11-15",
            "HQ Location": "One Apple Park Way (37.3349, -122.0090)",
            "Protocols": ["Matter", "Thread"],
            "Checkpoints": ["Boot OK", "Thread Mesh Joined"],
            "Vendor": eveVendor.shortID,
            "Pairing PIN": "OVERWRITE-ATTEMPT-MUST-BE-IGNORED",
            "isPinned": true
        ]
        let jsonData = try JSONSerialization.data(withJSONObject: dictPayload)
        var hydratedSensorA = try store.shortcutsUpdateDocumentWithDictionaryJSON(docID: sensorA.id, jsonData: jsonData)
        #expect(hydratedSensorA.isFavorite == true)

        // Append items without overwriting
        hydratedSensorA = try store.shortcutsAppendItemToField(
            docID: sensorA.id,
            fieldName: "Checkpoints",
            itemText: "Firmware 3.2 Verified"
        )
        hydratedSensorA = try store.shortcutsAppendItemToField(
            docID: sensorA.id,
            fieldName: "Protocols",
            itemText: "IPv6"
        )

        // Attach PNG image via MediaVault
        let pngBytes = try Self.make1x1PNGData()
        hydratedSensorA = try store.shortcutsAttachImageToDocument(
            docID: sensorA.id,
            fieldName: nil,
            imageData: pngBytes,
            filename: "matter-qr.png"
        )

        // 4. Strongly-Typed `Get Values` Extraction
        let extractedDec = try #require(try store.shortcutsExtractDouble(fieldNamed: "Line Total", on: hydratedSensorA))
        #expect(abs(extractedDec - 148.5) < 0.001)

        let extractedInt = try #require(try store.shortcutsExtractInt(fieldNamed: "Qty", on: hydratedSensorA))
        #expect(extractedInt == 3)

        let extractedBool = try store.shortcutsExtractBool(fieldNamed: "Active", on: hydratedSensorA)
        #expect(extractedBool == true)

        let extractedDate = try #require(try store.shortcutsExtractDate(fieldNamed: "Installed Date", on: hydratedSensorA))
        let cal = Calendar(identifier: .gregorian)
        #expect(cal.component(.year, from: extractedDate) == 2026)

        let extractedDuration = try #require(try store.shortcutsExtractDurationSeconds(fieldNamed: "Uptime", on: hydratedSensorA))
        #expect(extractedDuration == 5_400)

        let extractedLinks = try store.shortcutsExtractLinkedDocuments(fieldNamed: "Vendor", on: hydratedSensorA)
        #expect(extractedLinks.map(\.id) == [eveVendor.id])

        // Verify reciprocal backlink extraction from `Eve Systems` -> `[Eve Weather]`
        let hydratedVendor = try #require(store.documentsByID[eveVendor.id])
        let backlinkedSensors = try store.shortcutsExtractLinkedDocuments(fieldNamed: "Lab Sensors", on: hydratedVendor)
        #expect(backlinkedSensors.map(\.id) == [hydratedSensorA.id])

        let extractedGroup = try store.shortcutsExtractGroupOrTagItems(fieldNamed: "Checkpoints", on: hydratedSensorA)
        #expect(extractedGroup == ["Boot OK", "Thread Mesh Joined", "Firmware 3.2 Verified"])

        let extractedTags = try store.shortcutsExtractGroupOrTagItems(fieldNamed: "Protocols", on: hydratedSensorA)
        #expect(extractedTags == ["Matter", "Thread", "IPv6"])

        let extractedImg = try #require(try store.shortcutsExtractImageData(fieldNamed: nil, on: hydratedSensorA))
        #expect(!extractedImg.data.isEmpty)

        let extractedAddr = try #require(try store.shortcutsExtractAddress(fieldNamed: "HQ Location", on: hydratedSensorA))
        #expect(extractedAddr.latitude == 37.3349)
        #expect(extractedAddr.appleMapsDirectionsURL != nil)

        // Secret field must throw localized `fieldIsEncryptedSecret` AND still contain original secret untouched by dictionary update!
        #expect(throws: CurioShortcutsActionError.fieldIsEncryptedSecret("Pairing PIN")) {
            _ = try store.shortcutsExtractDouble(fieldNamed: "Pairing PIN", on: hydratedSensorA)
        }
        if case .secret(let env) = hydratedSensorA.values[secretPinField.id] {
            let decrypted = try store.cipher.decrypt(
                envelope: env,
                collectionID: gearCol.id,
                fieldID: secretPinField.id,
                docID: hydratedSensorA.id
            )
            #expect(decrypted == "9981-220-441")
        } else {
            Issue.record("Expected encrypted secret envelope to remain intact")
        }

        // 5. Saved Smart View execution (`Get Documents by View`), `Pin`/`Unpin`, `Clone as Clean Template`, and `Find Summaries`
        let activeView = SavedViewDefinition(
            collectionID: gearCol.id,
            name: "Active Sensors",
            layout: .table,
            sortFieldID: qtyField.id,
            sortAscending: false,
            filters: [FilterRule(fieldID: activeField.id, op: .isTrue)]
        )
        try store.saveSavedView(activeView)
        let viewDocs = try store.shortcutsDocumentsInSavedView(activeView.id)
        #expect(viewDocs.map(\.id) == [hydratedSensorA.id])
        #expect(!viewDocs.map(\.id).contains(sensorB.id))

        let unpinned = try store.shortcutsSetDocumentPinned(id: hydratedSensorA.id, isPinned: false)
        #expect(unpinned.isFavorite == false)

        let cloned = try store.shortcutsCloneDocumentAsCleanTemplate(id: hydratedSensorA.id)
        #expect(cloned.values[secretPinField.id] == nil)

        let summaries = store.shortcutsEvaluatedSummaries(in: gearCol.id)
        #expect(!summaries.isEmpty)

        // 6. Localized Error string check & collection/list cleanup
        let locErrText = String(localized: CurioShortcutsActionError.cannotDeletePrimaryTitleField.localizedStringResource)
        #expect(locErrText.contains("Title"))

        try store.shortcutsDeleteList(id: list.id)
        #expect(!store.picklists.contains(where: { $0.id == list.id }))

        try store.shortcutsDeleteCollection(id: gearCol.id)
        #expect(!store.collections.contains(where: { $0.id == gearCol.id }))
    }
}
