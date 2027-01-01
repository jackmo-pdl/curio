import Foundation
import Testing
@testable import CurioCore

@Suite("Short Text / Long Text Field Naming, Automatic Rich Text Engine & Unified Linked Notes")
struct CurioRichTextEngineTests {

    @Test("FieldKind display names rename Text -> Short Text and Rich / Long Text -> Long Text while keeping rawValue stability")
    func fieldKindDisplayNamesAndRawValues() throws {
        #expect(FieldKind.text.displayName == "Short Text")
        #expect(FieldKind.multilineText.displayName == "Long Text")
        #expect(FieldKind.text.rawValue == "text")
        #expect(FieldKind.multilineText.rawValue == "multilineText")
        #expect(FieldKind.multilineText.symbolName == "doc.richtext")
        #expect(FieldKind.multilineText.needsFieldsCatalogInfoButton == true)

        let encodedText = try JSONEncoder().encode(FieldKind.text)
        let encodedLong = try JSONEncoder().encode(FieldKind.multilineText)
        #expect(try JSONDecoder().decode(FieldKind.self, from: encodedText) == .text)
        #expect(try JSONDecoder().decode(FieldKind.self, from: encodedLong) == .multilineText)
    }

    @Test("Rich block parser handles headings, checklists, bullets, numbered lists, quotes, code fences, and dividers")
    func parseStructuredRichBlocks() {
        let sample = """
        # Tasting Profile
        ## Aroma
        - [ ] Grind 18g beans
          - [x] Preheat portafilter
        - Bright citrus
        1. Bloom 30s
        2. Pour to 300g
        > Washed Ethiopian heirloom
        ---
        ```json
        {"tds": 1.38}
        ```
        Final **velvety** finish.
        """

        let blocks = CurioRichTextEngine.parseBlocks(sample)
        #expect(blocks.count == 11)
        #expect(blocks[0].kind == .heading(level: 1, text: "Tasting Profile"))
        #expect(blocks[1].kind == .heading(level: 2, text: "Aroma"))
        #expect(blocks[2].kind == .checklist(isChecked: false, indentLevel: 0, text: "Grind 18g beans", lineIndex: 2))
        #expect(blocks[3].kind == .checklist(isChecked: true, indentLevel: 1, text: "Preheat portafilter", lineIndex: 3))
        #expect(blocks[4].kind == .bullet(indentLevel: 0, text: "Bright citrus"))
        #expect(blocks[5].kind == .numbered(number: 1, indentLevel: 0, text: "Bloom 30s"))
        #expect(blocks[6].kind == .numbered(number: 2, indentLevel: 0, text: "Pour to 300g"))
        #expect(blocks[7].kind == .quote(text: "Washed Ethiopian heirloom"))
        #expect(blocks[8].kind == .divider)
        #expect(blocks[9].kind == .codeFence(language: "json", code: "{\"tds\": 1.38}"))
        #expect(blocks[10].kind == .paragraph(text: "Final **velvety** finish."))

        let stats = CurioRichTextEngine.checklistStats(in: sample)
        #expect(stats.completed == 1)
        #expect(stats.total == 2)
    }

    @Test("Interactive checklist toggle preserves indentation and marker style")
    func interactiveChecklistToggle() {
        let md = "- [ ] First\n  * [x] Nested item"
        let toggledFirst = CurioRichTextEngine.toggleChecklist(in: md, atLineIndex: 0)
        #expect(toggledFirst == "- [x] First\n  * [x] Nested item")

        let toggledNested = CurioRichTextEngine.toggleChecklist(in: toggledFirst, atLineIndex: 1)
        #expect(toggledNested == "- [x] First\n  * [ ] Nested item")
    }

    @Test("Selection-aware inline and block formatting commands wrap and unwrap cleanly")
    func selectionAwareFormattingCommands() {
        let raw = "Hello world"
        let wrappedBold = CurioRichTextEngine.apply(.bold, to: raw, utf16Location: 6, utf16Length: 5)
        #expect(wrappedBold.text == "Hello **world**")
        #expect(wrappedBold.utf16Location == 8)
        #expect(wrappedBold.utf16Length == 5)

        let unwrappedBold = CurioRichTextEngine.apply(
            .bold,
            to: wrappedBold.text,
            utf16Location: wrappedBold.utf16Location,
            utf16Length: wrappedBold.utf16Length
        )
        #expect(unwrappedBold.text == "Hello world")

        let boldAndItalic = CurioRichTextEngine.apply(
            .italic,
            to: wrappedBold.text,
            utf16Location: wrappedBold.utf16Location,
            utf16Length: wrappedBold.utf16Length
        )
        #expect(boldAndItalic.text == "Hello ***world***")

        let lines = "Step one\nStep two"
        let numbered = CurioRichTextEngine.apply(.numberedList, to: lines, utf16Location: 0, utf16Length: (lines as NSString).length)
        #expect(numbered.text == "1. Step one\n2. Step two")

        let checklist = CurioRichTextEngine.apply(.checklist, to: numbered.text, utf16Location: 0, utf16Length: (numbered.text as NSString).length)
        #expect(checklist.text == "- [ ] Step one\n- [ ] Step two")

        let urlRaw = "See https://curiodb.app"
        let linked = CurioRichTextEngine.apply(.link, to: urlRaw, utf16Location: 4, utf16Length: 19)
        #expect(linked.text == "See [Link](https://curiodb.app)")
    }

    @Test("Smart Return key continues checklists, bullets, and numbered lists and exits on empty item")
    func smartReturnContinuationAndExit() {
        let checklist = "- [ ] Pack passport"
        let nextCheck = CurioRichTextEngine.handleReturnKey(
            in: checklist,
            utf16Location: (checklist as NSString).length,
            utf16Length: 0
        )
        #expect(nextCheck?.text == "- [ ] Pack passport\n- [ ] ")

        if let nextCheck {
            let exited = CurioRichTextEngine.handleReturnKey(
                in: nextCheck.text,
                utf16Location: nextCheck.utf16Location,
                utf16Length: 0
            )
            #expect(exited?.text == "- [ ] Pack passport\n")
        }

        let numbered = "1. First step"
        let nextNum = CurioRichTextEngine.handleReturnKey(
            in: numbered,
            utf16Location: (numbered as NSString).length,
            utf16Length: 0
        )
        #expect(nextNum?.text == "1. First step\n2. ")
    }

    @Test("Long Text preview strips Markdown formatting tokens cleanly for list and table summaries")
    func cleanPreviewStripsMarkdownTokens() {
        let rich = "# Heading\n- [x] **Roast** ~~old~~ `light` notes"
        let preview = CurioNoteMarkdownEngine.cleanListDisplayPreview(from: rich)
        #expect(!preview.contains("**"))
        #expect(!preview.contains("~~"))
        #expect(!preview.contains("`"))
        #expect(!preview.contains("# "))
        #expect(preview.contains("Heading"))
        #expect(preview.contains("Roast old light notes"))
    }

    // MARK: - Step 2: Unified Linked Notes Engine Tests

    @MainActor
    @Test("Unified Linked Notes: existing-note picker, inline rich composer, inline checklist toggle, and unlink without deletion")
    func unifiedLinkedNotesExistingPickerInlineComposerAndUnlink() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("curio-unified-linked-notes-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let store = try CurioVaultSessionStore(storageRootURL: dir, secretStore: InMemorySecretStore())
        defer { store.close() }

        _ = try store.ensureQuickNotesInitialized(seedStarterNoteIfFirstTime: false, scheduleSync: false)
        let notebook = try store.createNotebook(name: "Maintenance Log", iconName: "wrench.and.screwdriver", accentHex: "#007AFF", scheduleSync: false)
        let gearCol = try store.createBlankCollection(name: "Espresso Gear", iconName: "cup.and.saucer.fill", accentHex: "#C77D3B", scheduleSync: false)
        let rawTitleField = store.fields(for: gearCol.id).first(where: \.isPrimaryTitle)
        let titleField = try #require(rawTitleField)
        let machine = try #require(
            try store.createDocument(
                in: gearCol.id,
                initialValues: [titleField.id: .text("Linea Micra")],
                scheduleSync: false
            )
        )

        // 1. Existing note discovery + linking
        let existingNote = try store.createNote(
            in: notebook.id,
            title: "Water Filtration Spec",
            bodyMarkdown: "Target 70 ppm hardness",
            scheduleSync: false
        )
        let candidatesBefore = store.linkableNotesForDocument(machine.id, matching: "filtration")
        #expect(candidatesBefore.count == 1)
        #expect(candidatesBefore[0].id == existingNote.id)
        #expect(candidatesBefore[0].isAlreadyLinked == false)

        _ = try store.appendDocumentLinkToNote(noteID: existingNote.id, targetDocumentID: machine.id, scheduleSync: false)
        let candidatesAfter = store.linkableNotesForDocument(machine.id, matching: "filtration")
        #expect(candidatesAfter.first?.isAlreadyLinked == true)
        #expect(store.notesMentioningDocument(machine.id).map(\.id).contains(existingNote.id))

        // 2. Inline rich composer creates a linked note with smart derived title & clean inline display
        let composedMarkdown = """
        # Quarterly Boiler Service
        - [ ] Flush grouphead
        - [x] Replace silicone gasket
        """
        let createdInline = try store.createLinkedNoteFromInlineComposer(
            for: machine.id,
            markdown: composedMarkdown,
            in: notebook.id,
            embedPreviewCard: true,
            scheduleSync: false
        )
        let createdPayload = store.readNotePayload(for: createdInline)
        #expect(createdPayload.title == "Quarterly Boiler Service")
        #expect(store.notesMentioningDocument(machine.id).map(\.id).contains(createdInline.id))

        // Inline display strips the self-referencing leading preview card while preserving lineIndexOffset
        let display = store.linkedNoteInlineDisplay(for: createdInline, excludingSelfLinkTo: machine.id)
        #expect(!display.markdown.contains("[[card:"))
        #expect(display.checklistStats.completed == 1)
        #expect(display.checklistStats.total == 2)

        // Toggling preview line 1 (`- [ ] Flush grouphead`) mutates the exact underlying line in the note
        _ = try store.toggleLinkedNoteChecklistLine(
            noteID: createdInline.id,
            previewLineIndex: 1,
            lineIndexOffset: display.lineIndexOffset,
            scheduleSync: false
        )
        let updatedDisplay = store.linkedNoteInlineDisplay(for: createdInline, excludingSelfLinkTo: machine.id)
        #expect(updatedDisplay.checklistStats.completed == 2)
        #expect(updatedDisplay.checklistStats.total == 2)

        // 3. Unlinking keeps the note intact in its Notebook and does not re-link upon subsequent note edits
        _ = try store.unlinkDocumentFromNote(noteID: createdInline.id, targetDocumentID: machine.id, scheduleSync: false)
        #expect(store.documentsByID[createdInline.id] != nil)
        #expect(!store.notesMentioningDocument(machine.id).map(\.id).contains(createdInline.id))

        let postUnlinkPayload = store.readNotePayload(for: try #require(store.documentsByID[createdInline.id]))
        _ = try store.updateNoteContent(
            noteID: createdInline.id,
            bodyMarkdown: postUnlinkPayload.bodyMarkdown + "\nChecked steam wand tip.",
            scheduleSync: false
        )
        #expect(!store.notesMentioningDocument(machine.id).map(\.id).contains(createdInline.id))
    }

    @MainActor
    @Test("Unified Linked Notes enforces SEC-06 title redaction across lock boundaries and auto-selects Protected Notebook")
    func unifiedLinkedNotesSec06LockBoundaryEnforcement() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("curio-unified-linked-sec06-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let store = try CurioVaultSessionStore(storageRootURL: dir, secretStore: InMemorySecretStore())
        defer { store.close() }

        let quickNotes = try store.ensureQuickNotesInitialized(seedStarterNoteIfFirstTime: false, scheduleSync: false)
        let recoveryKey = try #require(try store.vaultKeyManager.ensureProvisionedAndReadRecoveryKey())

        var protectedCol = try store.createBlankCollection(name: "Identity Vault", iconName: "lock.shield", accentHex: "#4F46E5", scheduleSync: false)
        protectedCol.isLocked = true
        try store.updateCollection(protectedCol)
        try store.unlockVaultWithPassphraseOrKey(recoveryKey, targetCollectionID: protectedCol.id)

        let rawTitleField = store.fields(for: protectedCol.id).first(where: \.isPrimaryTitle)
        let titleField = try #require(rawTitleField)
        let secretDoc = try #require(
            try store.createDocument(
                in: protectedCol.id,
                initialValues: [titleField.id: .text("SECRET_PASSPORT_X99")],
                scheduleSync: false
            )
        )

        // Saving into unlocked Quick Notes redacts the protected item's plaintext title in the card token
        let fallbackQuickNote = try store.createLinkedNoteFromInlineComposer(
            for: secretDoc.id,
            markdown: "- [ ] Renew 6 months prior to travel",
            in: nil,
            embedPreviewCard: true,
            scheduleSync: false
        )
        #expect(fallbackQuickNote.collectionID == quickNotes.id)
        let qnPayload = store.readNotePayload(for: fallbackQuickNote)
        #expect(!qnPayload.title.contains("SECRET_PASSPORT_X99"))
        #expect(!qnPayload.bodyMarkdown.contains("SECRET_PASSPORT_X99"))
        #expect(qnPayload.bodyMarkdown.contains("[[card:doc:\(secretDoc.shortID)]]"))

        // When an unlocked Protected Notebook exists, default destination routes automatically to the Protected Notebook
        var protectedNotebook = try store.createNotebook(name: "Encrypted Notes", iconName: "lock.doc", accentHex: "#4F46E5", scheduleSync: false)
        protectedNotebook.isLocked = true
        try store.updateCollection(protectedNotebook)
        try store.unlockVaultWithPassphraseOrKey(recoveryKey, targetCollectionID: protectedNotebook.id)

        #expect(store.defaultLinkedNoteDestinationContainerID(for: protectedCol) == protectedNotebook.id)
        let routedProtectedNote = try store.createLinkedNoteFromInlineComposer(
            for: secretDoc.id,
            markdown: "Stored inside encrypted notebook",
            in: nil,
            embedPreviewCard: true,
            scheduleSync: false
        )
        #expect(routedProtectedNote.collectionID == protectedNotebook.id)
    }

    @MainActor
    @Test("Legacy pageBodyMarkdown promotes cleanly into a Linked Note and clears pageBodyMarkdown")
    func promoteLegacyPageBodyToLinkedNote() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("curio-promote-pagebody-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let store = try CurioVaultSessionStore(storageRootURL: dir, secretStore: InMemorySecretStore())
        defer { store.close() }

        _ = try store.ensureQuickNotesInitialized(seedStarterNoteIfFirstTime: false, scheduleSync: false)
        let booksCol = try store.createBlankCollection(name: "Library", iconName: "books.vertical.fill", accentHex: "#34C759", scheduleSync: false)
        let rawTitleField = store.fields(for: booksCol.id).first(where: \.isPrimaryTitle)
        let titleField = try #require(rawTitleField)
        let book = try #require(
            try store.createDocument(
                in: booksCol.id,
                initialValues: [titleField.id: .text("Designing Data-Intensive Applications")],
                scheduleSync: false
            )
        )

        _ = try store.updateDocumentPageBody("### Lending History\n- [ ] Lent to Alex on Tuesday", for: book.id, scheduleSync: false)
        #expect(store.documentsByID[book.id]?.hasPageBody == true)

        let promoted = try #require(
            try store.promoteDocumentPageBodyToLinkedNote(for: book.id, scheduleSync: false)
        )
        #expect(store.documentsByID[book.id]?.hasPageBody == false)
        #expect(store.notesMentioningDocument(book.id).map(\.id) == [promoted.id])
        let payload = store.readNotePayload(for: promoted)
        #expect(payload.title == "Lending History")
        #expect(payload.bodyMarkdown.contains("- [ ] Lent to Alex on Tuesday"))
    }
}
