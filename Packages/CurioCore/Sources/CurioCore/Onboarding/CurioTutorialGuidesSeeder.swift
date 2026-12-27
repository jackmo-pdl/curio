import Foundation

// MARK: - Deterministic Getting Started Guide Identifiers

/// Pre-loaded "Getting Started" guide collection and linked note specification.
///
/// Designed as a clean, progressive 5-step interactive collection inside Curio itself—so new users
/// learn Curio by reading and interacting with real items, checkboxes, layouts, relations, QR deep-links,
/// and a linked Quick Note without dense walls of text or duplicate containers.
public enum CurioTutorialGuideSpec {
    public static let seededDefaultsKey = "curio.onboarding.gettingStartedGuides.v1"

    // Legacy v1/v2 IDs cleaned up automatically if upgrading or restoring
    internal static let legacyGuidesCollectionID = UUID(uuidString: "00000000-0000-0000-0000-C0DE70700001")!
    internal static let legacyGuidesNotebookID = UUID(uuidString: "00000000-0000-0000-0000-C0DE70700002")!
    internal static let legacySavedBarcodeIDs: [UUID] = [
        UUID(uuidString: "00000000-0000-0000-0000-C0DE70730001")!,
        UUID(uuidString: "00000000-0000-0000-0000-C0DE70730002")!
    ]

    // MARK: - Collection & Schema IDs

    public static let guidesCollectionID = UUID(uuidString: "00000000-0000-0000-0000-C0DE70710001")!
    public static let guidesCollectionName = "Getting Started"

    public static let titleFieldID = UUID(uuidString: "00000000-0000-0000-0000-C0DE70710101")!
    public static let completedFieldID = UUID(uuidString: "00000000-0000-0000-0000-C0DE70710102")!
    public static let focusFieldID = UUID(uuidString: "00000000-0000-0000-0000-C0DE70710103")!
    public static let keyIdeaFieldID = UUID(uuidString: "00000000-0000-0000-0000-C0DE70710104")!
    public static let tryItNowFieldID = UUID(uuidString: "00000000-0000-0000-0000-C0DE70710105")!
    public static let nextStepFieldID = UUID(uuidString: "00000000-0000-0000-0000-C0DE70710106")!
    public static let sampleQRFieldID = UUID(uuidString: "00000000-0000-0000-0000-C0DE70710107")!

    public static let focusPicklistID = UUID(uuidString: "00000000-0000-0000-0000-C0DE70710150")!
    public static let progressSummaryEntryID = UUID(uuidString: "00000000-0000-0000-0000-C0DE70710160")!

    public static let allGuidesSavedViewID = UUID(uuidString: "00000000-0000-0000-0000-C0DE70710201")!
    public static let stillToReadSavedViewID = UUID(uuidString: "00000000-0000-0000-0000-C0DE70710202")!

    // MARK: - 5 Progressive Guide Document IDs

    public static let startHereDocID = UUID(uuidString: "00000000-0000-0000-0000-C0DE70711001")!
    public static let fieldsAndViewsDocID = UUID(uuidString: "00000000-0000-0000-0000-C0DE70711002")!
    public static let notesAndClipsDocID = UUID(uuidString: "00000000-0000-0000-0000-C0DE70711003")!
    public static let barcodesDocID = UUID(uuidString: "00000000-0000-0000-0000-C0DE70711004")!
    public static let privacyAndShortcutsDocID = UUID(uuidString: "00000000-0000-0000-0000-C0DE70711005")!

    /// Convenience alias for the primary entry guide document.
    public static var welcomeDocID: UUID { startHereDocID }

    /// Single linked example note stored inside Quick Notes (avoiding any duplicate guide notebook).
    public static let welcomeLinkedNoteID = UUID(uuidString: "00000000-0000-0000-0000-C0DE70720001")!

    /// Single saved QR example in Barcode Studio matching Guide 4's Sample QR field.
    public static let sampleQRBarcodeItemID = UUID(uuidString: "00000000-0000-0000-0000-C0DE70730010")!

    public static var sampleQRDeepLinkPayload: String {
        "curio://open?document=\(welcomeLinkedNoteID.uuidString)"
    }

    public static let allGuideDocumentIDs: [UUID] = [
        startHereDocID,
        fieldsAndViewsDocID,
        notesAndClipsDocID,
        barcodesDocID,
        privacyAndShortcutsDocID
    ]

    /// Only the "Start Here" entry guide is pinned so the Pinned hub stays clean and welcoming.
    public static let pinnedDocumentIDs: [UUID] = [
        startHereDocID
    ]
}

// MARK: - Store Seeder & Restore API

extension CurioVaultSessionStore {
    /// Installs or restores the pre-loaded "Getting Started" guide collection, its 5 concise interactive
    /// guide documents, 1 linked Quick Note demonstrating `[[` backlinks, and 1 saved QR deep-link example.
    ///
    /// - Parameters:
    ///   - forceOverwrite: When `true` (e.g. "Restore Getting Started Guides" in Settings → Help), recreates
    ///     all 5 guide items and resets their content even if previously edited or deleted.
    ///   - scheduleSync: Whether to trigger sync after seeding.
    /// - Returns: The number of guide items created or restored.
    @discardableResult
    public func installPreSavedTutorialGuides(
        forceOverwrite: Bool = false,
        scheduleSync: Bool = false
    ) throws -> Int {
        var createdOrUpdatedCount = 0

        // 0. Clean up any legacy dual-"Curio Guides" containers/barcodes from older builds
        try removeLegacyCurioGuidesIfPresent()

        // 1. Ensure Quick Notes is initialized so our single linked note lives cleanly in Notes
        let quickNotesCol = try ensureQuickNotesInitialized(
            seedStarterNoteIfFirstTime: false,
            scheduleSync: false
        )

        // 2. Focus Picklist for Getting Started (enables clean Board columns & Charts out of the box)
        let focusPicklist = PicklistDefinition(
            id: CurioTutorialGuideSpec.focusPicklistID,
            name: "Guide Focus",
            options: [
                PicklistOption(
                    id: UUID(uuidString: "00000000-0000-0000-0000-C0DE70710151")!,
                    name: "Basics",
                    colorHex: "#5856D6",
                    sortOrder: 0
                ),
                PicklistOption(
                    id: UUID(uuidString: "00000000-0000-0000-0000-C0DE70710152")!,
                    name: "Fields & Views",
                    colorHex: "#007AFF",
                    sortOrder: 1
                ),
                PicklistOption(
                    id: UUID(uuidString: "00000000-0000-0000-0000-C0DE70710153")!,
                    name: "Notes & Clips",
                    colorHex: "#FF9500",
                    sortOrder: 2
                ),
                PicklistOption(
                    id: UUID(uuidString: "00000000-0000-0000-0000-C0DE70710154")!,
                    name: "Barcodes",
                    colorHex: "#AF52DE",
                    sortOrder: 3
                ),
                PicklistOption(
                    id: UUID(uuidString: "00000000-0000-0000-0000-C0DE70710155")!,
                    name: "Privacy & Shortcuts",
                    colorHex: "#34C759",
                    sortOrder: 4
                )
            ]
        )
        if forceOverwrite || !picklists.contains(where: { $0.id == focusPicklist.id }) {
            try savePicklist(focusPicklist, scheduleSync: false)
        }

        // 3. Ensure the single "Getting Started" Collection exists at the top of Collections
        let existingCol = collections.first(where: { $0.id == CurioTutorialGuideSpec.guidesCollectionID })
        if existingCol == nil || forceOverwrite {
            var schema = existingCol ?? CollectionSchema(
                id: CurioTutorialGuideSpec.guidesCollectionID,
                name: CurioTutorialGuideSpec.guidesCollectionName,
                subtitle: "5 quick interactive guides to collections, views, notes, barcodes, and privacy",
                iconName: "sparkles",
                accentHex: "#5856D6",
                autoFillEnabled: false,
                showSummaryRibbon: true,
                showItemCountInSummary: true,
                sortOrder: -10,
                itemSingularName: "guide",
                itemPluralName: "guides",
                browsingMode: .list
            )
            schema.name = CurioTutorialGuideSpec.guidesCollectionName
            schema.iconName = "sparkles"
            schema.accentHex = "#5856D6"
            schema.containerKind = .collection
            schema.autoFillEnabled = false
            schema.browsingMode = .list
            schema.sortOrder = min(schema.sortOrder, -10)
            schema.itemSingularName = "guide"
            schema.itemPluralName = "guides"
            schema.showSummaryRibbon = true
            schema.showItemCountInSummary = true
            schema.summaryEntries = [
                CollectionSummaryEntry(
                    id: CurioTutorialGuideSpec.progressSummaryEntryID,
                    title: "Progress",
                    fieldID: CurioTutorialGuideSpec.completedFieldID,
                    function: .percentTrue
                )
            ]
            try updateCollection(schema, scheduleSync: false)
        }

        // 4. Ensure clean, scannable fields on Getting Started
        let desiredFields = makeGettingStartedFields()
        let currentFields = fieldsByCollection[CurioTutorialGuideSpec.guidesCollectionID] ?? []
        let currentFieldIDs = Set(currentFields.map(\.id))
        for field in desiredFields {
            if forceOverwrite || !currentFieldIDs.contains(field.id) {
                try saveField(field, scheduleSync: false)
            }
        }

        // 5. Ensure helpful Saved Views ("All Guides" & "Still to Read")
        let currentViewIDs = Set(
            savedViews
                .filter { $0.collectionID == CurioTutorialGuideSpec.guidesCollectionID }
                .map(\.id)
        )
        let allGuidesView = SavedViewDefinition(
            id: CurioTutorialGuideSpec.allGuidesSavedViewID,
            collectionID: CurioTutorialGuideSpec.guidesCollectionID,
            name: "All Guides",
            iconName: "list.bullet",
            layout: .table,
            kanbanFieldID: CurioTutorialGuideSpec.focusFieldID,
            sortFieldID: CurioTutorialGuideSpec.titleFieldID,
            sortAscending: true
        )
        let stillToReadView = SavedViewDefinition(
            id: CurioTutorialGuideSpec.stillToReadSavedViewID,
            collectionID: CurioTutorialGuideSpec.guidesCollectionID,
            name: "Still to Read",
            iconName: "circle",
            layout: .table,
            kanbanFieldID: CurioTutorialGuideSpec.focusFieldID,
            sortFieldID: CurioTutorialGuideSpec.titleFieldID,
            sortAscending: true,
            filters: [
                FilterRule(
                    id: UUID(uuidString: "00000000-0000-0000-0000-C0DE70710210")!,
                    fieldID: CurioTutorialGuideSpec.completedFieldID,
                    op: .isFalse
                )
            ]
        )
        for savedView in [allGuidesView, stillToReadView] {
            if forceOverwrite || !currentViewIDs.contains(savedView.id) {
                try saveSavedView(savedView, scheduleSync: false)
            }
        }

        // 6. Free 1 pin slot only if the workspace is already at maxPinnedDocuments
        let startHereAlreadyPinned = documentsByID[CurioTutorialGuideSpec.startHereDocID]?.isFavorite == true
        if !startHereAlreadyPinned {
            let currentPinned = orderedDocumentIDs
                .compactMap { documentsByID[$0] }
                .filter { $0.isFavorite && $0.id != CurioTutorialGuideSpec.startHereDocID }
            if currentPinned.count >= DocumentRecord.maxPinnedDocuments,
               let overflowDoc = currentPinned.last {
                var unpinned = overflowDoc
                unpinned.isFavorite = false
                try upsertDocument(unpinned, scheduleSync: false)
            }
        }

        // 7. Build & commit the 5 progressive, bite-sized Getting Started guide items
        // Ordered timestamps keep chronological sort deterministic alongside alphabetical 1..5 numbering.
        let baseDate = Date(timeIntervalSince1970: 1_760_000_000)
        let guideBlueprints = makeGettingStartedBlueprints()

        for (index, blueprint) in guideBlueprints.enumerated() {
            let existing = documentsByID[blueprint.id]
            guard forceOverwrite || existing == nil else { continue }

            let timestamp = baseDate.addingTimeInterval(TimeInterval((guideBlueprints.count - index) * 60))
            var values: [UUID: FieldValue] = [
                CurioTutorialGuideSpec.titleFieldID: .text(blueprint.title),
                CurioTutorialGuideSpec.completedFieldID: existing?.values[CurioTutorialGuideSpec.completedFieldID] ?? .boolean(false),
                CurioTutorialGuideSpec.focusFieldID: .select(blueprint.focus),
                CurioTutorialGuideSpec.keyIdeaFieldID: .text(blueprint.keyIdea),
                CurioTutorialGuideSpec.tryItNowFieldID: .group(blueprint.tryItSteps.map { .text($0) })
            ]
            if forceOverwrite {
                values[CurioTutorialGuideSpec.completedFieldID] = .boolean(false)
            }
            if let nextStepID = blueprint.nextStepID {
                values[CurioTutorialGuideSpec.nextStepFieldID] = .documentRef(nextStepID)
            }
            if let sampleQR = blueprint.sampleQR {
                values[CurioTutorialGuideSpec.sampleQRFieldID] = .text(sampleQR)
            }

            let record = DocumentRecord(
                id: blueprint.id,
                collectionID: CurioTutorialGuideSpec.guidesCollectionID,
                isFavorite: blueprint.isPinned,
                createdAt: existing?.createdAt ?? timestamp,
                updatedAt: timestamp,
                values: values
            )
            try upsertDocument(record, scheduleSync: false)
            createdOrUpdatedCount += 1
        }

        // 8. Seed 1 concise linked note inside Quick Notes demonstrating two-way [[Wiki-Links]]
        let existingLinkedNote = documentsByID[CurioTutorialGuideSpec.welcomeLinkedNoteID]
        if forceOverwrite || existingLinkedNote == nil {
            let noteFields = fieldsByCollection[quickNotesCol.id] ?? []
            let noteTitleID = noteFields.first(where: \.isPrimaryTitle)?.id ?? NotesCollectionSpec.quickNotesTitleFieldID
            let noteBodyID = noteFields.first(where: { $0.kind == .multilineText })?.id ?? NotesCollectionSpec.quickNotesBodyFieldID
            let noteTagsID = noteFields.first(where: { $0.kind == .multiSelect })?.id ?? NotesCollectionSpec.quickNotesTagsFieldID
            let noteRefsID = noteFields.first(where: { $0.kind == .documents })?.id ?? NotesCollectionSpec.quickNotesLinksFieldID

            let noteTitle = "Quick Tip: Linking Notes with [["
            let noteBody = """
            Notes in Curio can connect directly to any item in your collections.

            For example, this note links to [[1. Start Here: How Curio Works]]—tap that link to jump straight to the item, and you'll see this note listed under its **Linked Notes** section automatically.

            ### Handy Markdown Shortcuts
            - Type `[[` anywhere in a note to search and link an item
            - Create task lists with `- [ ]` checkboxes
            - Pin your most-used notes or items so they stay one tap away
            """

            let noteTimestamp = baseDate.addingTimeInterval(360)
            let noteRecord = DocumentRecord(
                id: CurioTutorialGuideSpec.welcomeLinkedNoteID,
                collectionID: quickNotesCol.id,
                isFavorite: false,
                createdAt: existingLinkedNote?.createdAt ?? noteTimestamp,
                updatedAt: noteTimestamp,
                values: [
                    noteTitleID: .text(noteTitle),
                    noteBodyID: .text(noteBody),
                    noteTagsID: .multiSelect(["Reference"]),
                    noteRefsID: .documentRefs([CurioTutorialGuideSpec.startHereDocID])
                ]
            )
            try upsertDocument(noteRecord, scheduleSync: false)
            createdOrUpdatedCount += 1
        }

        // 9. Seed 1 clean saved QR example in Barcode Studio matching Guide 4
        seedGettingStartedSavedQRIfNeeded(forceOverwrite: forceOverwrite)

        if scheduleSync {
            hostDelegate?.vaultSessionScheduleAutomaticSync()
        }

        return createdOrUpdatedCount
    }

    /// Cleans up legacy tutorial barcodes and ensures the Getting Started sample QR deep-link
    /// exists in Barcode Studio whenever the Getting Started collection is installed.
    public func ensureTutorialStandaloneSavedBarcodesIfNeeded() {
        let existingBarcodes = loadSavedBarcodes()
        for legacyID in CurioTutorialGuideSpec.legacySavedBarcodeIDs
        where existingBarcodes.contains(where: { $0.id == legacyID }) {
            try? deleteSavedBarcode(id: legacyID)
        }
        guard collections.contains(where: { $0.id == CurioTutorialGuideSpec.guidesCollectionID }) else {
            return
        }
        seedGettingStartedSavedQRIfNeeded(forceOverwrite: false)
    }

    // MARK: - Legacy Cleanup & Barcode Helper

    private func seedGettingStartedSavedQRIfNeeded(forceOverwrite: Bool) {
        let existingBarcodes = loadSavedBarcodes()
        guard forceOverwrite || !existingBarcodes.contains(where: { $0.id == CurioTutorialGuideSpec.sampleQRBarcodeItemID }) else {
            return
        }
        _ = try? upsertSavedBarcode(
            id: CurioTutorialGuideSpec.sampleQRBarcodeItemID,
            title: "Quick Tip Note (Curio QR Link)",
            payload: CurioTutorialGuideSpec.sampleQRDeepLinkPayload,
            notesMarkdown: "Example QR deep-link from Getting Started → Guide 4. Scanning or looking up a `curio://open?document=<id>` QR code opens that note or item instantly.",
            symbology: .qr,
            qrCorrectionLevel: .quartile,
            linkedDocumentID: CurioTutorialGuideSpec.welcomeLinkedNoteID
        )
    }

    private func removeLegacyCurioGuidesIfPresent() throws {
        if collections.contains(where: { $0.id == CurioTutorialGuideSpec.legacyGuidesCollectionID }) {
            try deleteCollection(CurioTutorialGuideSpec.legacyGuidesCollectionID, scheduleSync: false)
        }
        if collections.contains(where: { $0.id == CurioTutorialGuideSpec.legacyGuidesNotebookID }) {
            try deleteCollection(CurioTutorialGuideSpec.legacyGuidesNotebookID, scheduleSync: false)
        }
        for legacyCol in collections where legacyCol.name == "Curio Guides" {
            try deleteCollection(legacyCol.id, scheduleSync: false)
        }
        let existingBarcodes = loadSavedBarcodes()
        for legacyID in CurioTutorialGuideSpec.legacySavedBarcodeIDs
        where existingBarcodes.contains(where: { $0.id == legacyID }) {
            try? deleteSavedBarcode(id: legacyID)
        }
    }

    // MARK: - Schema & Content Blueprints

    private struct GettingStartedGuideBlueprint {
        let id: UUID
        let title: String
        let focus: String
        let keyIdea: String
        let tryItSteps: [String]
        let nextStepID: UUID?
        let sampleQR: String?
        let isPinned: Bool
    }

    private func makeGettingStartedFields() -> [FieldDefinition] {
        let colID = CurioTutorialGuideSpec.guidesCollectionID

        let focusConfig = FieldConfiguration(
            sharedPicklistID: CurioTutorialGuideSpec.focusPicklistID,
            showCaptionInList: false
        )

        let keyIdeaConfig = FieldConfiguration(
            hideIfEmptyInList: true,
            showCaptionInList: false,
            multipleLinesInList: true
        )

        let tryItConfig = FieldConfiguration(
            hideIfEmptyInList: true,
            groupItemKind: .text,
            groupRepeatMode: .dynamic,
            groupItemLabel: "Step"
        )

        let nextStepConfig = FieldConfiguration(
            targetCollectionID: colID,
            hideIfEmptyInList: true
        )

        let sampleQRConfig = FieldConfiguration(
            hideIfEmptyInList: true,
            barcodeSymbology: .qr,
            barcodeDisplaySize: .standard
        )

        return [
            FieldDefinition(
                id: CurioTutorialGuideSpec.titleFieldID,
                collectionID: colID,
                name: "Guide",
                kind: .text,
                sortOrder: 0,
                isPrimaryTitle: true,
                showInTable: true,
                showInCard: true
            ),
            FieldDefinition(
                id: CurioTutorialGuideSpec.completedFieldID,
                collectionID: colID,
                name: "Completed",
                kind: .checkbox,
                sortOrder: 1,
                showInTable: true,
                showInCard: true
            ),
            FieldDefinition(
                id: CurioTutorialGuideSpec.focusFieldID,
                collectionID: colID,
                name: "Focus",
                kind: .select,
                sortOrder: 2,
                isSubtitle: true,
                showInTable: true,
                showInCard: true,
                configuration: focusConfig
            ),
            FieldDefinition(
                id: CurioTutorialGuideSpec.keyIdeaFieldID,
                collectionID: colID,
                name: "Key Idea",
                kind: .multilineText,
                sortOrder: 3,
                showInTable: false,
                showInCard: true,
                configuration: keyIdeaConfig
            ),
            FieldDefinition(
                id: CurioTutorialGuideSpec.tryItNowFieldID,
                collectionID: colID,
                name: "Try It Now",
                kind: .group,
                sortOrder: 4,
                showInTable: false,
                showInCard: false,
                configuration: tryItConfig
            ),
            FieldDefinition(
                id: CurioTutorialGuideSpec.nextStepFieldID,
                collectionID: colID,
                name: "Next Step",
                kind: .documentReference,
                sortOrder: 5,
                showInTable: true,
                showInCard: false,
                configuration: nextStepConfig
            ),
            FieldDefinition(
                id: CurioTutorialGuideSpec.sampleQRFieldID,
                collectionID: colID,
                name: "Sample QR",
                kind: .barcode,
                sortOrder: 6,
                showInTable: false,
                showInCard: false,
                configuration: sampleQRConfig
            )
        ]
    }

    private func makeGettingStartedBlueprints() -> [GettingStartedGuideBlueprint] {
        [
            GettingStartedGuideBlueprint(
                id: CurioTutorialGuideSpec.startHereDocID,
                title: "1. Start Here: How Curio Works",
                focus: "Basics",
                keyIdea: "Curio organizes anything you want to remember—places, recipes, wishlists, gear, or projects—into customizable Collections. Check off each short guide here as you explore, or delete Getting Started anytime once you feel at home.",
                tryItSteps: [
                    "Check Completed above and watch the Progress bar at the top of Getting Started update.",
                    "Tap + to create your own collection from a template or start blank.",
                    "Open Next Step below to jump straight to Guide 2."
                ],
                nextStepID: CurioTutorialGuideSpec.fieldsAndViewsDocID,
                sampleQR: nil,
                isPinned: true
            ),
            GettingStartedGuideBlueprint(
                id: CurioTutorialGuideSpec.fieldsAndViewsDocID,
                title: "2. Custom Fields, Layouts & Live Totals",
                focus: "Fields & Views",
                keyIdea: "Every Collection has its own tailored fields—like dropdowns, checkboxes, ratings, photos, prices, dates, or formulas. You can view the exact same items as a List, Gallery, Table, Board, or Chart anytime.",
                tryItSteps: [
                    "Use the View switcher in the toolbar to flip Getting Started between List, Table, and Board.",
                    "Open Charts in the toolbar to see an instant breakdown of these guides by Focus.",
                    "Open Fields in any collection to add, rename, or reorder fields."
                ],
                nextStepID: CurioTutorialGuideSpec.notesAndClipsDocID,
                sampleQR: nil,
                isPinned: false
            ),
            GettingStartedGuideBlueprint(
                id: CurioTutorialGuideSpec.notesAndClipsDocID,
                title: "3. Notes, [[Links]] & Safari Web Clips",
                focus: "Notes & Clips",
                keyIdea: "Pair structured items with freeform notes and web research. Type [[ in any note to link directly to an item, and use the Safari Share Sheet to save articles, links, or quotes straight into Web Clips.",
                tryItSteps: [
                    "Open Guide 1 and scroll to Linked Notes to see a live note connected via [[1. Start Here: How Curio Works]].",
                    "In Safari, tap Share and choose Curio to save a page into Web Clips.",
                    "Turn any Web Clip into a structured item whenever you want to track status, price, or tags."
                ],
                nextStepID: CurioTutorialGuideSpec.barcodesDocID,
                sampleQR: nil,
                isPinned: false
            ),
            GettingStartedGuideBlueprint(
                id: CurioTutorialGuideSpec.barcodesDocID,
                title: "4. Barcodes, Product Lookup & QR Labels",
                focus: "Barcodes",
                keyIdea: "Scan product barcodes (ISBN, UPC, EAN) to look up details or jump to matching items in your library—or generate custom QR labels for storage bins, studio gear, and physical notebooks.",
                tryItSteps: [
                    "Tap the Sample QR code below to preview a scannable Curio deep-link to our Quick Tip Note.",
                    "Add a Barcode field to any collection to scan books, pantry staples, or electronics with your camera."
                ],
                nextStepID: CurioTutorialGuideSpec.privacyAndShortcutsDocID,
                sampleQR: CurioTutorialGuideSpec.sampleQRDeepLinkPayload,
                isPinned: false
            ),
            GettingStartedGuideBlueprint(
                id: CurioTutorialGuideSpec.privacyAndShortcutsDocID,
                title: "5. Privacy, Face ID & Shortcuts",
                focus: "Privacy & Shortcuts",
                keyIdea: "Your Curio library lives locally on your device with no account required and zero cloud tracking. Lock sensitive collections or individual Secret fields with Face ID / Touch ID, and automate capture with Apple Shortcuts.",
                tryItSteps: [
                    "Add a Secret field or turn on Collection Protection for private records you want locked behind biometrics.",
                    "Open Apple Shortcuts and search for Curio to log items, append notes, or search hands-free.",
                    "Revisit Welcome or restore Getting Started anytime from Settings → Help."
                ],
                nextStepID: nil,
                sampleQR: nil,
                isPinned: false
            )
        ]
    }
}
