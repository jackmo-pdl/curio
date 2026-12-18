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
        #expect(blocks.contains { if case .barcode(let sym, let payload) = $0.kind { return sym == .code128 && payload == "CURIO-NOTE-42" } else { return false } })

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
        #expect(SavedBarcodeItem.suggestedTitle(for: "9780441172719", symbology: .ean13) == "Book · 9780441172719")
        #expect(SavedBarcodeItem.suggestedTitle(for: "850015648472", symbology: .upca) == "Product · 850015648472")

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

        // Reopen store to verify atomic JSON persistence and deletion
        let reopened = try CurioVaultSessionStore(storageRootURL: tempDir, secretStore: secrets)
        defer { reopened.close() }
        let loaded = reopened.loadSavedBarcodes()
        #expect(loaded.count == 2)
        let audited = try #require(loaded.first(where: { $0.payload == "SHELF-A1-0042" }))
        #expect(audited.title == "Warehouse Shelf A1 (Audited)")
        try reopened.deleteSavedBarcode(id: audited.id)
        #expect(reopened.loadSavedBarcodes().count == 1)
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
        #expect(parsedAAMVA.title == "John Michael Doe · IL ID")
        #expect(SavedBarcodeItem.suggestedTitle(for: aamvaPayload, symbology: .pdf417) == "John Michael Doe · IL ID")

        let aamvaMap = Dictionary(uniqueKeysWithValues: parsedAAMVA.allFields.map { ($0.label, $0.value) })
        #expect(aamvaMap["Full Name"] == "John Michael Doe")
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
        #expect(parsedBCBP.title == "UA 842 · SFO → JFK")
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
}
