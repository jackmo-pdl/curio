import CryptoKit
import Foundation
import Testing
@testable import CurioCore

@Suite("Notes Workspace & Barcode Studio Engine Tests")
struct NotesAndBarcodeEngineTests {
    @Test("GS1 Mod-10 check-digit verification, auto-completion, and auto-symbology inference")
    func gs1ChecksumsAndSymbologyInference() {
        #expect(BarcodeEngine.computeGS1CheckDigit(forDataDigits: "978044117271") == 9)
        #expect(BarcodeEngine.verifyGS1Mod10("9780441172719") == true)
        #expect(BarcodeEngine.verifyGS1Mod10("9780441172710") == false)

        let autoCompleted = BarcodeEngine.validate(payload: "978044117271", symbology: .ean13)
        #expect(autoCompleted.isValid == true)
        #expect(autoCompleted.normalizedPayload == "9780441172719")
        #expect(autoCompleted.checksumVerified == true)
        #expect(autoCompleted.semanticKind == .isbn13("9780441172719"))

        let badCheck = BarcodeEngine.validate(payload: "9780441172714", symbology: .ean13)
        #expect(badCheck.isValid == false)

        #expect(BarcodeEngine.inferSymbology(for: "9780441172719") == .ean13)
        #expect(BarcodeEngine.inferSymbology(for: "850015648472") == .upca)
        #expect(BarcodeEngine.inferSymbology(for: "https://example.com/item/42") == .qr)
        #expect(BarcodeEngine.inferSymbology(for: BarcodeEngine.makeWiFiPayload(ssid: "StudioLab", password: "secret")) == .qr)
        #expect(BarcodeEngine.inferSymbology(for: "CURIO-00105") == .code128)
    }

    @Test("Generated PNG barcodes round-trip cleanly through Vision VNDetectBarcodesRequest")
    func generatedBarcodesRoundTripThroughVisionDecoder() throws {
        let cases: [(payload: String, symbology: BarcodeSymbologyKind, expectedSubstring: String)] = [
            ("https://curiodb.example/asset/9001", .qr, "https://curiodb.example/asset/9001"),
            ("CURIO-ASSET-2026", .code128, "CURIO-ASSET-2026"),
            ("9780441172719", .ean13, "9780441172719"),
            ("850015648472", .upca, "850015648472"),
            ("96385074", .ean8, "96385074"),
            ("CURIO-PDF417-MANIFEST", .pdf417, "CURIO-PDF417-MANIFEST"),
            ("CURIO-AZTEC-PASS", .aztec, "CURIO-AZTEC-PASS")
        ]

        for testCase in cases {
            let png = try #require(
                BarcodeEngine.renderPNGData(
                    payload: testCase.payload,
                    symbology: testCase.symbology,
                    targetPixelWidth: 960
                ),
                "Failed to render PNG for \(testCase.symbology.rawValue)"
            )
            let decoded = BarcodeEngine.detectBarcodes(in: png)
            #expect(!decoded.isEmpty, "Vision failed to decode generated \(testCase.symbology.rawValue)")
            let matched = decoded.contains { $0.payload.contains(testCase.expectedSubstring) }
            #expect(matched, "Decoded payloads \(decoded.map(\.payload)) did not match \(testCase.expectedSubstring)")
        }
    }

    @MainActor
    @Test("Notes & Notebooks bidirectional [[Document]] links, checklists, and barcode workspace lookup")
    func notesBidirectionalLinksAndWorkspaceBarcodeLookup() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-notes-barcode-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let memSecrets = InMemorySecretStore()
        let store = try CurioVaultSessionStore(storageRootURL: tempDir, secretStore: memSecrets)

        let invCol = CollectionSchema(name: "Studio Gear", iconName: "camera", accentHex: "#007AFF")
        try store.updateCollection(invCol, scheduleSync: false)
        let titleF = FieldDefinition(collectionID: invCol.id, name: "Item", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        let barcodeF = FieldDefinition(
            collectionID: invCol.id,
            name: "Asset Barcode",
            kind: .barcode,
            sortOrder: 1,
            configuration: FieldConfiguration(barcodeSymbology: .code128)
        )
        try store.saveField(titleF, scheduleSync: false)
        try store.saveField(barcodeF, scheduleSync: false)

        let cameraDoc = try store.upsertDocument(
            DocumentRecord(
                collectionID: invCol.id,
                values: [
                    titleF.id: .text("Leica Q3 43"),
                    barcodeF.id: .text("GEAR-LQ3-0043")
                ]
            ),
            editedFieldIDs: [titleF.id, barcodeF.id],
            scheduleSync: false
        )

        let barcodeMatches = store.findDocumentsMatchingBarcode("gear-lq3-0043")
        #expect(barcodeMatches.map(\.id) == [cameraDoc.id])

        let quickNotes = try store.ensureQuickNotesInitialized(seedStarterNoteIfFirstTime: false, scheduleSync: false)
        #expect(quickNotes.containerKind == .quickNotesInbox)

        let labNotebook = try store.createNotebook(
            name: "Shoot Prep Notebook",
            subtitle: "Packing lists and lens checks",
            iconName: "checklist",
            accentHex: "#FF9500",
            isLocked: false,
            scheduleSync: false
        )
        #expect(labNotebook.containerKind == .notebook)
        #expect(store.allNoteContainers.map(\.id) == [quickNotes.id, labNotebook.id])

        let wikiToken = CurioNoteMarkdownEngine.makeWikiLinkToken(title: "Leica Q3 43", shortID: cameraDoc.shortID)
        let initialMarkdown = """
        # Location Shoot Packing
        - [ ] Charge battery for \(wikiToken)
        - [x] Pack SDXC cards
        """
        let createdNote = try store.createNote(
            in: labNotebook.id,
            title: "Weekend Shoot Checklist",
            bodyMarkdown: initialMarkdown,
            tags: ["Checklist", "Inventory"],
            scheduleSync: false
        )

        let statsBefore = CurioNoteMarkdownEngine.checklistStats(in: initialMarkdown)
        #expect(statsBefore.completed == 1 && statsBefore.total == 2)
        let toggledMarkdown = CurioNoteMarkdownEngine.toggleChecklistLine(in: initialMarkdown, lineIndex: 1)
        let statsAfter = CurioNoteMarkdownEngine.checklistStats(in: toggledMarkdown)
        #expect(statsAfter.completed == 2 && statsAfter.total == 2 && statsAfter.allCompleted)

        let backlinks = store.notesMentioningDocument(cameraDoc.id)
        #expect(backlinks.map(\.id) == [createdNote.id])

        let privateNotebook = try store.createNotebook(
            name: "Private Vault Notes",
            isLocked: true,
            scheduleSync: false
        )
        _ = try store.createNote(
            in: privateNotebook.id,
            title: "Confidential Entry",
            bodyMarkdown: "Secret reference to \(wikiToken) and code SECRET-9991",
            scheduleSync: false
        )
        #expect(store.notesMentioningDocument(cameraDoc.id).count == 2)

        store.unlockedCollectionIDs.remove(privateNotebook.id)
        #expect(store.notesMentioningDocument(cameraDoc.id).map(\.id) == [createdNote.id])
        #expect(store.findDocumentsMatchingBarcode("SECRET-9991").isEmpty)
    }

    @MainActor
    @Test("Note covers (Large & Small), Gallery cover preview, MediaVault image attachments, and embedded barcodes")
    func noteCoversLargeSmallGalleryPreviewAndRichAttachments() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-notes-covers-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let samplePNG = try #require(
            BarcodeEngine.renderPNGData(payload: "9780441172719", symbology: .ean13, targetPixelWidth: 360)
        )
        let coverPNG = try #require(
            BarcodeEngine.renderPNGData(payload: "https://curiodb.example/cover", symbology: .qr, targetPixelWidth: 400)
        )

        let memSecrets = InMemorySecretStore()
        var store: CurioVaultSessionStore? = try CurioVaultSessionStore(storageRootURL: tempDir, secretStore: memSecrets)
        let activeStore = try #require(store)

        let notebook = try activeStore.createNotebook(
            name: "Design Research",
            iconName: "book.pages",
            accentHex: "#007AFF",
            scheduleSync: false
        )
        #expect(notebook.formattedItemCount(1) == "1 note")
        #expect(notebook.formattedItemCount(3) == "3 notes")

        let barcodeEmbed = CurioNoteMarkdownEngine.makeBarcodeEmbedToken(payload: "9780441172719", symbology: .ean13)
        let body = "Reference scan:\n\(barcodeEmbed)\n> Highlighted quote"
        #expect(CurioNoteMarkdownEngine.extractWikiLinkTokens(from: body).isEmpty)
        let extractedBarcodes = CurioNoteMarkdownEngine.extractEmbeddedBarcodes(from: body)
        #expect(extractedBarcodes.count == 1)
        #expect(extractedBarcodes.first?.payload == "9780441172719")
        #expect(extractedBarcodes.first?.symbology == .ean13)

        let note = try activeStore.createNote(
            in: notebook.id,
            title: "Visual Study",
            bodyMarkdown: body,
            scheduleSync: false
        )

        // Attaching a body image must NOT hijack the Note's Gallery cover when no Note Cover is set
        let inlineRef = try activeStore.attachImageDataToNote(samplePNG, filename: "inline.png", noteID: note.id, scheduleSync: false)
        let hydratedAfterInline = try #require(activeStore.documentsByID[note.id])
        #expect(activeStore.noteAttachedImages(for: hydratedAfterInline).map(\.sha256) == [inlineRef.sha256])
        let nbFields = activeStore.fieldsByCollection[notebook.id] ?? []
        #expect(hydratedAfterInline.resolvedCardPreviewMedia(in: notebook, fields: nbFields) == nil)

        // Setting a Note Cover sets the Gallery card preview cover and defaults to `.large`, then persists `.small`
        let coverRef = try activeStore.attachNoteCoverImageData(coverPNG, filename: "cover.png", to: note.id, scheduleSync: false)
        var hydratedWithCover = try #require(activeStore.documentsByID[note.id])
        #expect(hydratedWithCover.coverBanner?.sha256 == coverRef.sha256)
        #expect(hydratedWithCover.coverDisplaySize == .large)
        #expect(hydratedWithCover.resolvedCardPreviewMedia(in: notebook, fields: nbFields)?.sha256 == coverRef.sha256)

        try activeStore.setNoteCoverDisplaySize(.small, for: note.id, scheduleSync: false)
        hydratedWithCover = try #require(activeStore.documentsByID[note.id])
        #expect(hydratedWithCover.coverDisplaySize == .small)

        try activeStore.removeAttachedImageFromNote(sha256: inlineRef.sha256, noteID: note.id, scheduleSync: false)
        #expect(activeStore.noteAttachedImages(for: try #require(activeStore.documentsByID[note.id])).isEmpty)

        // Close and reopen SQLite store to verify `cover_display_size` column persistence
        activeStore.database.close()
        store = nil

        let reopened = try CurioVaultSessionStore(storageRootURL: tempDir, secretStore: memSecrets)
        let persistedNote = try #require(reopened.documentsByID[note.id])
        #expect(persistedNote.coverBanner?.sha256 == coverRef.sha256)
        #expect(persistedNote.coverDisplaySize == .small)
        reopened.database.close()
    }

    @MainActor
    @Test("Display-only Note links, empty-display link omission in sidebar/list previews, and visual Note block round-trip")
    func displayOnlyNoteLinksOmissionAndVisualBlocksRoundTrip() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-notes-elements-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let store = try CurioVaultSessionStore(storageRootURL: tempDir, secretStore: InMemorySecretStore())
        defer { store.database.close() }

        let subsCol = CollectionSchema(name: "Subscriptions", iconName: "creditcard", accentHex: "#007AFF")
        try store.updateCollection(subsCol, scheduleSync: false)
        let subTitleField = FieldDefinition(collectionID: subsCol.id, name: "Name", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        try store.saveField(subTitleField, scheduleSync: false)
        let appleOneDoc = try store.upsertDocument(
            DocumentRecord(collectionID: subsCol.id, values: [subTitleField.id: .text("Apple One Premier")]),
            editedFieldIDs: [subTitleField.id],
            scheduleSync: false
        )

        let notebook = try store.createNotebook(name: "Architecture Notes", scheduleSync: false)
        let nbFields = store.fieldsByCollection[notebook.id] ?? []
        let bodyField = try #require(nbFields.first(where: { $0.kind == .multilineText }))
        let linkedDocsField = try #require(nbFields.first(where: { $0.kind == .documents }))

        // 1. Links with display text show ONLY display text (zero brackets, shortIDs, or URLs) in list/sidebar preview
        let mixedMarkdown = """
        [[Apple One Premier|\(appleOneDoc.shortID)]]
        [[Meridian Architecture|CLTMR2]]
        [Design Spec](https://curiodb.example/spec)
        ---
        ===
        [[|HIDDEN99]]
        [](https://curiodb.example/invisible)
        [[barcode:qr|https://curiodb.example/qr]]
        """
        let cleanPreview = CurioNoteMarkdownEngine.cleanListDisplayPreview(from: mixedMarkdown, maxLines: 5)
        #expect(cleanPreview == "Apple One Premier\nMeridian Architecture\nDesign Spec")
        #expect(!cleanPreview.contains("[["))
        #expect(!cleanPreview.contains("]]"))
        #expect(!cleanPreview.contains(appleOneDoc.shortID))
        #expect(!cleanPreview.contains("CLTMR2"))
        #expect(!cleanPreview.contains("HIDDEN99"))
        #expect(!cleanPreview.contains("https://"))
        #expect(!cleanPreview.contains("---"))
        #expect(!cleanPreview.contains("==="))

        let richNote = try store.createNote(
            in: notebook.id,
            title: "Project Links",
            bodyMarkdown: mixedMarkdown,
            scheduleSync: false
        )
        #expect(store.shouldDisplayFieldInList(bodyField, on: richNote) == true)
        #expect(store.shouldDisplayFieldInList(linkedDocsField, on: richNote) == false)
        #expect(store.displayString(for: bodyField, on: richNote) == "Apple One Premier\nMeridian Architecture\nDesign Spec")

        // 2. When a Note contains ONLY links without display text + dividers, omit preview completely from Notes view sidebar/cards
        let emptyDisplayOnlyNote = try store.createNote(
            in: notebook.id,
            title: "No Display Link Note",
            bodyMarkdown: "[[|\(appleOneDoc.shortID)]]\n[](https://curiodb.example/hidden)\n---\n===",
            scheduleSync: false
        )
        #expect(CurioNoteMarkdownEngine.cleanListDisplayPreview(from: "[[|\(appleOneDoc.shortID)]]\n[](https://curiodb.example/hidden)") == "")
        #expect(store.shouldDisplayFieldInList(bodyField, on: emptyDisplayOnlyNote) == false)
        #expect(store.shouldDisplayFieldInList(linkedDocsField, on: emptyDisplayOnlyNote) == false)
        #expect(store.displayString(for: bodyField, on: emptyDisplayOnlyNote) == "")
        #expect(store.resolvedSubtitle(for: emptyDisplayOnlyNote, fields: nbFields) == "")

        // 3. Inline link codec round-trips display-only text + encoded link target URLs cleanly
        let inlineLine = "Review [[Apple One Premier|\(appleOneDoc.shortID)]] and [Human Interface Guidelines](https://developer.apple.com/design) plus [[|OMITME]]"
        let parsedSegments = CurioNoteInlineLinkCodec.parse(inlineLine)
        #expect(parsedSegments.map(\.text).joined() == "Review Apple One Premier and Human Interface Guidelines plus ")
        let docLinkSeg = try #require(parsedSegments.first(where: { $0.text == "Apple One Premier" }))
        #expect(docLinkSeg.linkTarget == .document(qualifier: appleOneDoc.shortID))
        let encodedDocURL = try #require(docLinkSeg.linkTarget?.encodedAttributeURL())
        #expect(CurioNoteInlineLinkTarget.decode(from: encodedDocURL) == .document(qualifier: appleOneDoc.shortID))

        let webLinkSeg = try #require(parsedSegments.first(where: { $0.text == "Human Interface Guidelines" }))
        #expect(webLinkSeg.linkTarget == .externalURL("https://developer.apple.com/design"))
        let reserializedInline = CurioNoteInlineLinkCodec.serialize(parsedSegments)
        #expect(reserializedInline == "Review [[Apple One Premier|\(appleOneDoc.shortID)]] and [Human Interface Guidelines](https://developer.apple.com/design) plus ")

        // 4. Visual block engine parses and round-trips thin/thick dividers, text blocks, quote blocks, code blocks, and barcodes
        let structuredCanvasMarkdown = """
        Intro paragraph with [[Apple One Premier|\(appleOneDoc.shortID)]]

        ---

        :::text
        Callout text block line 1
        Callout text block line 2
        :::

        ===

        > Important architectural quote
        > Second quote line

        ```swift
        let status = "Liquid Glass"
        ```

        [[barcode:code128|CURIO-NOTE-42]]

        Closing paragraph
        """
        let blocks = CurioNoteBlockEngine.parse(structuredCanvasMarkdown)
        #expect(blocks.contains { if case .divider(isThick: false) = $0.kind { return true } else { return false } })
        #expect(blocks.contains { if case .divider(isThick: true) = $0.kind { return true } else { return false } })
        #expect(blocks.contains { if case .textBlock(let t) = $0.kind { return t.contains("Callout text block line 1") } else { return false } })
        #expect(blocks.contains { if case .quoteBlock(let q) = $0.kind { return q.contains("Important architectural quote") } else { return false } })
        #expect(blocks.contains { if case .codeBlock(let lang, let code) = $0.kind { return lang == "swift" && code.contains("Liquid Glass") } else { return false } })
        #expect(blocks.contains { if case .barcode(let sym, let payload, _) = $0.kind { return sym == .code128 && payload == "CURIO-NOTE-42" } else { return false } })

        let reserializedCanvas = CurioNoteBlockEngine.serialize(blocks)
        let reparsedBlocks = CurioNoteBlockEngine.parse(reserializedCanvas)
        #expect(reparsedBlocks.map(\.kind) == blocks.map(\.kind))
        store.close()
    }

    @MainActor
    @Test("Undo delete restores inbound links, WidgetSnapshot buckets .select fields, HLC ties stay monotonic, and Offline Auto-Fill resolves Dune")
    func undoInboundLinksWidgetSelectSlicesAndOfflineAutoFill() async throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-audit-regressions-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let prevOffline = CurioPrivacyPolicy.shared.isOfflineModeEnabled
        defer { CurioPrivacyPolicy.shared.isOfflineModeEnabled = prevOffline }
        CurioPrivacyPolicy.shared.isOfflineModeEnabled = true

        let store = try CurioVaultSessionStore(storageRootURL: tempDir, secretStore: InMemorySecretStore())
        defer { store.close() }

        // 1. Delete + Undo preserves inbound .documentRef relationship
        let clients = try store.createBlankCollection(name: "Clients", isLocked: false, scheduleSync: false)
        let projects = try store.createBlankCollection(name: "Projects", isLocked: false, scheduleSync: false)
        let clientTitle = try #require(store.fieldsByCollection[clients.id]?.first(where: { $0.isPrimaryTitle }))
        let projTitle = try #require(store.fieldsByCollection[projects.id]?.first(where: { $0.isPrimaryTitle }))
        let linkField = FieldDefinition(
            collectionID: projects.id,
            name: "Client",
            kind: .documentReference,
            sortOrder: 1,
            configuration: FieldConfiguration(targetCollectionID: clients.id)
        )
        let statusField = FieldDefinition(
            collectionID: projects.id,
            name: "Stage",
            kind: .select,
            sortOrder: 2,
            configuration: FieldConfiguration(inlineOptions: [
                PicklistOption(name: "Active", colorHex: "#34C759"),
                PicklistOption(name: "Completed", colorHex: "#007AFF")
            ])
        )
        try store.saveField(linkField, scheduleSync: false)
        try store.saveField(statusField, scheduleSync: false)

        let acme = try #require(
            try store.createDocument(in: clients.id, initialValues: [clientTitle.id: .text("Acme Studio")], scheduleSync: false)
        )
        let websiteProj = try #require(
            try store.createDocument(
                in: projects.id,
                initialValues: [
                    projTitle.id: .text("Brand Redesign"),
                    linkField.id: .documentRef(acme.id),
                    statusField.id: .select("Active")
                ],
                scheduleSync: false
            )
        )
        #expect(store.documentsByID[websiteProj.id]?.values[linkField.id] == .documentRef(acme.id))

        try store.deleteDocuments(ids: [acme.id], recordUndo: true, scheduleSync: false)
        #expect(store.documentsByID[websiteProj.id]?.values[linkField.id] == nil)

        _ = try store.undoLastDelete(scheduleSync: false)
        #expect(store.documentsByID[websiteProj.id]?.values[linkField.id] == .documentRef(acme.id))

        // 2. Widget snapshot category slices group .select values accurately (not "Unassigned")
        let widgetSnap = store.buildWidgetSnapshot()
        let projSummary = try #require(widgetSnap.unlockedCollections.first(where: { $0.id == projects.id }))
        #expect(projSummary.categorySlices.contains(where: { $0.label == "Active" && $0.count == 1 }))

        // 3. Offline Mode searchInstantCatalog resolves ISBN 9780441172719 ("Dune") from bundled local FTS5 seed pack while shortcutsAutoFillDocument enforces air-gap
        var booksCol = try store.createBlankCollection(name: "Library", isLocked: false, scheduleSync: false)
        booksCol.catalogCategory = .books
        booksCol.autoFillEnabled = true
        try store.updateCollection(booksCol, scheduleSync: false)

        let offlineHits = store.searchInstantCatalog(query: "9780441172719", category: .books)
        #expect(offlineHits.contains(where: { $0.title.localizedCaseInsensitiveContains("Dune") }))
        await #expect(throws: CurioSecurityError.offlineModeActive) {
            _ = try await store.shortcutsAutoFillDocument(in: booksCol.id, query: "9780441172719")
        }
    }

    @MainActor
    @Test("SavedBarcodeItem persistence across reloads and saving scanned barcodes to Notes and Collection Documents")
    func savedBarcodesPersistenceAndNoteOrDocumentLinking() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-saved-barcodes-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        #expect(SavedBarcodeItem.suggestedTitle(for: "https://developer.apple.com/design", symbology: .qr) == "developer.apple.com")
        #expect(SavedBarcodeItem.suggestedTitle(for: "WIFI:T:WPA;S:StudioMesh;P:secret;;", symbology: .qr) == "StudioMesh")
        #expect(SavedBarcodeItem.suggestedTitle(for: "9780441172719", symbology: .ean13) == "Book — 9780441172719")
        #expect(SavedBarcodeItem.suggestedTitle(for: "850015648472", symbology: .upca) == "Product — 850015648472")

        let secrets = InMemorySecretStore()
        do {
            let store = try CurioVaultSessionStore(storageRootURL: tempDir, secretStore: secrets)
            defer { store.close() }

            let saved1 = try store.upsertSavedBarcode(
                title: "Warehouse Shelf A1",
                payload: "SHELF-A1-0042",
                notesMarkdown: "- [x] Verified stock count\nSerial batch 2026",
                symbology: .code128,
                qrCorrectionLevel: .medium
            )
            #expect(saved1.title == "Warehouse Shelf A1")
            #expect(saved1.payload == "SHELF-A1-0042")
            #expect(saved1.symbology == .code128)

            let saved2 = try store.upsertSavedBarcode(
                title: "",
                payload: "https://curiodb.app/docs",
                notesMarkdown: "Documentation QR",
                symbology: .auto
            )
            #expect(saved2.title == "curiodb.app")
            #expect(saved2.symbology == .qr)
            #expect(store.loadSavedBarcodes().count == 2)

            // Update saved1 in place
            let updated1 = try store.upsertSavedBarcode(
                id: saved1.id,
                title: "Warehouse Shelf A1 (Audited)",
                payload: "SHELF-A1-0042",
                notesMarkdown: "Updated audit notes",
                symbology: .code128
            )
            #expect(updated1.id == saved1.id)
            #expect(store.loadSavedBarcodes().count == 2)

            // Append barcode + notes to an existing Note
            let notebook = try store.createNotebook(name: "Inventory Logs", scheduleSync: false)
            let note = try store.createNote(
                in: notebook.id,
                title: "Daily Scan Log",
                bodyMarkdown: "# Daily Scan Log\n\nMorning check:",
                scheduleSync: false
            )
            try store.appendBarcodeAndNotesToNote(
                noteID: note.id,
                title: updated1.title,
                payload: updated1.payload,
                notesMarkdown: updated1.notesMarkdown,
                symbology: updated1.symbology,
                scheduleSync: false
            )
            let updatedNote = try #require(store.documentsByID[note.id])
            let noteBody = store.readNotePayload(for: updatedNote).bodyMarkdown
            #expect(noteBody.contains("[[barcode:code128|SHELF-A1-0042]]"))
            #expect(noteBody.contains("Updated audit notes"))

            // Apply barcode + notes to a Collection Document (auto-creating a Barcode & Notes field when absent)
            let gearCol = try store.createBlankCollection(name: "Gear", isLocked: false, scheduleSync: false)
            let gearTitle = try #require(store.fieldsByCollection[gearCol.id]?.first(where: { $0.isPrimaryTitle }))
            let doc = try #require(
                try store.createDocument(
                    in: gearCol.id,
                    initialValues: [gearTitle.id: .text("Sony FX3")],
                    scheduleSync: false
                )
            )
            try store.applyBarcodeToDocument(
                documentID: doc.id,
                payload: "FX3-ASSET-9001",
                symbology: .code128,
                additionalNoteText: "Cage + XLR top handle included",
                scheduleSync: false
            )
            #expect(store.findDocumentsMatchingBarcode("FX3-ASSET-9001").map(\.id) == [doc.id])
            let refreshedFields = store.fieldsByCollection[gearCol.id] ?? []
            let notesField = try #require(refreshedFields.first(where: { $0.kind == .multilineText }))
            let hydratedDoc = try #require(store.documentsByID[doc.id])
            #expect(hydratedDoc.values[notesField.id]?.stringValue.contains("Cage + XLR top handle included") == true)
        }

        // Reopen store to verify atomic JSON persistence, document-barcode Studio sync with document title, and deletion
        let reopened = try CurioVaultSessionStore(storageRootURL: tempDir, secretStore: secrets)
        defer { reopened.close() }
        let loaded = reopened.loadSavedBarcodes()
        #expect(loaded.count == 3)
        let audited = try #require(loaded.first(where: { $0.payload == "SHELF-A1-0042" }))
        #expect(audited.title == "Warehouse Shelf A1 (Audited)")
        let linkedDocBarcode = try #require(loaded.first(where: { $0.payload == "FX3-ASSET-9001" }))
        #expect(linkedDocBarcode.title == "Sony FX3")
        #expect(linkedDocBarcode.linkedDocumentID != nil)
        try reopened.deleteSavedBarcode(id: audited.id)
        #expect(reopened.loadSavedBarcodes().count == 2)
    }

    @Test("CurioPrivacyPolicy persists Face ID / Touch ID App Lock preference and BiometricGate exposes clean labels")
    func appLockPolicyPersistenceAndBiometricMetadata() throws {
        let suiteName = "com.curiodb.tests.applock.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let policy = CurioPrivacyPolicy(defaults: defaults)
        #expect(policy.isAppLockEnabled == false)

        policy.isAppLockEnabled = true
        let reloadedPolicy = CurioPrivacyPolicy(defaults: defaults)
        #expect(reloadedPolicy.isAppLockEnabled == true)

        reloadedPolicy.isAppLockEnabled = false
        #expect(CurioPrivacyPolicy(defaults: defaults).isAppLockEnabled == false)

        #expect(!BiometricGate.biometricDisplayName.isEmpty)
        #expect(!BiometricGate.biometricSymbolName.isEmpty)
    }

    @MainActor
    @Test("Multi-line barcode document payloads preserve Return newlines, render scannable 2D barcodes, and persist in Studio")
    func multiLineBarcodeDocumentGenerationAndRoundTrip() throws {
        let multiLinePayload = """
        ASSET: SONY-FX3-UNIT-04
        SERIAL: SN-8841209-B
        RACK: Studio Vault B · Shelf 3
        https://curiodb.app/inventory/fx3-04
        """

        #expect(BarcodeEngine.inferSymbology(for: multiLinePayload) == .qr)
        let diagnosis = BarcodeEngine.validate(payload: multiLinePayload, symbology: .auto)
        #expect(diagnosis.isValid == true)
        #expect(diagnosis.resolvedSymbology == .qr)
        #expect(diagnosis.normalizedPayload == multiLinePayload)
        #expect(diagnosis.normalizedPayload.components(separatedBy: "\n").count == 4)

        let png = try #require(
            BarcodeEngine.renderPNGData(
                payload: diagnosis.normalizedPayload,
                symbology: diagnosis.resolvedSymbology,
                qrCorrectionLevel: .medium,
                targetPixelWidth: 720
            )
        )
        let detected = BarcodeEngine.detectBarcodes(in: png)
        #expect(detected.contains(where: { $0.payload == multiLinePayload }))

        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-multiline-barcode-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let store = try CurioVaultSessionStore(storageRootURL: tempDir, secretStore: InMemorySecretStore())
        defer { store.close() }

        let saved = try store.upsertSavedBarcode(
            title: "FX3 Multi-Line Manifest",
            payload: multiLinePayload,
            notesMarkdown: "Multi-line equipment manifest",
            symbology: diagnosis.resolvedSymbology
        )
        #expect(saved.payload == multiLinePayload)
        #expect(store.loadSavedBarcodes().first?.payload == multiLinePayload)
    }

    @MainActor
    @Test("BarcodePayloadParser decodes AAMVA DL/ID, ISBN-13/10, ISSN, GS1-128, IATA BCBP, vCard, OTP & maps Collection Documents")
    func structuredBarcodePayloadParserAndDocumentCreation() throws {
        // 1. AAMVA v09 PDF417 with glued first element on ANSI header line ("...DL00410278ZI03190021DLDAQA56442901201")
        let aamvaPayload = "@\n\u{1E}\rANSI 636035090002DL00410278ZI03190021DLDAQA56442901201\nDCSDOE\nDDEN\nDACJOHN\nDDFN\nDADMICHAEL\nDDGN\nDBB06151994\nDBA06152032\nDBD06152024\nDBC1\nDAYBLU\nDAU070 in\nDAG123 MICHIGAN AVE\nDAICHICAGO\nDAJIL\nDAK606010000\nDCGUSA\nDDAF\nDDK1\rZIZIA001"
        let parsedAAMVA = BarcodePayloadParser.parse(aamvaPayload, symbology: .pdf417)
        #expect(parsedAAMVA.kind == .aamvaDriverLicense)
        #expect(parsedAAMVA.isStructured == true)
        #expect(parsedAAMVA.title == "John Michael Doe — IL ID")
        #expect(SavedBarcodeItem.suggestedTitle(for: aamvaPayload, symbology: .pdf417) == "John Michael Doe — IL ID")

        #expect(parsedAAMVA.sections.count == 1)
        #expect(parsedAAMVA.inferredPersonName == "John Michael Doe")
        #expect(
            parsedAAMVA.allFields.compactMap(\.codeTag) == [
                "DAQ", "DCS", "DDE", "DAC", "DDF", "DAD", "DDG",
                "DBB", "DBA", "DBD", "DBC", "DAY", "DAU",
                "DAG", "DAI", "DAJ", "DAK", "DCG", "DDA", "DDK", "ZIA"
            ]
        )

        let aamvaPlainLines = parsedAAMVA.formattedMarkdown(includeHeading: true)
        #expect(!aamvaPlainLines.contains("**"))
        #expect(!aamvaPlainLines.contains("#"))
        #expect(!aamvaPlainLines.contains("\n- "))

        let aamvaMap = Dictionary(uniqueKeysWithValues: parsedAAMVA.allFields.map { ($0.label, $0.value) })
        #expect(aamvaMap["First Name"] == "John")
        #expect(aamvaMap["Middle Name"] == "Michael")
        #expect(aamvaMap["Last Name"] == "Doe")
        #expect(aamvaMap["Family Name Truncation"] == "Not Truncated")
        #expect(aamvaMap["License / ID Number"] == "A56442901201")
        #expect(aamvaMap["Issuing Jurisdiction"] == "Illinois (IL)")
        #expect(aamvaMap["Date of Birth"] == "1994-06-15")
        #expect(aamvaMap["Issue Date"] == "2024-06-15")
        #expect(aamvaMap["Expiration Date"] == "2032-06-15")
        #expect(aamvaMap["Sex"] == "Male")
        #expect(aamvaMap["Eye Color"] == "Blue")
        #expect(aamvaMap["Height"] == "5'10\" (70 in)")
        #expect(aamvaMap["Postal Code"] == "60601")
        #expect(aamvaMap["Compliance"] == "REAL ID Compliant")
        #expect(aamvaMap["Organ Donor"] == "Yes")

        // Clipped AAMVA subfile header fallback + v01 DAA & CCYYMMDD format
        let v01Clipped = "002DL00410278ZI03190021DLDAQA998877\nDAADOE,JANE,MARIE\nDBB19901124\nDAJTX"
        let parsedClipped = BarcodePayloadParser.parse(v01Clipped, symbology: .pdf417)
        #expect(parsedClipped.kind == .aamvaDriverLicense)
        #expect(parsedClipped.allFields.first(where: { $0.label == "Full Name" })?.value == "Jane Marie Doe")
        #expect(parsedClipped.allFields.first(where: { $0.label == "License / ID Number" })?.value == "A998877")
        #expect(parsedClipped.allFields.first(where: { $0.label == "Date of Birth" })?.value == "1990-11-24")

        // 2. ISBN-13 <-> ISBN-10 (including 'X' Mod-11 check digit and EAN-5 $19.99 price supplement)
        #expect(BarcodePayloadParser.convertISBN13ToISBN10("9780441172719") == "0441172717")
        #expect(BarcodePayloadParser.convertISBN10ToISBN13("0441172717") == "9780441172719")
        #expect(BarcodePayloadParser.convertISBN13ToISBN10("9780804429573") == "080442957X")
        #expect(BarcodePayloadParser.convertISBN10ToISBN13("080442957X") == "9780804429573")

        let parsedISBN = BarcodePayloadParser.parse("9780441172719 51999", symbology: .ean13)
        #expect(parsedISBN.kind == .isbnBook)
        #expect(parsedISBN.isbn13ForCatalogLookup == "9780441172719")
        let isbnMap = Dictionary(uniqueKeysWithValues: parsedISBN.allFields.map { ($0.label, $0.value) })
        #expect(isbnMap["ISBN-13"] == "9780441172719")
        #expect(isbnMap["ISBN-10"] == "0441172717")
        #expect(isbnMap["Publisher Price Add-On"] == "$19.99 USD")

        // 3. ISSN Periodical (9770378595002 -> 0378-5955, plus standalone ISSN 0378-5955)
        let parsedISSN = BarcodePayloadParser.parse("9770378595002", symbology: .ean13)
        #expect(parsedISSN.kind == .issnPeriodical)
        #expect(parsedISSN.allFields.first(where: { $0.label == "ISSN" })?.value == "0378-5955")
        #expect(BarcodePayloadParser.parse("ISSN 0378-5955", symbology: .code128).kind == .issnPeriodical)

        // 4. GS1-128 Application Identifiers (parenthesized & FNC1 + leap-year DD=00 month-end handling)
        let parsedGS1 = BarcodePayloadParser.parse("(01)09501101530003(17)280200(10)BATCH42(21)SN991", symbology: .code128)
        #expect(parsedGS1.kind == .gs1ApplicationIdentifiers)
        let gs1Map = Dictionary(uniqueKeysWithValues: parsedGS1.allFields.map { ($0.label, $0.value) })
        #expect(gs1Map["GTIN"] == "09501101530003")
        #expect(gs1Map["Expiration Date"] == "2028-02-29")
        #expect(gs1Map["Batch / Lot Number"] == "BATCH42")
        #expect(gs1Map["Serial Number"] == "SN991")

        // 5. IATA Resolution 792 Airline Boarding Pass
        let bcbp = "M1DOE/JOHN            EABC123 SFOJFKUA 0842 165Y014A0025 147"
        let parsedBCBP = BarcodePayloadParser.parse(bcbp, symbology: .aztec)
        #expect(parsedBCBP.kind == .iataBoardingPass)
        #expect(parsedBCBP.title == "UA 842 — SFO → JFK")
        let bcbpMap = Dictionary(uniqueKeysWithValues: parsedBCBP.allFields.map { ($0.label, $0.value) })
        #expect(bcbpMap["Passenger"] == "John Doe")
        #expect(bcbpMap["Booking Reference (PNR)"] == "ABC123")
        #expect(bcbpMap["Seat"] == "14A")

        // 6. vCard & 2FA OTP secret masking
        let vcard = "BEGIN:VCARD\nVERSION:3.0\nFN:Jane Appleseed\nORG:Curio Labs\nEMAIL:jane@curiodb.app\nTEL:+1-512-555-0199\nEND:VCARD"
        let parsedVCard = BarcodePayloadParser.parse(vcard, symbology: .qr)
        #expect(parsedVCard.kind == .contactCard)
        #expect(parsedVCard.title == "Jane Appleseed")

        let otp = "otpauth://totp/GitHub:jack@curiodb.app?secret=JBSWY3DPEHPK3PXP&issuer=GitHub&digits=6&period=30"
        let parsedOTP = BarcodePayloadParser.parse(otp, symbology: .qr)
        #expect(parsedOTP.kind == .otpAuthenticator)
        #expect(parsedOTP.formattedMarkdown(redactSecrets: true).contains("••••••••"))
        #expect(!parsedOTP.formattedMarkdown(redactSecrets: true).contains("JBSWY3DPEHPK3PXP"))

        // 7. Smart Collection Document creation from parsed AAMVA barcode
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-barcode-parser-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let store = try CurioVaultSessionStore(storageRootURL: tempDir, secretStore: InMemorySecretStore())
        defer { store.close() }

        let idCol = try store.createBlankCollection(name: "Credentials", isLocked: false, scheduleSync: false)
        let addressField = FieldDefinition(collectionID: idCol.id, name: "Address", kind: .address, sortOrder: 1)
        try store.saveField(addressField, scheduleSync: false)

        let createdDoc = try store.createDocumentFromParsedBarcode(
            in: idCol.id,
            payload: aamvaPayload,
            symbology: .pdf417,
            scheduleSync: false
        )
        let colFields = store.fieldsByCollection[idCol.id] ?? []
        #expect(createdDoc.primaryTitle(fields: colFields) == "John Michael Doe")
        #expect(createdDoc.values[addressField.id]?.stringValue.contains("Chicago") == true)
        let notesField = try #require(colFields.first(where: { $0.kind == .multilineText }))
        #expect(createdDoc.values[notesField.id]?.stringValue.contains("A56442901201") == true)
    }

    @MainActor
    @Test("Apple Notes title derivation ('New Note' default, first-line/words auto-title, manual override), empty-note exit cleanup, and Share-to-Note spooling")
    func appleNotesAutoTitleEmptyExitCleanupAndShareToNoteSpooling() throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-sharenote-autotitle-\(UUID().uuidString)", isDirectory: true)
        let spoolDir = tempRoot.appendingPathComponent("SpoolGroup", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let spoolKey = SymmetricKey(size: .bits256)
        let queue = WebClipSpoolQueue(overrideDirectoryURL: spoolDir, overrideSymmetricKey: spoolKey)

        let store = try CurioVaultSessionStore(
            storageRootURL: tempRoot.appendingPathComponent("Vault", isDirectory: true),
            secretStore: InMemorySecretStore()
        )
        defer { store.close() }
        _ = try store.vaultKeyManager.resolveOrCreateActiveKey()

        // 1. Brand-new blank note starts with "New Note" until text is written, and auto-deletes on exit if left empty
        let blankNote = try store.createNote(scheduleSync: false)
        #expect(store.readNotePayload(for: blankNote).title == "New Note")
        #expect(store.isNoteCompletelyEmpty(blankNote.id) == true)
        store.registerEphemeralNewNote(blankNote.id)
        let undoCountBefore = store.undoDeletedStack.count
        #expect(store.discardEphemeralNoteIfEmpty(blankNote.id, scheduleSync: false) == true)
        #expect(store.documentsByID[blankNote.id] == nil)
        #expect(store.undoDeletedStack.count == undoCountBefore)

        // 2. First line or first few words automatically becomes the title unless manually changed
        let activeNote = try store.createNote(scheduleSync: false)
        store.registerEphemeralNewNote(activeNote.id)
        #expect(store.readNotePayload(for: activeNote).title == "New Note")

        _ = try store.updateNoteContent(
            noteID: activeNote.id,
            bodyMarkdown: "# Grocery List\n- Oat milk\n- Espresso beans",
            scheduleSync: false
        )
        var hydrated = try #require(store.documentsByID[activeNote.id])
        #expect(store.readNotePayload(for: hydrated).title == "Grocery List")
        #expect(store.isNoteCompletelyEmpty(activeNote.id) == false)
        #expect(store.discardEphemeralNoteIfEmpty(activeNote.id, scheduleSync: false) == false)
        #expect(store.documentsByID[activeNote.id] != nil)

        // Editing line 1 updates the auto-derived title; long single-line paragraphs clamp cleanly at a word boundary
        let longParagraph = "We met with the industrial design team this morning to review the aluminum enclosure tolerances and thermal dissipation results for revision B"
        _ = try store.updateNoteContent(
            noteID: activeNote.id,
            bodyMarkdown: longParagraph,
            scheduleSync: false
        )
        hydrated = try #require(store.documentsByID[activeNote.id])
        let clampedTitle = store.readNotePayload(for: hydrated).title
        #expect(clampedTitle == "We met with the industrial design team this morning to")
        #expect(clampedTitle.count <= 64)

        // Deleting all body text reverts an auto-titled note back to "New Note"
        _ = try store.updateNoteContent(
            noteID: activeNote.id,
            bodyMarkdown: "",
            scheduleSync: false
        )
        hydrated = try #require(store.documentsByID[activeNote.id])
        #expect(store.readNotePayload(for: hydrated).title == "New Note")

        // Manually changing the title locks it in across subsequent body edits
        _ = try store.updateNoteContent(
            noteID: activeNote.id,
            title: "Hardware Sync Summary",
            bodyMarkdown: "First body line that should not overwrite manual title",
            isTitleManuallyCustomized: true,
            scheduleSync: false
        )
        _ = try store.updateNoteContent(
            noteID: activeNote.id,
            bodyMarkdown: "Updated first body line after manual title",
            scheduleSync: false
        )
        hydrated = try #require(store.documentsByID[activeNote.id])
        #expect(store.readNotePayload(for: hydrated).title == "Hardware Sync Summary")

        // Clearing manual title resumes deriving from the first line of the body
        _ = try store.updateNoteContent(
            noteID: activeNote.id,
            title: "",
            bodyMarkdown: "Resumed First Line Title\nSecond detail line",
            isTitleManuallyCustomized: false,
            scheduleSync: false
        )
        hydrated = try #require(store.documentsByID[activeNote.id])
        #expect(store.readNotePayload(for: hydrated).title == "Resumed First Line Title")

        // 3. ShareTargetCatalog mirrors Quick Notes + unlocked Notebooks & existing notes while excluding locked notebooks
        let readingNotebook = try store.createNotebook(name: "Reading Notes", scheduleSync: false)
        let lockedNotebook = try store.createNotebook(name: "Private Diary Vault", isLocked: true, scheduleSync: false)
        let lockedNote = try store.createNote(
            in: lockedNotebook.id,
            bodyMarkdown: "Top secret entry\nConfidential body",
            scheduleSync: false
        )

        store.syncShareTargetCatalogToSpool(queue: queue)
        let catalogFile = spoolDir.appendingPathComponent("curio_share_catalog_v1.sealed")
        let rawCatalogASCII = String(decoding: try Data(contentsOf: catalogFile), as: UTF8.self)
        #expect(!rawCatalogASCII.contains("Reading Notes"))
        #expect(!rawCatalogASCII.contains("Private Diary Vault"))
        #expect(!rawCatalogASCII.contains("Top secret entry"))

        let catalog = try #require(queue.loadShareTargetCatalog())
        #expect(catalog.noteContainers.map(\.name) == ["Quick Notes", "Reading Notes"])
        #expect(!catalog.noteContainers.contains(where: { $0.id == lockedNotebook.id }))
        #expect(catalog.existingNotes.contains(where: { $0.id == activeNote.id && $0.previewSnippet == "Second detail line" }))
        #expect(!catalog.existingNotes.contains(where: { $0.id == lockedNote.id }))

        // 4. Encrypted ShareNoteDraftPayload spool round-trip for New Note + Append to Existing Note (works offline too!)
        queue.syncOfflineModeFlag(isOffline: true)
        let samplePNG = try #require(
            BarcodeEngine.renderPNGData(payload: "https://curiodb.app/notes", symbology: .qr, targetPixelWidth: 360)
        )

        let newNoteDraft = ShareNoteDraftPayload(
            destination: .newNote(containerID: readingNotebook.id),
            bodyMarkdown: "Craft & Keep Research\n- Export markdown cleanly\n- Preserve checklist lines",
            imageDatas: [samplePNG]
        )
        try queue.enqueueNoteDraft(newNoteDraft)

        let noteSpoolDir = spoolDir.appendingPathComponent("PendingShareNotes", isDirectory: true)
        let spooledFiles = try FileManager.default.contentsOfDirectory(at: noteSpoolDir, includingPropertiesForKeys: nil)
        #expect(spooledFiles.count == 1)
        let rawSpooledASCII = String(decoding: try Data(contentsOf: spooledFiles[0]), as: UTF8.self)
        #expect(!rawSpooledASCII.contains("Craft & Keep Research"))

        let createdOutcomes = try store.drainPendingShareNoteSpool(queue: queue)
        #expect(createdOutcomes.count == 1)
        let createdOutcome = try #require(createdOutcomes.first)
        #expect(createdOutcome.appendedToExistingNote == false)
        #expect(createdOutcome.container.id == readingNotebook.id)
        let createdPayload = store.readNotePayload(for: createdOutcome.note)
        #expect(createdPayload.title == "Craft & Keep Research")
        #expect(createdPayload.bodyMarkdown.contains("- Export markdown cleanly"))
        #expect(store.noteAttachedImages(for: createdOutcome.note).count == 1)

        // Append a website link + quote + second image to that existing note
        let secondPNG = try #require(
            BarcodeEngine.renderPNGData(payload: "https://curiodb.app/learn", symbology: .qr, targetPixelWidth: 360)
        )
        let appendDraft = ShareNoteDraftPayload(
            destination: .existingNote(noteID: createdOutcome.note.id),
            bodyMarkdown: "> Simplicity is about subtracting the obvious.",
            sourceURLString: "https://curiodb.app/learn/",
            sourceTitle: "Curio Learning Guide",
            imageDatas: [secondPNG]
        )
        try queue.enqueueNoteDraft(appendDraft)

        // Attempt to target a locked note -> must refuse mutating locked note and fall back to Quick Notes
        let lockedFallbackDraft = ShareNoteDraftPayload(
            destination: .existingNote(noteID: lockedNote.id),
            bodyMarkdown: "Fallback Quick Note Line\nSafe capture"
        )
        try queue.enqueueNoteDraft(lockedFallbackDraft)

        let secondOutcomes = try store.drainPendingShareNoteSpool(queue: queue)
        #expect(secondOutcomes.count == 2)

        let appendedNote = try #require(store.documentsByID[createdOutcome.note.id])
        let appendedPayload = store.readNotePayload(for: appendedNote)
        #expect(appendedPayload.title == "Craft & Keep Research")
        #expect(appendedPayload.bodyMarkdown.contains("[Curio Learning Guide](https://curiodb.app/learn/)"))
        #expect(appendedPayload.bodyMarkdown.contains("> Simplicity is about subtracting the obvious."))
        #expect(store.noteAttachedImages(for: appendedNote).count == 2)

        let untouchedLocked = try #require(store.documentsByID[lockedNote.id])
        #expect(!store.readNotePayload(for: untouchedLocked).bodyMarkdown.contains("Fallback Quick Note Line"))
        let fallbackOutcome = try #require(secondOutcomes.last)
        #expect(fallbackOutcome.appendedToExistingNote == false)
        #expect(fallbackOutcome.container.containerKind == .quickNotesInbox)
        #expect(store.readNotePayload(for: fallbackOutcome.note).title == "Fallback Quick Note Line")
    }

    @MainActor
    @Test("Note barcode display modes (Image Only / Data Only / Image & Data), document .barcode field creation, and deleteCollection cascade safety")
    func noteBarcodeDisplayModesDocumentBarcodeFieldAndCollectionDeleteCascade() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-barcode-modes-delete-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let secrets = InMemorySecretStore()
        var targetColID = UUID()
        var survivorColID = UUID()
        var survivorDocID = UUID()
        var keepDocID = UUID()
        var singleRefFieldID = UUID()
        var multiRefFieldID = UUID()
        var groupFieldID = UUID()

        do {
            let store = try CurioVaultSessionStore(storageRootURL: tempDir, secretStore: secrets)
            defer { store.close() }

            // 1. Barcode display modes round-trip through Markdown tokens and visual canvas blocks
            let imgToken = CurioNoteMarkdownEngine.makeBarcodeEmbedToken(
                payload: "9780441172719",
                symbology: .ean13,
                displayMode: .imageOnly
            )
            let dataToken = CurioNoteMarkdownEngine.makeBarcodeEmbedToken(
                payload: "CURIO-DATA-77",
                symbology: .code128,
                displayMode: .dataOnly
            )
            let bothToken = CurioNoteMarkdownEngine.makeBarcodeEmbedToken(
                payload: "https://curiodb.app/studio",
                symbology: .qr,
                displayMode: .imageAndData
            )
            #expect(imgToken == "[[barcode:ean13|9780441172719]]")
            #expect(dataToken == "[[barcode:code128:data|CURIO-DATA-77]]")
            #expect(bothToken == "[[barcode:qr:both|https://curiodb.app/studio]]")

            let combinedMarkdown = [imgToken, dataToken, bothToken].joined(separator: "\n\n")
            let extracted = CurioNoteMarkdownEngine.extractEmbeddedBarcodes(from: combinedMarkdown)
            #expect(extracted.count == 3)
            #expect(extracted.map(\.displayMode) == [.imageOnly, .dataOnly, .imageAndData])
            #expect(extracted.map(\.symbology) == [.ean13, .code128, .qr])
            #expect(extracted.map(\.payload) == ["9780441172719", "CURIO-DATA-77", "https://curiodb.app/studio"])

            var parsedBlocks = CurioNoteBlockEngine.parse(combinedMarkdown)
            let barcodeBlocks = parsedBlocks.filter {
                if case .barcode = $0.kind { return true }
                return false
            }
            #expect(barcodeBlocks.count == 3)
            // Switch first block from .imageOnly -> .imageAndData (simulating holding on barcode image in Note)
            if let firstIdx = parsedBlocks.firstIndex(where: {
                if case .barcode(let sym, _, _) = $0.kind { return sym == .ean13 }
                return false
            }) {
                parsedBlocks[firstIdx].kind = .barcode(
                    symbology: .ean13,
                    payload: "9780441172719",
                    displayMode: .imageAndData
                )
            }
            let reserialized = CurioNoteBlockEngine.serialize(parsedBlocks)
            #expect(reserialized.contains("[[barcode:ean13:both|9780441172719]]"))
            let reparsed = CurioNoteMarkdownEngine.extractEmbeddedBarcodes(from: reserialized)
            #expect(reparsed.first?.displayMode == .imageAndData)

            // 2. createNoteWithBarcode creates a clean note with embedded barcode image token
            let notebook = try store.createNotebook(name: "Warehouse Scans", scheduleSync: false)
            let barcodeNote = try store.createNoteWithBarcode(
                in: notebook.id,
                payload: "850015648472",
                notesMarkdown: "Rack 4 · Box 12",
                symbology: .upca,
                scheduleSync: false
            )
            let barcodeNotePayload = store.readNotePayload(for: barcodeNote)
            #expect(barcodeNotePayload.title == "Rack 4 · Box 12")
            #expect(barcodeNotePayload.bodyMarkdown.contains("[[barcode:upca|850015648472]]"))
            #expect(barcodeNotePayload.bodyMarkdown.contains("Rack 4 · Box 12"))

            // 3. applyBarcodeToDocument always creates/populates a .barcode field (even when a .text ISBN field exists)
            let booksCol = try store.createBlankCollection(name: "Rare Books", isLocked: false, scheduleSync: false)
            let bookTitleF = try #require(store.fieldsByCollection[booksCol.id]?.first(where: { $0.isPrimaryTitle }))
            let isbnTextField = FieldDefinition(collectionID: booksCol.id, name: "ISBN", kind: .text, sortOrder: 1)
            try store.saveField(isbnTextField, scheduleSync: false)

            let bookDoc = try #require(
                try store.createDocument(
                    in: booksCol.id,
                    initialValues: [bookTitleF.id: .text("Dune First Edition")],
                    scheduleSync: false
                )
            )
            let updatedBookDoc = try store.applyBarcodeToDocument(
                documentID: bookDoc.id,
                payload: "9780441172719",
                symbology: .ean13,
                scheduleSync: false
            )
            let updatedBookFields = store.fieldsByCollection[booksCol.id] ?? []
            let createdBarcodeField = try #require(updatedBookFields.first(where: { $0.kind == .barcode }))
            #expect(updatedBookDoc.values[createdBarcodeField.id]?.stringValue == "9780441172719")
            #expect(updatedBookDoc.values[isbnTextField.id]?.stringValue == "9780441172719")

            // 4. deleteCollection cascades cleanly across documents, saved views, sub-collections, ephemeral notes, and inbound links
            var doomedCol = try store.createBlankCollection(name: "Vendors", isLocked: false, scheduleSync: false)
            targetColID = doomedCol.id
            let doomedTitle = try #require(store.fieldsByCollection[doomedCol.id]?.first(where: { $0.isPrimaryTitle }))
            var childCol = try store.createBlankCollection(name: "Sub-Vendors", isLocked: false, scheduleSync: false)
            childCol.parentID = doomedCol.id
            try store.updateCollection(childCol, scheduleSync: false)
            doomedCol = try #require(store.collections.first(where: { $0.id == targetColID }))

            let savedView = SavedViewDefinition(collectionID: doomedCol.id, name: "All Vendors", layout: .table)
            try store.saveSavedView(savedView, scheduleSync: false)
            #expect(store.savedViews.contains(where: { $0.id == savedView.id }))

            let vendorA = try #require(
                try store.createDocument(
                    in: doomedCol.id,
                    initialValues: [doomedTitle.id: .text("Vendor Alpha")],
                    scheduleSync: false
                )
            )
            let vendorB = try #require(
                try store.createDocument(
                    in: doomedCol.id,
                    initialValues: [doomedTitle.id: .text("Vendor Beta")],
                    scheduleSync: false
                )
            )
            store.registerEphemeralNewNote(vendorB.id)

            let survivorCol = try store.createBlankCollection(name: "Purchase Orders", isLocked: false, scheduleSync: false)
            survivorColID = survivorCol.id
            let poTitle = try #require(store.fieldsByCollection[survivorCol.id]?.first(where: { $0.isPrimaryTitle }))
            let singleRef = FieldDefinition(
                collectionID: survivorCol.id,
                name: "Primary Vendor",
                kind: .documentReference,
                sortOrder: 1,
                configuration: FieldConfiguration(targetCollectionID: doomedCol.id)
            )
            let multiRef = FieldDefinition(
                collectionID: survivorCol.id,
                name: "Backup Vendors",
                kind: .documents,
                sortOrder: 2,
                configuration: FieldConfiguration(targetCollectionID: doomedCol.id)
            )
            let groupRef = FieldDefinition(
                collectionID: survivorCol.id,
                name: "Line Links",
                kind: .group,
                sortOrder: 3
            )
            singleRefFieldID = singleRef.id
            multiRefFieldID = multiRef.id
            groupFieldID = groupRef.id
            try store.saveField(singleRef, scheduleSync: false)
            try store.saveField(multiRef, scheduleSync: false)
            try store.saveField(groupRef, scheduleSync: false)

            let keepDoc = try #require(
                try store.createDocument(
                    in: booksCol.id,
                    initialValues: [bookTitleF.id: .text("Reference Manual")],
                    scheduleSync: false
                )
            )
            keepDocID = keepDoc.id
            let poDoc = try #require(
                try store.createDocument(
                    in: survivorCol.id,
                    initialValues: [
                        poTitle.id: .text("PO-2026-104"),
                        singleRef.id: .documentRef(vendorA.id),
                        multiRef.id: .documentRefs([vendorA.id, keepDoc.id]),
                        groupRef.id: .group([.documentRef(vendorB.id), .text("Retained Group Note")])
                    ],
                    scheduleSync: false
                )
            )
            survivorDocID = poDoc.id

            try store.deleteCollection(doomedCol.id, scheduleSync: false)

            #expect(!store.collections.contains(where: { $0.id == doomedCol.id }))
            #expect(store.collections.first(where: { $0.id == childCol.id })?.parentID == nil)
            #expect(store.fieldsByCollection[doomedCol.id] == nil)
            #expect(!store.savedViews.contains(where: { $0.collectionID == doomedCol.id }))
            #expect(store.documentsByID[vendorA.id] == nil)
            #expect(store.documentsByID[vendorB.id] == nil)
            #expect(!store.ephemeralNewNoteIDs.contains(vendorB.id))

            let cleanedPO = try #require(store.documentsByID[poDoc.id])
            #expect(cleanedPO.values[singleRef.id] == nil)
            #expect(cleanedPO.values[multiRef.id] == .documentRefs([keepDoc.id]))
            #expect(cleanedPO.values[groupRef.id] == .group([.text("Retained Group Note")]))
        }

        // Reopen store to confirm deleted collection & documents stay cleanly absent from SQLite
        let reopened = try CurioVaultSessionStore(storageRootURL: tempDir, secretStore: secrets)
        defer { reopened.close() }
        #expect(!reopened.collections.contains(where: { $0.id == targetColID }))
        #expect(reopened.collections.contains(where: { $0.id == survivorColID }))
        let persistedPO = try #require(reopened.documentsByID[survivorDocID])
        #expect(persistedPO.values[singleRefFieldID] == nil)
        #expect(persistedPO.values[multiRefFieldID] == .documentRefs([keepDocID]))
        #expect(persistedPO.values[groupFieldID] != nil)
    }

    @MainActor
    @Test("ShowcasePhotoLibrary bundles real JPEG photographs, upgrades legacy synthetic .png artwork, and defaults Note containers to Apple Blue")
    func realShowcasePhotographsLegacyUpgradeAndAppleBlueDefaults() throws {
        // 1. Every mapped showcase photo resolves to a real bundled JPEG (SOI 0xFF 0xD8 0xFF)
        let uniqueFilenames = Set(ShowcasePhotoLibrary.filenameToSlug.keys)
        #expect(!uniqueFilenames.isEmpty)
        for fname in uniqueFilenames {
            let loaded = try #require(ShowcasePhotoLibrary.loadRealPhoto(forFilename: fname), "Missing real photo for \(fname)")
            #expect(loaded.resolvedFilename.hasSuffix(".jpg"))
            #expect(loaded.data.count > 8_000)
            #expect(Array(loaded.data.prefix(3)) == [0xFF, 0xD8, 0xFF])
        }

        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-real-photos-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let store = try CurioVaultSessionStore(storageRootURL: tempDir, secretStore: InMemorySecretStore())
        defer { store.close() }

        // 2. Quick Notes and Web Clips use distinct semantic accents while new Notebooks default to Apple Blue (#0088FF)
        let qn = try store.ensureQuickNotesInitialized(seedStarterNoteIfFirstTime: false, scheduleSync: false)
        #expect(qn.accentHex == CurioSemanticAccentHex.quickNotes)
        let wc = try store.ensureWebClipsCollection(scheduleSync: false)
        #expect(wc.accentHex == CurioSemanticAccentHex.webClips)
        let nb = try store.createNotebook(name: "Field Notes", scheduleSync: false)
        #expect(nb.accentHex == "#0088FF")

        // 3. Legacy synthetic .png showcase media upgrades automatically to real .jpg photograph
        let col = try store.createBlankCollection(name: "Places", isLocked: false, scheduleSync: false)
        let titleF = try #require(store.fieldsByCollection[col.id]?.first(where: { $0.isPrimaryTitle }))
        let photoF = FieldDefinition(collectionID: col.id, name: "Photo", kind: .image, sortOrder: 1, isCoverImage: true)
        try store.saveField(photoF, scheduleSync: false)

        let tinyPNG = try #require(BarcodeEngine.renderPNGData(payload: "LEGACY", symbology: .code128, targetPixelWidth: 160))
        let legacyRef = try store.mediaVault.ingestImageData(tinyPNG, originalFilename: "starter-place-ceres.png", stripMetadata: false)
        let doc = try #require(
            try store.createDocument(
                in: col.id,
                initialValues: [titleF.id: .text("Ceres Pizza"), photoF.id: .media(legacyRef)],
                scheduleSync: false
            )
        )

        let upgraded = store.upgradeLegacySyntheticShowcasePhotosIfNeeded(scheduleSync: false)
        #expect(upgraded == 1)
        let refreshedDoc = try #require(store.documentsByID[doc.id])
        if case .media(let newRef) = refreshedDoc.values[photoF.id] {
            #expect(newRef.originalFilename == "starter-place-ceres.jpg")
            #expect(newRef.sha256 != legacyRef.sha256)
        } else {
            Issue.record("Expected upgraded .media reference")
        }
        #expect(store.upgradeLegacySyntheticShowcasePhotosIfNeeded(scheduleSync: false) == 0)
    }

    @Test("First-time Decryption Key backup state and formatted recovery document remind user Curio cannot access lost content")
    func firstTimeDecryptionKeyBackupStateAndRecoveryDocument() throws {
        let suiteName = "curio-decryption-key-backup-test-\(UUID().uuidString)"
        let isolatedDefaults = try #require(UserDefaults(suiteName: suiteName))
        defer { isolatedDefaults.removePersistentDomain(forName: suiteName) }

        let policy = CurioPrivacyPolicy(defaults: isolatedDefaults)
        #expect(policy.hasAcknowledgedDecryptionKeyBackup == false)

        let vaultManager = CurioVaultKeyManager(store: InMemorySecretStore())
        #expect(vaultManager.hasKeychainProvisionedKey == false)

        let provisionedKey = try #require(try vaultManager.ensureProvisionedAndReadRecoveryKey())
        #expect(vaultManager.hasKeychainProvisionedKey == true)
        #expect(try vaultManager.ensureProvisionedAndReadRecoveryKey() == provisionedKey)

        let recoveryDoc = CurioPrivacyPolicy.formattedRecoveryKeyDocument(recoveryKey: provisionedKey)
        #expect(recoveryDoc.contains(provisionedKey))
        #expect(recoveryDoc.localizedCaseInsensitiveContains("cannot access"))
        #expect(recoveryDoc.localizedCaseInsensitiveContains("lose this Decryption Key"))

        policy.hasAcknowledgedDecryptionKeyBackup = true
        let reloadedPolicy = CurioPrivacyPolicy(defaults: isolatedDefaults)
        #expect(reloadedPolicy.hasAcknowledgedDecryptionKeyBackup == true)
    }

    @Test("moveNote, createLinkedNote, appendDocumentLinkToNote, and curio:// barcode deep-link resolution preserve links and lock boundaries")
    @MainActor
    func moveNoteLinkedNotesAndBarcodeDeepLinkResolution() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("curio-move-link-barcode-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let store = try CurioVaultSessionStore(storageRootURL: dir, secretStore: InMemorySecretStore())
        defer { store.close() }

        let quickNotes = try store.ensureQuickNotesInitialized(seedStarterNoteIfFirstTime: false, scheduleSync: false)
        let notebook = try store.createNotebook(name: "Field Research", iconName: "book.pages", accentHex: "#007AFF", scheduleSync: false)
        let places = try store.createBlankCollection(name: "Places", iconName: "fork.knife", accentHex: "#FF9500", scheduleSync: false)
        let candidateTitleField = store.fields(for: places.id).first(where: \.isPrimaryTitle)
        let titleField = try #require(candidateTitleField)
        let createdDoc = try store.createDocument(
            in: places.id,
            initialValues: [titleField.id: .text("Ceres Pizza")],
            scheduleSync: false
        )
        let doc = try #require(createdDoc)

        // 1. Deep-link barcode resolution (both full UUID and shortID)
        let deepLinkUUID = BarcodeEngine.makeCurioDocumentDeepLink(documentID: doc.id, collectionID: places.id)
        #expect(store.resolveBarcodeOrDeepLinkMatchingDocuments(deepLinkUUID).map(\.id) == [doc.id])
        #expect(store.resolveBarcodeOrDeepLinkMatchingDocuments("curio://open?id=\(doc.shortID)").map(\.id) == [doc.id])

        // 2. Create a linked note directly inside a specific Notebook & move it back to Quick Notes
        let linkedNote = try store.createLinkedNote(for: doc.id, in: notebook.id, scheduleSync: false)
        #expect(linkedNote.collectionID == notebook.id)
        #expect(store.notesMentioningDocument(doc.id).map(\.id).contains(linkedNote.id))

        let movedNote = try store.moveNote(linkedNote.id, toContainerID: quickNotes.id, scheduleSync: false)
        #expect(movedNote.id == linkedNote.id)
        #expect(movedNote.shortID == linkedNote.shortID)
        #expect(movedNote.collectionID == quickNotes.id)
        #expect(store.totalDocumentCount(in: notebook.id) == 0)
        #expect(store.totalDocumentCount(in: quickNotes.id) == 1)
        #expect(store.notesMentioningDocument(doc.id).map(\.id).contains(movedNote.id))

        // 3. Append a document link into an existing note
        let secondNote = try store.createNote(in: notebook.id, title: "NYC Spots", bodyMarkdown: "Weekend list", scheduleSync: false)
        let updatedSecond = try store.appendDocumentLinkToNote(noteID: secondNote.id, targetDocumentID: doc.id, scheduleSync: false)
        let secondPayload = store.readNotePayload(for: updatedSecond)
        #expect(secondPayload.bodyMarkdown.contains(doc.shortID))
        #expect(secondPayload.linkedDocumentIDs.contains(doc.id))
    }

    @Test("All built-in templates, onboarding interests, and semantic system accents align to canonical Curio swatches")
    func canonicalPaletteAndSemanticAccentsStayAlignedAcrossTemplatesOnboardingAndContainers() {
        let canonicalHexes = Set(CurioCollectionIcons.swatches.map { $0.hex.uppercased() })
        #expect(canonicalHexes.count == 12)

        for template in BuiltInTemplates.all {
            #expect(
                canonicalHexes.contains(template.accentHex.uppercased()),
                "Built-in template '\(template.name)' used off-palette hex \(template.accentHex)"
            )
        }

        for interest in CurioOnboardingInterest.allCases {
            #expect(
                canonicalHexes.contains(interest.accentHex.uppercased()),
                "Onboarding interest '\(interest.pickerTitle)' used off-palette hex \(interest.accentHex)"
            )
        }

        let semanticAccents = [
            CurioSemanticAccentHex.pinned,
            CurioSemanticAccentHex.webClips,
            CurioSemanticAccentHex.quickNotes,
            CurioSemanticAccentHex.barcodeStudio,
            CurioSemanticAccentHex.spreadsheets,
            CurioSemanticAccentHex.automation,
            CurioSemanticAccentHex.catalog,
            CurioSemanticAccentHex.lists,
            CurioSemanticAccentHex.privacyAndSecurity,
            CurioSemanticAccentHex.storage,
            CurioSemanticAccentHex.curioPro,
            CurioSemanticAccentHex.helpNeutral
        ]
        for hex in semanticAccents {
            #expect(canonicalHexes.contains(hex.uppercased()), "Semantic accent \(hex) must belong to canonical swatches")
        }
    }

    @Test("Step 4A Live Document Preview Cards resolve live fields, scrub secrets, enforce SEC-02/SEC-06, and index backlinks")
    @MainActor
    func noteLiveDocumentPreviewCardsEnforceSecurityBacklinksAndLiveFields() throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-note-doc-preview-cards-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let store = try CurioVaultSessionStore(storageRootURL: dir, secretStore: InMemorySecretStore())
        defer { store.close() }

        let recoveryKey = try #require(try store.vaultKeyManager.ensureProvisionedAndReadRecoveryKey())
        let quickNotes = try store.ensureQuickNotesInitialized(seedStarterNoteIfFirstTime: false, scheduleSync: false)
        let lockedNotebook = try store.createNotebook(name: "Encrypted Journal", isLocked: true, scheduleSync: false)

        // 1. Unlocked collection with card/table fields + a secret field that MUST NEVER appear in preview cards
        let gearCol = try store.createBlankCollection(name: "Camera Gear", iconName: "camera", accentHex: "#007AFF", isLocked: false, scheduleSync: false)
        let rawGearTitleF = store.fields(for: gearCol.id).first(where: \.isPrimaryTitle)
        let titleF = try #require(rawGearTitleF)
        let mountF = FieldDefinition(collectionID: gearCol.id, name: "Mount", kind: .text, sortOrder: 1, showInTable: true, showInCard: true)
        let priceF = FieldDefinition(collectionID: gearCol.id, name: "Value", kind: .currency, sortOrder: 2, showInTable: true, showInCard: true)
        let statusF = FieldDefinition(
            collectionID: gearCol.id,
            name: "Status",
            kind: .select,
            sortOrder: 3,
            showInTable: false,
            showInCard: false,
            configuration: FieldConfiguration(inlineOptions: [PicklistOption(name: "In Kit", colorHex: "#34C759")])
        )
        let extraF = FieldDefinition(collectionID: gearCol.id, name: "Serial", kind: .text, sortOrder: 4, showInTable: false, showInCard: false)
        let secretPinF = FieldDefinition(collectionID: gearCol.id, name: "Locker PIN", kind: .secret, sortOrder: 5, showInTable: true, showInCard: true)
        for f in [mountF, priceF, statusF, extraF, secretPinF] {
            try store.saveField(f, scheduleSync: false)
        }

        let cameraDoc = try store.createDocumentWithNamedFields(
            in: gearCol.id,
            primaryTitle: "Leica Q3",
            namedFields: [
                "Mount": "Fixed 28mm Summilux",
                "Value": "5995",
                "Status": "In Kit",
                "Serial": "SN-559102",
                "Locker PIN": "9942-SECRET"
            ],
            allowSecretFields: true
        )

        let cardRef = store.makeDocumentCardRef(for: cameraDoc, inNoteContainerID: quickNotes.id)
        #expect(cardRef.isRedactedProtected == false)
        #expect(cardRef.serializedBlockToken == "[[card:Leica Q3|\(cameraDoc.shortID)]]")

        // 2. Canvas block parse + serialize round-trip
        let markdown = """
        # Shoot Packing List

        Bring primary body:

        \(cardRef.serializedBlockToken)

        Don't forget spare batteries.
        """
        let blocks = CurioNoteBlockEngine.parse(markdown)
        #expect(blocks.contains(where: {
            if case .documentCard(let parsed) = $0.kind {
                return parsed == cardRef
            }
            return false
        }))
        #expect(CurioNoteBlockEngine.serialize(blocks) == markdown)

        // 3. Save Note with [[card:...]] and verify backlinks + live field previews + live rename reflection
        let note = try store.createNote(in: quickNotes.id, bodyMarkdown: markdown, scheduleSync: false)
        #expect(store.notesMentioningDocument(cameraDoc.id).map(\.id) == [note.id])

        let preview1 = store.resolveNoteDocumentCardPreview(cardRef, maxFieldCount: 3)
        if case .resolved(let docID, let colID, _, let resolvedTitle, let colName, _, _, _, _, let fields, _) = preview1 {
            #expect(docID == cameraDoc.id)
            #expect(colID == gearCol.id)
            #expect(resolvedTitle == "Leica Q3")
            #expect(colName == "Camera Gear")
            #expect(fields.count == 3)
            #expect(fields[0].label == "Mount")
            #expect(fields[0].valueText == "Fixed 28mm Summilux")
            #expect(fields[1].label == "Value")
            #expect(!fields.contains(where: { $0.label == "Locker PIN" || $0.valueText.contains("9942") }))
        } else {
            Issue.record("Expected .resolved preview state for unlocked document")
        }

        // Mutating the underlying document immediately updates live card resolution without rewriting Note markdown
        try store.updateDocumentValue(docID: cameraDoc.id, fieldID: titleF.id, value: .text("Leica Q3 43"), scheduleSync: false)
        if case .resolved(_, _, _, let updatedTitle, _, _, _, _, _, _, _) = store.resolveNoteDocumentCardPreview(cardRef) {
            #expect(updatedTitle == "Leica Q3 43")
        } else {
            Issue.record("Expected live title update on card resolution")
        }

        // 4. SEC-06 + SEC-02: Referencing a document in a LOCKED collection from an UNLOCKED Note redacts plaintext title on disk
        let vaultCol = try store.createBlankCollection(name: "Legal Vault", isLocked: true, scheduleSync: false)
        let rawVaultTitleF = store.fields(for: vaultCol.id).first(where: \.isPrimaryTitle)
        let vaultTitleF = try #require(rawVaultTitleF)
        let createdSecret = try store.createDocument(
            in: vaultCol.id,
            initialValues: [vaultTitleF.id: .text("Project Apollo Term Sheet")],
            scheduleSync: false
        )
        let secretContract = try #require(createdSecret)

        let redactedCardRef = store.makeDocumentCardRef(for: secretContract, inNoteContainerID: quickNotes.id)
        #expect(redactedCardRef.isRedactedProtected == true)
        #expect(redactedCardRef.serializedBlockToken == "[[card:doc:\(secretContract.shortID)]]")
        #expect(!redactedCardRef.serializedBlockToken.contains("Apollo"))

        // Inside an encrypted/locked Notebook, title hint is allowed inside the encrypted boundary
        let lockedNoteCardRef = store.makeDocumentCardRef(for: secretContract, inNoteContainerID: lockedNotebook.id)
        #expect(lockedNoteCardRef.isRedactedProtected == false)

        // Lock protected collections -> SEC-02 MUST return .lockedVault with zero leaked title or field values
        _ = store.lockAllProtectedCollections()
        let lockedPreview = store.resolveNoteDocumentCardPreview(redactedCardRef)
        if case .lockedVault(let lockedColID, let lockedColName, _) = lockedPreview {
            #expect(lockedColID == vaultCol.id)
            #expect(lockedColName == "Legal Vault")
        } else {
            Issue.record("Expected .lockedVault state when target collection is locked")
        }

        // Unlock -> immediately resolves live title
        try store.unlockVaultWithPassphraseOrKey(recoveryKey, targetCollectionID: vaultCol.id)
        if case .resolved(_, _, _, let unlockedTitle, _, _, _, _, _, _, _) = store.resolveNoteDocumentCardPreview(redactedCardRef) {
            #expect(unlockedTitle == "Project Apollo Term Sheet")
        } else {
            Issue.record("Expected .resolved state once target collection is unlocked")
        }
    }

    @Test("Step 4B Embedded Filtered Collection Views parse round-trip, evaluate Saved Views + inline filters, redact secrets, and enforce SEC-02")
    @MainActor
    func noteEmbeddedCollectionViewsEvaluateSavedViewsFiltersSecretsAndVaultLock() throws {
        let rootURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-step4b-embedded-views-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: rootURL) }

        let store = try CurioVaultSessionStore(storageRootURL: rootURL, secretStore: InMemorySecretStore())
        defer { store.close() }

        let recoveryKey = try #require(try store.vaultKeyManager.ensureProvisionedAndReadRecoveryKey())

        let vendorsCol = try store.createBlankCollection(
            name: "Vendors",
            iconName: "shippingbox",
            accentHex: "#FF9500",
            isLocked: true,
            scheduleSync: false
        )
        let rawTitleField = store.fields(for: vendorsCol.id).first(where: \.isPrimaryTitle)
        let titleField = try #require(rawTitleField)
        let statusField = FieldDefinition(
            collectionID: vendorsCol.id,
            name: "Status",
            kind: .text,
            sortOrder: 1,
            showInTable: true,
            showInCard: true
        )
        let cityField = FieldDefinition(
            collectionID: vendorsCol.id,
            name: "City",
            kind: .text,
            sortOrder: 2,
            showInTable: true,
            showInCard: true
        )
        let secretField = FieldDefinition(
            collectionID: vendorsCol.id,
            name: "Account PIN",
            kind: .secret,
            sortOrder: 3,
            showInTable: true,
            showInCard: true
        )
        for f in [statusField, cityField, secretField] {
            try store.saveField(f, scheduleSync: false)
        }

        _ = try store.createDocumentWithNamedFields(
            in: vendorsCol.id,
            primaryTitle: "Acme Roasting Co",
            namedFields: [
                "Status": "Active",
                "City": "Portland",
                "Account PIN": "PIN-9911"
            ],
            allowSecretFields: true
        )
        _ = try store.createDocumentWithNamedFields(
            in: vendorsCol.id,
            primaryTitle: "Bluebird Ceramics",
            namedFields: [
                "Status": "Active",
                "City": "Seattle",
                "Account PIN": "PIN-8822"
            ],
            allowSecretFields: true
        )
        _ = try store.createDocumentWithNamedFields(
            in: vendorsCol.id,
            primaryTitle: "Cascade Packaging",
            namedFields: [
                "Status": "Paused",
                "City": "Portland",
                "Account PIN": "PIN-7733"
            ],
            allowSecretFields: true
        )

        let activeSavedView = SavedViewDefinition(
            collectionID: vendorsCol.id,
            name: "Active Vendors",
            iconName: "checkmark.circle",
            layout: .table,
            sortFieldID: titleField.id,
            sortAscending: true,
            matchAllFilters: true,
            filters: [
                FilterRule(fieldID: statusField.id, op: .equals, operand: "Active")
            ]
        )
        try store.saveSavedView(activeSavedView, scheduleSync: false)

        // 1. Block Engine parse/serialize round-trip & clean preview stripping
        let ref = CurioNoteEmbeddedViewRef(
            collectionID: vendorsCol.id,
            savedViewID: activeSavedView.id,
            displayStyle: .table,
            rowLimit: 5,
            filterQuery: "Seattle"
        )
        let markdown = """
        Supplier review notes:

        \(ref.serializedBlockToken)

        Follow up next Tuesday.
        """
        let parsedBlocks = CurioNoteBlockEngine.parse(markdown)
        #expect(parsedBlocks.count == 3)
        if case .collectionView(let parsedRef) = parsedBlocks[1].kind {
            #expect(parsedRef == ref)
        } else {
            Issue.record("Expected middle block to parse as .collectionView")
        }
        #expect(CurioNoteBlockEngine.serialize(parsedBlocks) == markdown)
        let cleanedPreview = CurioNoteMarkdownEngine.cleanListDisplayPreview(from: markdown)
        #expect(!cleanedPreview.contains("[[view:"))
        #expect(!cleanedPreview.contains(vendorsCol.id.uuidString))

        // 2. Saved View + inline filterQuery evaluation & zero secret field leakage
        let filteredResolution = store.resolveNoteEmbeddedView(ref, maxColumnCount: 3)
        if case .resolved(
            let resolvedColID,
            _,
            _,
            _,
            let resolvedSavedViewID,
            let resolvedSavedViewName,
            let availableViews,
            let totalMatching,
            let columns,
            let rows
        ) = filteredResolution {
            #expect(resolvedColID == vendorsCol.id)
            #expect(resolvedSavedViewID == activeSavedView.id)
            #expect(resolvedSavedViewName == "Active Vendors")
            #expect(availableViews.count == 1)
            #expect(totalMatching == 1)
            #expect(rows.map { $0.title } == ["Bluebird Ceramics"])
            #expect(!columns.contains(where: { $0.name == "Account PIN" }))
            #expect(columns.map { $0.name } == ["Status", "City"])
            #expect(!rows[0].cellValues.values.contains(where: { $0.contains("PIN-") }))
            #expect(!rows[0].fieldPreviews.contains(where: { $0.valueText.contains("PIN-") }))
        } else {
            Issue.record("Expected .resolved embedded view state")
        }

        // 3. Searching by secret PIN in inline filterQuery MUST NOT match (zero side-channel leakage!)
        var secretProbeRef = ref
        secretProbeRef.filterQuery = "PIN-8822"
        if case .resolved(_, _, _, _, _, _, _, let secretMatchCount, _, let secretRows) = store.resolveNoteEmbeddedView(secretProbeRef) {
            #expect(secretMatchCount == 0)
            #expect(secretRows.isEmpty)
        } else {
            Issue.record("Expected .resolved empty result for secret probe filter")
        }

        // 4. SEC-02: Locking protected collections immediately returns .lockedVault
        _ = store.lockAllProtectedCollections()
        if case .lockedVault(let lockedID, let lockedName) = store.resolveNoteEmbeddedView(ref) {
            #expect(lockedID == vendorsCol.id)
            #expect(lockedName == "Vendors")
        } else {
            Issue.record("Expected .lockedVault when target collection is locked")
        }

        // Unlocking restores live resolution
        try store.unlockVaultWithPassphraseOrKey(recoveryKey, targetCollectionID: vendorsCol.id)
        var unfilteredSavedViewRef = ref
        unfilteredSavedViewRef.filterQuery = ""
        if case .resolved(_, _, _, _, _, _, _, let activeCount, _, let activeRows) = store.resolveNoteEmbeddedView(unfilteredSavedViewRef) {
            #expect(activeCount == 2)
            #expect(activeRows.map { $0.title } == ["Acme Roasting Co", "Bluebird Ceramics"])
        } else {
            Issue.record("Expected .resolved with 2 Active Vendors after unlock")
        }
    }

    @MainActor
    @Test("Step 4C Note Selection-to-Document promotion & Linked Note Pages map fields, block secrets, and enforce SEC-02/SEC-06")
    func noteSelectionPromotionAndLinkedNotePagesMapFieldsEnforceSecurityAndBacklinks() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-step4c-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let store = try CurioVaultSessionStore(storageRootURL: tempDir, secretStore: InMemorySecretStore())
        defer { store.close() }

        let rawRecoveryKey = try store.vaultKeyManager.ensureProvisionedAndReadRecoveryKey()
        let recoveryKey = try #require(rawRecoveryKey)

        // 1. Selection analyzer strips checklist/heading markers & extracts Key: Value pairs + body notes
        #expect(
            CurioNoteSelectionPromotionEngine.analyze(
                CurioNoteSelectionSlice(
                    paragraphBlockID: UUID(),
                    beforeMarkdown: "",
                    selectedPlainText: "   \n  ",
                    selectedMarkdown: "   \n  ",
                    afterMarkdown: ""
                )
            ) == nil
        )

        let paraID = UUID()
        let rawSelection = """
        ○ Buy AeroPress XL
        Brand: AeroPress
        Price: 49.95
        API Key: SECRET-DO-NOT-WRITE
        Includes 20oz carafe and paper filters.
        """
        let slice = CurioNoteSelectionSlice(
            paragraphBlockID: paraID,
            beforeMarkdown: "Morning gear list:\n",
            selectedPlainText: rawSelection,
            selectedMarkdown: rawSelection,
            afterMarkdown: "\n○ Order burr grinder"
        )
        let analyzedOpt = CurioNoteSelectionPromotionEngine.analyze(slice)
        let analyzed = try #require(analyzedOpt)
        #expect(analyzed.suggestedTitle == "Buy AeroPress XL")
        #expect(analyzed.detectedKeyValues["Brand"] == "AeroPress")
        #expect(analyzed.detectedKeyValues["Price"] == "49.95")
        #expect(analyzed.detectedKeyValues["API Key"] == "SECRET-DO-NOT-WRITE")
        #expect(analyzed.bodyNotes == "Includes 20oz carafe and paper filters.")

        // 2. Promote into an unlocked collection with Brand, Price, Notes (multilineText), and API Key (.secret)
        let gearCol = try store.createBlankCollection(
            name: "Coffee Gear",
            iconName: "cup.and.saucer.fill",
            accentHex: "#C77D3B"
        )
        let brandField = FieldDefinition(
            collectionID: gearCol.id,
            name: "Brand",
            kind: .text,
            sortOrder: 1
        )
        try store.saveField(brandField)

        let priceField = FieldDefinition(
            collectionID: gearCol.id,
            name: "Price",
            kind: .currency,
            sortOrder: 2
        )
        try store.saveField(priceField)

        let notesField = FieldDefinition(
            collectionID: gearCol.id,
            name: "Notes",
            kind: .multilineText,
            sortOrder: 3
        )
        try store.saveField(notesField)

        let secretField = FieldDefinition(
            collectionID: gearCol.id,
            name: "API Key",
            kind: .secret,
            sortOrder: 4
        )
        try store.saveField(secretField)

        let seedQuickNote = try store.createNote(in: nil, title: "Scratchpad", bodyMarkdown: rawSelection, scheduleSync: false)
        let quickNotesID = seedQuickNote.collectionID
        let promoted = try store.promoteNoteSelectionToDocument(
            analysis: analyzed,
            inNoteContainerID: quickNotesID,
            targetCollectionID: gearCol.id,
            replacementMode: .inlineLink
        )

        let rawTitleField = store.fields(for: gearCol.id).first(where: \.isPrimaryTitle)
        let titleField = try #require(rawTitleField)
        #expect(promoted.createdDocument.values[titleField.id]?.stringValue == "Buy AeroPress XL")
        #expect(promoted.createdDocument.values[brandField.id]?.stringValue == "AeroPress")
        #expect(promoted.createdDocument.values[priceField.id]?.numericValue == 49.95)
        let notesText = promoted.createdDocument.values[notesField.id]?.stringValue ?? ""
        #expect(notesText == "Includes 20oz carafe and paper filters.")
        // Secret fields MUST never be populated OR spilled into plaintext Notes by note-to-document promotion
        #expect(promoted.createdDocument.values[secretField.id] == nil)
        #expect(!notesText.contains("SECRET-DO-NOT-WRITE"))
        #expect(promoted.inlineToken == "[[Buy AeroPress XL|\(promoted.createdDocument.shortID)]]")
        #expect(promoted.replacementBlockKinds.count == 1)

        // Verify `.previewCard` replacement splits cleanly into [paragraph(before), documentCard, paragraph(after)]
        let cardBlocks = CurioNoteSelectionPromotionEngine.replacementBlockKinds(
            for: analyzed,
            mode: .previewCard,
            inlineToken: promoted.inlineToken,
            cardRef: promoted.cardRef
        )
        #expect(cardBlocks.count == 3)
        if case .documentCard(let cardRef) = cardBlocks[1] {
            #expect(cardRef.qualifier == promoted.createdDocument.shortID)
            #expect(cardRef.fallbackTitle == "Buy AeroPress XL")
        } else {
            Issue.record("Expected .documentCard as middle block")
        }

        // 3. Linked Note Page creation with `embedPreviewCard: true` creates live preview card + instant backlink
        let linkedPage = try store.createLinkedNote(
            for: promoted.createdDocument.id,
            embedPreviewCard: true,
            scheduleSync: false
        )
        let linkedPayload = store.readNotePayload(for: linkedPage)
        #expect(linkedPayload.bodyMarkdown.contains("[[card:Buy AeroPress XL|\(promoted.createdDocument.shortID)]]"))
        #expect(store.notesMentioningDocument(promoted.createdDocument.id).contains(where: { $0.id == linkedPage.id }))

        // 4. SEC-06 & SEC-02 on Protected Collection:
        // Promoting from unlocked Quick Notes into an unlocked Protected Collection redacts plaintext title in note token
        var vaultCol = try store.createBlankCollection(
            name: "Private Contracts",
            iconName: "lock.doc.fill",
            accentHex: "#4F46E5"
        )
        vaultCol.isLocked = true
        try store.updateCollection(vaultCol)
        try store.unlockVaultWithPassphraseOrKey(recoveryKey, targetCollectionID: vaultCol.id)

        let secretExcerptSlice = CurioNoteSelectionSlice(
            paragraphBlockID: UUID(),
            beforeMarkdown: "",
            selectedPlainText: "Confidential Merger Term Sheet",
            selectedMarkdown: "Confidential Merger Term Sheet",
            afterMarkdown: ""
        )
        let secretAnalysisOpt = CurioNoteSelectionPromotionEngine.analyze(secretExcerptSlice)
        let secretAnalysis = try #require(secretAnalysisOpt)
        let protectedPromoted = try store.promoteNoteSelectionToDocument(
            analysis: secretAnalysis,
            inNoteContainerID: quickNotesID,
            targetCollectionID: vaultCol.id,
            replacementMode: .previewCard
        )
        #expect(!protectedPromoted.inlineToken.contains("Confidential Merger Term Sheet"))
        #expect(protectedPromoted.cardRef.serializedBlockToken == "[[card:doc:\(protectedPromoted.createdDocument.shortID)]]")

        // SEC-06 on `createLinkedNote(embedPreviewCard: true)` when falling back to unlocked Quick Notes
        let protectedLinkedNote = try store.createLinkedNote(
            for: protectedPromoted.createdDocument.id,
            embedPreviewCard: true,
            scheduleSync: false
        )
        let protectedNotePayload = store.readNotePayload(for: protectedLinkedNote)
        #expect(!protectedNotePayload.title.contains("Confidential Merger Term Sheet"))
        #expect(!protectedNotePayload.bodyMarkdown.contains("Confidential Merger Term Sheet"))
        #expect(protectedNotePayload.bodyMarkdown.contains("[[card:doc:\(protectedPromoted.createdDocument.shortID)]]"))

        // SEC-02: Locking protected collection rejects promotion with CurioSecurityError.vaultLocked
        _ = store.lockAllProtectedCollections()
        #expect(throws: CurioSecurityError.vaultLocked) {
            _ = try store.promoteNoteSelectionToDocument(
                analysis: secretAnalysis,
                inNoteContainerID: quickNotesID,
                targetCollectionID: vaultCol.id,
                replacementMode: .inlineLink
            )
        }
    }

    @MainActor
    @Test("Unified Structured Fields + Rich Markdown & Checklist Page Body persistence, FTS5, vault encryption, and promotion fallback")
    func unifiedPageBodyMarkdownAndChecklistsEndToEnd() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-pagebody-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let secretStore = InMemorySecretStore()
        var store: CurioVaultSessionStore? = try CurioVaultSessionStore(storageRootURL: tempDir, secretStore: secretStore)
        defer { store?.close() }
        let s = try #require(store)

        let rawRecoveryKey = try s.vaultKeyManager.ensureProvisionedAndReadRecoveryKey()
        let recoveryKey = try #require(rawRecoveryKey)

        // 1. Unlocked collection item with structured fields + rich Markdown & checklist Page Body
        let tripsCol = try s.createBlankCollection(
            name: "Trips",
            iconName: "airplane",
            accentHex: "#0A84FF"
        )
        let budgetField = FieldDefinition(
            collectionID: tripsCol.id,
            name: "Budget",
            kind: .currency,
            sortOrder: 1
        )
        try s.saveField(budgetField)

        let titleFieldOpt = s.fields(for: tripsCol.id).first { $0.isPrimaryTitle }
        let titleField = try #require(titleFieldOpt)
        let createdKyoto = try s.createDocument(
            in: tripsCol.id,
            initialValues: [
                titleField.id: .text("Kyoto Autumn Trip"),
                budgetField.id: .currency(2850)
            ],
            scheduleSync: false
        )
        let kyotoDoc = try #require(createdKyoto)

        let initialBody = """
        ## Packing Checklist
        - [ ] Passport & JR Pass voucher
        - [x] Universal USB-C travel adapter
        > Reserve Arashiyama bamboo grove early morning slot.
        """
        let updatedBodyOpt = try s.updateDocumentPageBody(initialBody, for: kyotoDoc.id, scheduleSync: false)
        let withBody = try #require(updatedBodyOpt)
        #expect(withBody.hasPageBody == true)
        #expect(withBody.normalizedPageBodyMarkdown == initialBody)

        // Checklist toggling mutates pageBodyMarkdown in-place while preserving structured fields
        let toggledOpt = try s.toggleDocumentPageBodyChecklist(lineIndex: 1, for: kyotoDoc.id, scheduleSync: false)
        let toggled = try #require(toggledOpt)
        #expect(toggled.normalizedPageBodyMarkdown?.contains("- [x] Passport & JR Pass voucher") == true)
        #expect(toggled.values[budgetField.id]?.numericValue == 2850)

        // FTS5 indexes unlocked pageBodyMarkdown
        let ftsHits = try s.database.searchDocumentIDsFTS(query: "Arashiyama", collectionID: tripsCol.id)
        #expect(ftsHits.contains(kyotoDoc.id))

        // Summary text, JSON export, and Duplicate preserve pageBodyMarkdown
        #expect(s.formattedDocumentSummaryText(for: toggled).contains("Arashiyama"))
        #expect(s.documentJSONString(for: toggled).contains("pageBodyMarkdown"))
        let duplicatedOpt = try s.duplicateDocument(docID: kyotoDoc.id, scheduleSync: false)
        let duplicated = try #require(duplicatedOpt)
        #expect(duplicated.normalizedPageBodyMarkdown == toggled.normalizedPageBodyMarkdown)

        // Note promotion into a collection WITHOUT a dedicated Notes field preserves remaining prose in pageBodyMarkdown
        let promoRaw = """
        Tokyo Extension
        Budget: 950
        - [ ] Book Shinkansen seat
        - [ ] TeamLab Planets tickets
        """
        let promoAnalysisOpt = CurioNoteSelectionPromotionEngine.analyze(
            CurioNoteSelectionSlice(
                paragraphBlockID: UUID(),
                beforeMarkdown: "",
                selectedPlainText: promoRaw,
                selectedMarkdown: promoRaw,
                afterMarkdown: ""
            )
        )
        let promoAnalysis = try #require(promoAnalysisOpt)
        let promoted = try s.promoteNoteSelectionToDocument(
            analysis: promoAnalysis,
            inNoteContainerID: nil,
            targetCollectionID: tripsCol.id
        )
        #expect(promoted.createdDocument.values[budgetField.id]?.numericValue == 950)
        #expect(promoted.createdDocument.normalizedPageBodyMarkdown?.contains("Book Shinkansen seat") == true)

        // 2. Protected Collection (`SEC-20` & `SEC-02`): pageBodyMarkdown is AES-GCM encrypted at rest, NULL in plaintext column, and omitted from FTS5
        var vaultCol = try s.createBlankCollection(
            name: "Classified Dossiers",
            iconName: "lock.shield",
            accentHex: "#5E5CE6"
        )
        vaultCol.isLocked = true
        try s.updateCollection(vaultCol)
        try s.unlockVaultWithPassphraseOrKey(recoveryKey, targetCollectionID: vaultCol.id)

        let vaultTitleFieldOpt = s.fields(for: vaultCol.id).first { $0.isPrimaryTitle }
        let vaultTitleField = try #require(vaultTitleFieldOpt)
        let createdSecretDoc = try s.createDocument(
            in: vaultCol.id,
            initialValues: [vaultTitleField.id: .text("Project Nightfall")],
            scheduleSync: false
        )
        let secretDoc = try #require(createdSecretDoc)
        _ = try s.updateDocumentPageBody("TOPSECRET_CODENAME_ORION\n- [ ] Rotate hardware keys", for: secretDoc.id, scheduleSync: false)

        // FTS5 MUST NOT index locked collection pageBodyMarkdown
        #expect(try s.database.searchDocumentIDsFTS(query: "TOPSECRET_CODENAME_ORION", collectionID: nil).isEmpty)

        // Locking collection purges pageBodyMarkdown from in-memory DocumentRecord
        _ = s.lockAllProtectedCollections()
        #expect(s.documentsByID[secretDoc.id]?.pageBodyMarkdown == nil)

        // Reopen store from disk: unlocked item hydrates pageBodyMarkdown immediately; locked item stays nil until unlocked
        s.close()
        store = nil

        let reopened = try CurioVaultSessionStore(storageRootURL: tempDir, secretStore: secretStore)
        store = reopened
        #expect(reopened.documentsByID[kyotoDoc.id]?.normalizedPageBodyMarkdown?.contains("- [x] Passport & JR Pass voucher") == true)
        #expect(reopened.documentsByID[secretDoc.id]?.pageBodyMarkdown == nil)

        try reopened.unlockVaultWithPassphraseOrKey(recoveryKey, targetCollectionID: vaultCol.id)
        #expect(reopened.documentsByID[secretDoc.id]?.normalizedPageBodyMarkdown?.contains("TOPSECRET_CODENAME_ORION") == true)
    }
}
