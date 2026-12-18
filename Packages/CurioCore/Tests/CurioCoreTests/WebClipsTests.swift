import CoreGraphics
import CryptoKit
import Foundation
import ImageIO
import Testing
@testable import CurioCore

@Suite("Web Clips Metadata, Encrypted Spool & Relational Linking Suite")
struct WebClipsTests {

    @Test("WebClipMetadataParser extracts OpenGraph tags, decodes HTML entities, blocks non-HTTPS/private og:image URLs, and gates network on Offline Mode")
    func metadataParsingAndOfflineAirGapGate() async throws {
        let html = """
        <!doctype html>
        <html>
        <head>
            <title>Fallback &amp; Title</title>
            <meta property="og:title" content="Designing Fluid Interfaces &mdash; Apple&#39;s Craft" />
            <meta property="og:site_name" content="Developer Notes" />
            <meta name="description" content="Selected highlights &amp; geometric springs." />
            <meta property="og:image" content="/assets/hero-card.jpg" />
        </head>
        <body><p>Body</p></body>
        </html>
        """
        let baseURL = URL(string: "https://www.example.org/articles/fluid-ui")!
        let parsed = WebClipMetadataParser.parseHTML(html, baseURL: baseURL)

        #expect(parsed.title == "Designing Fluid Interfaces — Apple's Craft")
        #expect(parsed.siteName == "Developer Notes")
        #expect(parsed.descriptionText == "Selected highlights & geometric springs.")
        #expect(parsed.previewImageURL?.absoluteString == "https://www.example.org/assets/hero-card.jpg")

        // Verify SSRF / plaintext HTTP og:image URLs are stripped during parsing
        let unsafeHTML = """
        <html><head>
            <meta property="og:title" content="Unsafe Preview" />
            <meta property="og:image" content="http://127.0.0.1:8080/internal.png" />
        </head></html>
        """
        let unsafeParsed = WebClipMetadataParser.parseHTML(unsafeHTML, baseURL: baseURL)
        #expect(unsafeParsed.previewImageURL == nil)

        // Verify Offline Mode throws immediately before any DNS/socket call
        let suiteName = "com.curiodb.tests.offline.\(UUID().uuidString)"
        let isolatedDefaults = UserDefaults(suiteName: suiteName)!
        defer { isolatedDefaults.removePersistentDomain(forName: suiteName) }

        let offlinePolicy = CurioPrivacyPolicy(defaults: isolatedDefaults)
        offlinePolicy.isOfflineModeEnabled = true

        await #expect(throws: CurioSecurityError.offlineModeActive) {
            _ = try await WebClipMetadataParser.fetchMetadata(for: baseURL, policy: offlinePolicy)
        }
    }

    @Test("WebClipSpoolQueue fails closed in Offline Mode, seals clips with AES-256-GCM (zero plaintext on disk), and links clips via DocumentReference")
    @MainActor
    func encryptedSpoolIngestionAndDocumentReferences() throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-webclips-core-\(UUID().uuidString)", isDirectory: true)
        let spoolDir = tempRoot.appendingPathComponent("SpoolGroup", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let suiteName = "com.curiodb.tests.spool.\(UUID().uuidString)"
        let isolatedDefaults = UserDefaults(suiteName: suiteName)!
        defer { isolatedDefaults.removePersistentDomain(forName: suiteName) }

        let policy = CurioPrivacyPolicy(defaults: isolatedDefaults)
        let spoolKey = SymmetricKey(size: .bits256)
        let queue = WebClipSpoolQueue(overrideDirectoryURL: spoolDir, overrideSymmetricKey: spoolKey)

        // 1. Fail-closed before policy sync (defaults to Offline = true)
        #expect(queue.isOfflineModeEnabledInSharedContainer() == true)
        let secretExcerpt = "Ultra-unique highlighted quote from Safari 987654321"
        let secretNote = "Private research note 123456789"
        let draft = WebClipDraftPayload(
            title: "WebKit Rendering Architecture",
            urlString: "https://webkit.org/blog/rendering/",
            selectedText: secretExcerpt,
            note: secretNote
        )
        #expect(draft.siteName == "webkit.org")
        #expect(throws: CurioSecurityError.offlineModeActive) {
            try queue.enqueue(draft, enforceSharedOfflineFlag: true)
        }

        // 2. Enable Online Mode, enqueue clip, and verify zero plaintext exists on disk
        policy.isOfflineModeEnabled = false
        queue.syncOfflineModeFlag(isOffline: false)
        #expect(queue.isOfflineModeEnabledInSharedContainer() == false)
        try queue.enqueue(draft, enforceSharedOfflineFlag: true)

        let pendingDir = spoolDir.appendingPathComponent("PendingWebClips", isDirectory: true)
        let spoolFiles = try FileManager.default.contentsOfDirectory(at: pendingDir, includingPropertiesForKeys: nil)
        #expect(spoolFiles.count == 1)
        let rawEnvelopeBytes = try Data(contentsOf: spoolFiles[0])
        let rawASCII = String(decoding: rawEnvelopeBytes, as: UTF8.self)
        #expect(!rawASCII.contains("webkit.org"))
        #expect(!rawASCII.contains(secretExcerpt))
        #expect(!rawASCII.contains(secretNote))

        // 3. While Offline Mode is turned back ON, draining returns 0 clips without losing the sealed envelope
        policy.isOfflineModeEnabled = true
        let store = try CurioVaultSessionStore(
            storageRootURL: tempRoot.appendingPathComponent("Vault", isDirectory: true),
            secretStore: InMemorySecretStore()
        )
        defer { store.close() }

        let blockedDrain = try store.drainPendingWebClipSpool(queue: queue, policy: policy)
        #expect(blockedDrain.isEmpty)

        // 4. Re-enable Online Mode, drain into Web Clips collection, and verify spool file is wiped & removed
        policy.isOfflineModeEnabled = false
        let imported = try store.drainPendingWebClipSpool(queue: queue, policy: policy)
        #expect(imported.count == 1)
        let remainingFiles = (try? FileManager.default.contentsOfDirectory(at: pendingDir, includingPropertiesForKeys: nil)) ?? []
        #expect(remainingFiles.isEmpty)

        let clipDoc = try #require(imported.first)
        let webClipsCol = try #require(store.webClipsCollection)
        #expect(webClipsCol.containerKind == .webClips)
        #expect(webClipsCol.defaultLayout == .grid)
        #expect(clipDoc.collectionID == webClipsCol.id)
        #expect(clipDoc.values[WebClipCollectionSpec.titleFieldID]?.stringValue == "WebKit Rendering Architecture")
        #expect(clipDoc.values[WebClipCollectionSpec.siteFieldID]?.stringValue == "webkit.org")
        #expect(clipDoc.values[WebClipCollectionSpec.selectedTextFieldID]?.stringValue == secretExcerpt)
        #expect(clipDoc.values[WebClipCollectionSpec.noteFieldID]?.stringValue == secretNote)

        // 5. Link the Web Clip into a Research Projects collection via `.documentReference` + `{SourceClip.URL}` formula
        let researchCol = CollectionSchema(name: "Research Notes")
        try store.updateCollection(researchCol, scheduleSync: false)
        let titleField = FieldDefinition(collectionID: researchCol.id, name: "Topic", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        let clipRefField = FieldDefinition(
            collectionID: researchCol.id,
            name: "Source Clip",
            kind: .documentReference,
            sortOrder: 1,
            configuration: FieldConfiguration(targetCollectionID: webClipsCol.id)
        )
        let clipURLFormula = FieldDefinition(
            collectionID: researchCol.id,
            name: "Clip Source URL",
            kind: .formula,
            sortOrder: 2,
            configuration: FieldConfiguration(formulaExpression: "{Source Clip.URL}")
        )
        try store.saveField(titleField, scheduleSync: false)
        try store.saveField(clipRefField, scheduleSync: false)
        try store.saveField(clipURLFormula, scheduleSync: false)
        try store.createReciprocalInverseFieldIfNeeded(sourceCollectionID: researchCol.id, sourceField: clipRefField)

        let noteDoc = try #require(
            try store.createDocument(
                in: researchCol.id,
                initialValues: [
                    titleField.id: .text("Browser Layout Study"),
                    clipRefField.id: .documentRef(clipDoc.id)
                ],
                scheduleSync: false
            )
        )

        let formulaResult = store.displayString(for: clipURLFormula, on: noteDoc)
        #expect(formulaResult == "https://webkit.org/blog/rendering/")

        let inverseField = try #require(
            store.fields(for: webClipsCol.id).first(where: { $0.kind == .inverseRelationship })
        )
        let backlinkedDocs = FormulaAndSummaryEngine.resolveLinkedDocuments(
            for: inverseField,
            on: clipDoc,
            in: store.formulaContext
        )
        #expect(backlinkedDocs.map(\.id) == [noteDoc.id])
    }

    @Test("SQLite Migration V12 persists per-document CardStyle & CardPreviewMode, and Web Clips hides Selected Text during editing or when empty")
    @MainActor
    func perDocumentCardOptionsAndWebClipsSelectedTextVisibility() throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-v12-card-opts-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let vaultDir = tempRoot.appendingPathComponent("Vault", isDirectory: true)
        let colID: UUID
        let docAID: UUID
        let docBID: UUID
        let posterFieldID: UUID

        do {
            let store = try CurioVaultSessionStore(
                storageRootURL: vaultDir,
                secretStore: InMemorySecretStore()
            )
            defer { store.close() }

            let clipsCol = try store.ensureWebClipsCollection(scheduleSync: false)

            // 1. Web Clips without selectedText hides Selected Text in both editable and read modes, while Note stays editable
            let clipNoExcerpt = try #require(
                try store.createDocument(
                    in: clipsCol.id,
                    initialValues: [
                        WebClipCollectionSpec.titleFieldID: .text("Apple HIG Notes"),
                        WebClipCollectionSpec.urlFieldID: .text("https://developer.apple.com/design/"),
                        WebClipCollectionSpec.noteFieldID: .text("Check toolbar spacing")
                    ],
                    scheduleSync: false
                )
            )
            let editableClipFieldIDs = store.groupedFieldCards(
                for: clipsCol.id,
                includeHidden: true,
                editableOnly: true,
                evaluatingVisibilityFor: clipNoExcerpt
            ).flatMap { $0.map(\.id) }
            #expect(!editableClipFieldIDs.contains(WebClipCollectionSpec.selectedTextFieldID))
            #expect(editableClipFieldIDs.contains(WebClipCollectionSpec.noteFieldID))

            let readNoExcerptIDs = store.groupedFieldCards(
                for: clipsCol.id,
                includeHidden: false,
                editableOnly: false,
                evaluatingVisibilityFor: clipNoExcerpt
            ).flatMap { $0.map(\.id) }
            #expect(!readNoExcerptIDs.contains(WebClipCollectionSpec.selectedTextFieldID))
            #expect(readNoExcerptIDs.contains(WebClipCollectionSpec.noteFieldID))

            // 2. Web Clips WITH selectedText displays Selected Text in read mode, but still excludes it from manual editing
            let clipWithExcerpt = try #require(
                try store.createDocument(
                    in: clipsCol.id,
                    initialValues: [
                        WebClipCollectionSpec.titleFieldID: .text("Safari Highlight"),
                        WebClipCollectionSpec.selectedTextFieldID: .text("Automatically captured passage")
                    ],
                    scheduleSync: false
                )
            )
            let readWithExcerptIDs = store.groupedFieldCards(
                for: clipsCol.id,
                includeHidden: false,
                editableOnly: false,
                evaluatingVisibilityFor: clipWithExcerpt
            ).flatMap { $0.map(\.id) }
            #expect(readWithExcerptIDs.contains(WebClipCollectionSpec.selectedTextFieldID))

            let editableWithExcerptIDs = store.groupedFieldCards(
                for: clipsCol.id,
                includeHidden: true,
                editableOnly: true,
                evaluatingVisibilityFor: clipWithExcerpt
            ).flatMap { $0.map(\.id) }
            #expect(!editableWithExcerptIDs.contains(WebClipCollectionSpec.selectedTextFieldID))

            // 3. Per-document Card Style & Card Preview persistence across documents in the same collection
            let mediaCol = CollectionSchema(name: "Design Archive", galleryCardStyle: .framed)
            colID = mediaCol.id
            try store.updateCollection(mediaCol, scheduleSync: false)

            let titleField = FieldDefinition(collectionID: colID, name: "Title", kind: .text, sortOrder: 0, isPrimaryTitle: true)
            let posterField = FieldDefinition(collectionID: colID, name: "Poster", kind: .image, sortOrder: 1)
            posterFieldID = posterField.id
            try store.saveField(titleField, scheduleSync: false)
            try store.saveField(posterField, scheduleSync: false)

            let posterMedia = MediaReference(
                sha256: String(repeating: "a", count: 64),
                fileExtension: "png",
                originalFilename: "poster.png",
                width: 800,
                height: 600,
                byteSize: 1024
            )
            let coverMedia = MediaReference(
                sha256: String(repeating: "b", count: 64),
                fileExtension: "png",
                originalFilename: "banner.png",
                width: 1200,
                height: 600,
                byteSize: 2048
            )

            let docA = try #require(
                try store.createDocument(
                    in: colID,
                    initialValues: [
                        titleField.id: .text("Item A"),
                        posterField.id: .media(posterMedia)
                    ],
                    scheduleSync: false
                )
            )
            try store.setDocumentCoverBanner(coverMedia, for: docA.id, scheduleSync: false)
            docAID = docA.id

            let docB = try #require(
                try store.createDocument(
                    in: colID,
                    initialValues: [
                        titleField.id: .text("Item B"),
                        posterField.id: .media(posterMedia)
                    ],
                    scheduleSync: false
                )
            )
            try store.setDocumentCoverBanner(coverMedia, for: docB.id, scheduleSync: false)
            docBID = docB.id

            try store.setDocumentCardStyle(.pillOverlay, for: docAID, scheduleSync: false)
            try store.setDocumentCardPreviewMode(.specificImageField, fieldID: posterFieldID, for: docAID, scheduleSync: false)
            try store.setDocumentCardPreviewMode(.contentPreview, fieldID: nil, for: docBID, scheduleSync: false)
        }

        // Reload cold from SQLite to verify Migration V12 round-trip
        let reloadedStore = try CurioVaultSessionStore(
            storageRootURL: vaultDir,
            secretStore: InMemorySecretStore()
        )
        defer { reloadedStore.close() }

        let col = try #require(reloadedStore.collections.first(where: { $0.id == colID }))
        let fields = reloadedStore.fields(for: colID)
        let loadedA = try #require(reloadedStore.documentsByID[docAID])
        let loadedB = try #require(reloadedStore.documentsByID[docBID])

        #expect(loadedA.resolvedGalleryCardStyle(in: col) == .pillOverlay)
        #expect(loadedB.resolvedGalleryCardStyle(in: col) == .framed)
        #expect(loadedA.resolvedCardPreviewMedia(in: col, fields: fields)?.sha256 == String(repeating: "a", count: 64))
        #expect(loadedB.resolvedCardPreviewMedia(in: col, fields: fields) == nil)
    }

    @Test("ShareSheetDocumentBridge seals schema catalog without secrets/locked vaults, auto-maps URL/text/selectedText/title/images, and creates new collections offline")
    @MainActor
    func shareDocumentEncryptedCatalogAutoMapperAndSpoolRoundTrip() throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-sharedoc-bridge-\(UUID().uuidString)", isDirectory: true)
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

        // 1. Setup an unlocked collection (with a secret field) + a locked vault collection
        let researchCol = CollectionSchema(name: "Research Articles", iconName: "doc.text.fill", accentHex: "#007AFF", sortOrder: 0)
        let topicField = FieldDefinition(collectionID: researchCol.id, name: "Topic", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        let linkField = FieldDefinition(collectionID: researchCol.id, name: "Source Link", kind: .url, sortOrder: 1)
        let excerptField = FieldDefinition(collectionID: researchCol.id, name: "Selected Excerpt", kind: .multilineText, sortOrder: 2)
        let notesField = FieldDefinition(collectionID: researchCol.id, name: "Notes", kind: .multilineText, sortOrder: 3)
        let coverField = FieldDefinition(collectionID: researchCol.id, name: "Cover", kind: .image, sortOrder: 4, isCoverImage: true)
        let galleryField = FieldDefinition(
            collectionID: researchCol.id,
            name: "Photos",
            kind: .group,
            sortOrder: 5,
            configuration: FieldConfiguration(groupItemKind: .image, groupRepeatMode: .dynamic)
        )
        let secretField = FieldDefinition(collectionID: researchCol.id, name: "Private API Key", kind: .secret, sortOrder: 6)

        try store.updateCollection(researchCol, scheduleSync: false)
        for f in [topicField, linkField, excerptField, notesField, coverField, galleryField, secretField] {
            try store.saveField(f, scheduleSync: false)
        }

        let lockedCol = CollectionSchema(name: "Classified Vault", isLocked: true, sortOrder: 1)
        try store.updateCollection(lockedCol, scheduleSync: false)
        try store.saveField(FieldDefinition(collectionID: lockedCol.id, name: "Codeword", kind: .text, sortOrder: 0, isPrimaryTitle: true), scheduleSync: false)

        // 2. Sync encrypted ShareTargetCatalog and verify zero plaintext leaks + strict redaction
        store.syncShareTargetCatalogToSpool(queue: queue)
        let catalogFile = spoolDir.appendingPathComponent("curio_share_catalog_v1.sealed")
        let rawCatalogASCII = String(decoding: try Data(contentsOf: catalogFile), as: UTF8.self)
        #expect(!rawCatalogASCII.contains("Research Articles"))
        #expect(!rawCatalogASCII.contains("Classified Vault"))

        let loadedCatalog = try #require(queue.loadShareTargetCatalog())
        #expect(loadedCatalog.collections.map(\.name) == ["Research Articles"])
        let researchDesc = try #require(loadedCatalog.collections.first)
        #expect(!researchDesc.fields.contains(where: { $0.kind == .secret || $0.name == "Private API Key" }))

        // 3. Build two valid sample PNG images and verify ShareFieldAutoMapper for 1 image vs 2 images
        let pngA = try Self.makeSolidPNG(red: 0.2, green: 0.5, blue: 0.9)
        let pngB = try Self.makeSolidPNG(red: 0.9, green: 0.4, blue: 0.2)

        let singleImageInputs = ShareIncomingInputBundle(
            title: "Fluid Motion Principles",
            urlString: "https://developer.apple.com/design/human-interface-guidelines/motion",
            siteName: "developer.apple.com",
            selectedText: "Make motion purposeful and responsive.",
            text: "Review spring damping across popovers.",
            imageDatas: [pngA]
        )
        let singleMap = ShareFieldAutoMapper.proposeMappings(inputs: singleImageInputs, for: researchDesc)
        #expect(singleMap[.title] == topicField.id)
        #expect(singleMap[.url] == linkField.id)
        #expect(singleMap[.selectedText] == excerptField.id)
        #expect(singleMap[.text] == notesField.id)
        #expect(singleMap[.images] == coverField.id)

        var multiImageInputs = singleImageInputs
        multiImageInputs.imageDatas = [pngA, pngB]
        let multiMap = ShareFieldAutoMapper.proposeMappings(inputs: multiImageInputs, for: researchDesc)
        #expect(multiMap[.images] == galleryField.id)

        // 4. Enqueue existing-collection draft + new-collection draft (works even in Offline Mode!)
        queue.syncOfflineModeFlag(isOffline: true)
        let existingDraft = ShareDocumentDraftPayload(
            destination: .existingCollection(collectionID: researchCol.id, slotToFieldID: multiMap),
            inputs: multiImageInputs
        )
        try queue.enqueueDocumentDraft(existingDraft)

        let docSpoolDir = spoolDir.appendingPathComponent("PendingShareDocuments", isDirectory: true)
        let docFiles = try FileManager.default.contentsOfDirectory(at: docSpoolDir, includingPropertiesForKeys: nil)
        #expect(docFiles.count == 1)
        let rawDocASCII = String(decoding: try Data(contentsOf: docFiles[0]), as: UTF8.self)
        #expect(!rawDocASCII.contains("Fluid Motion Principles"))
        #expect(!rawDocASCII.contains("Make motion purposeful"))

        let newColInputs = ShareIncomingInputBundle(
            title: "Architecture Sketch",
            urlString: "https://example.com/sketch",
            selectedText: "Key layout invariants",
            text: "Captured while offline",
            imageDatas: [pngA]
        )
        let newBlueprints = ShareFieldAutoMapper.proposeNewCollectionFields(for: newColInputs)
        let newColDraft = ShareDocumentDraftPayload(
            destination: .newCollection(
                name: "Field Captures",
                iconName: "sparkles",
                accentHex: "#AF52DE",
                fields: newBlueprints
            ),
            inputs: newColInputs
        )
        try queue.enqueueDocumentDraft(newColDraft)

        // 5. Drain spool and verify both documents + new collection + MediaVault images
        let outcomes = try store.drainPendingShareDocumentSpool(queue: queue)
        #expect(outcomes.count == 2)

        let importedResearch = try #require(outcomes.first(where: { !$0.createdNewCollection }))
        #expect(importedResearch.document.values[topicField.id]?.stringValue == "Fluid Motion Principles")
        #expect(importedResearch.document.values[linkField.id]?.stringValue == "https://developer.apple.com/design/human-interface-guidelines/motion")
        #expect(importedResearch.document.values[excerptField.id]?.stringValue == "Make motion purposeful and responsive.")
        #expect(importedResearch.document.values[notesField.id]?.stringValue == "Review spring damping across popovers.")
        if case .group(let items) = importedResearch.document.values[galleryField.id] {
            #expect(items.count == 2)
        } else {
            Issue.record("Expected 2 media items mapped into Photos group field")
        }

        let importedNewCol = try #require(outcomes.first(where: { $0.createdNewCollection }))
        #expect(importedNewCol.collection.name == "Field Captures")
        #expect(importedNewCol.collection.accentHex == "#AF52DE")
        let createdFields = store.fields(for: importedNewCol.collection.id)
        #expect(createdFields.contains(where: { $0.isPrimaryTitle && $0.kind == .text }))
        #expect(createdFields.contains(where: { $0.kind == .url }))
        #expect(createdFields.contains(where: { $0.kind == .image && $0.isCoverImage }))
        #expect(importedNewCol.document.primaryTitle(fields: createdFields) == "Architecture Sketch")
    }

    @Test("CurioWidgetSnapshot exports Web Clips for Binder widget only when Online Mode is active and routes curio://webclips")
    @MainActor
    func widgetSnapshotWebClipsOnlineAndOfflineGating() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-widget-webclips-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let store = try CurioVaultSessionStore(
            storageRootURL: tempDir,
            secretStore: InMemorySecretStore()
        )
        defer { store.close() }

        _ = try store.ingestWebClipDraft(
            WebClipDraftPayload(
                title: "Human Interface Guidelines",
                urlString: "https://developer.apple.com/design/",
                selectedText: "Clarity, deference, and depth.",
                note: "Design reference"
            ),
            scheduleSync: false
        )

        let onlineSnap = store.buildWidgetSnapshot(
            useBlindAliases: false,
            isOfflineModeEnabled: false,
            urlScheme: "curio"
        )
        #expect(onlineSnap.unlockedCollections.isEmpty)
        #expect(onlineSnap.webClipsTotalCount == 1)
        #expect(onlineSnap.webClipsItems.first?.title == "Human Interface Guidelines")
        #expect(onlineSnap.webClipsDeepLinkURL().absoluteString == "curio://webclips")

        let offlineSnap = store.buildWidgetSnapshot(
            useBlindAliases: false,
            isOfflineModeEnabled: true,
            urlScheme: "curio"
        )
        #expect(offlineSnap.webClipsTotalCount == 0)
        #expect(offlineSnap.webClipsItems.isEmpty)

        let routePolicy = CurioPrivacyPolicy(defaults: UserDefaults(suiteName: "test.webclips.route.\(UUID().uuidString)")!)
        routePolicy.allowExternalURLScheme = true
        let routeResult = store.routeIncomingCurioURL(onlineSnap.webClipsDeepLinkURL(), policy: routePolicy)
        if case .openedWebClips = routeResult {
            // Expected
        } else {
            Issue.record("Expected curio://webclips to route to .openedWebClips")
        }
    }

    @Test("Spreadsheet 3-field list default, shared CSV spooling, coverBanner share fallback, and Map card preview mode work end-to-end")
    @MainActor
    func spreadsheetThreeFieldDefaultMapCardPreviewAndShareFallbacks() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-csv-map-preview-\(UUID().uuidString)", isDirectory: true)
        let spoolDir = tempDir.appendingPathComponent("spool", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let spoolKey = SymmetricKey(size: .bits256)
        let queue = WebClipSpoolQueue(overrideDirectoryURL: spoolDir, overrideSymmetricKey: spoolKey)
        let store = try CurioVaultSessionStore(
            storageRootURL: tempDir,
            secretStore: InMemorySecretStore()
        )
        defer { store.close() }

        // 1. Spreadsheet import defaults only the first 3 non-image fields to `showInList == true`
        let csvRaw = """
        Name,Brand,Colorway,Size,Year,Price
        Air Jordan 1,Nike,Chicago,10.5,2015,$180.00
        990v6,New Balance,Grey,10.5,2023,$200.00
        """
        try queue.enqueueCSVImportDraft(
            ShareCSVImportDraftPayload(suggestedName: "Sneakers", csvData: Data(csvRaw.utf8))
        )
        let importedCols = try store.drainPendingShareCSVSpool(queue: queue)
        let sneakerCol = try #require(importedCols.first)
        let sneakerFields = store.fieldsByCollection[sneakerCol.id] ?? []
        #expect(sneakerFields.count == 6)
        let listShownFields = sneakerFields.filter { $0.showInList }
        #expect(listShownFields.map { $0.name } == ["Name", "Brand", "Colorway"])
        #expect(sneakerFields.allSatisfy { $0.showInDocument })

        // 2. Sharing an image into a collection with NO `.image` field preserves it on `coverBanner`
        let samplePNG = try Self.makeSolidPNG(red: 0.2, green: 0.5, blue: 0.9)
        let nameField = try #require(sneakerFields.first(where: { $0.name == "Name" }))
        try queue.enqueueDocumentDraft(
            ShareDocumentDraftPayload(
                destination: .existingCollection(
                    collectionID: sneakerCol.id,
                    slotToFieldID: [.title: nameField.id]
                ),
                inputs: ShareIncomingInputBundle(title: "Shared Grail Photo", imageDatas: [samplePNG])
            )
        )
        let shareOutcomes = try store.drainPendingShareDocumentSpool(queue: queue)
        let sharedDoc = try #require(shareOutcomes.first?.document)
        #expect(sharedDoc.coverBanner != nil)

        // 3. Map card preview: automatic fallback when no image vs explicit `.mapPreview` overriding image
        let placesCol = CollectionSchema(name: "Architecture Spots", iconName: "mappin.and.ellipse", accentHex: "#007AFF")
        try store.updateCollection(placesCol, scheduleSync: false)
        let placeTitleF = FieldDefinition(collectionID: placesCol.id, name: "Place", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        let placePhotoF = FieldDefinition(collectionID: placesCol.id, name: "Photo", kind: .image, sortOrder: 1, isCoverImage: true)
        let placeAddrF = FieldDefinition(collectionID: placesCol.id, name: "Address", kind: .address, sortOrder: 2)
        for f in [placeTitleF, placePhotoF, placeAddrF] {
            try store.saveField(f, scheduleSync: false)
        }
        let placeFields = store.fieldsByCollection[placesCol.id] ?? []
        let addrVal = AddressFieldValue(address: "1 Ferry Building, San Francisco, CA", label: "Ferry Building", latitude: 37.7955, longitude: -122.3937)
        let mediaRef = try store.mediaVault.ingestImageData(samplePNG, originalFilename: "ferry.png")

        // 3a. No image + valid address in `.automatic` -> resolves map preview automatically
        let mapOnlyDoc = try store.upsertDocument(
            DocumentRecord(
                collectionID: placesCol.id,
                values: [placeTitleF.id: .text("Ferry Building"), placeAddrF.id: .address(addrVal)]
            ),
            scheduleSync: false
        )
        #expect(mapOnlyDoc.resolvedCardPreviewMedia(in: placesCol, fields: placeFields) == nil)
        #expect(mapOnlyDoc.resolvedCardPreviewAddress(in: placesCol, fields: placeFields)?.label == "Ferry Building")

        // 3b. Image + valid address in `.automatic` -> prefers image unless switched to `.mapPreview`
        let bothDoc = try store.upsertDocument(
            DocumentRecord(
                collectionID: placesCol.id,
                values: [
                    placeTitleF.id: .text("Coit Tower"),
                    placePhotoF.id: .media(mediaRef),
                    placeAddrF.id: .address(addrVal)
                ]
            ),
            scheduleSync: false
        )
        #expect(bothDoc.resolvedCardPreviewMedia(in: placesCol, fields: placeFields) == mediaRef)
        #expect(bothDoc.resolvedCardPreviewAddress(in: placesCol, fields: placeFields) == nil)

        try store.setDocumentCardPreviewMode(.mapPreview, fieldID: placeAddrF.id, for: bothDoc.id, scheduleSync: false)
        let updatedBothDoc = try #require(store.documentsByID[bothDoc.id])
        #expect(updatedBothDoc.resolvedCardPreviewMedia(in: placesCol, fields: placeFields) == nil)
        #expect(updatedBothDoc.resolvedCardPreviewAddress(in: placesCol, fields: placeFields)?.latitude == 37.7955)
    }

    private static func makeSolidPNG(red: CGFloat, green: CGFloat, blue: CGFloat) throws -> Data {
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
        let ctx = try #require(
            CGContext(
                data: nil,
                width: 16,
                height: 16,
                bitsPerComponent: 8,
                bytesPerRow: 16 * 4,
                space: colorSpace,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )
        )
        ctx.setFillColor(red: red, green: green, blue: blue, alpha: 1.0)
        ctx.fill(CGRect(x: 0, y: 0, width: 16, height: 16))
        let cgImg = try #require(ctx.makeImage())
        let out = NSMutableData()
        let dest = try #require(CGImageDestinationCreateWithData(out, "public.png" as CFString, 1, nil))
        CGImageDestinationAddImage(dest, cgImg, nil)
        #expect(CGImageDestinationFinalize(dest))
        return out as Data
    }
}
