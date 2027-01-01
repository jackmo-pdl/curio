import Foundation
import Testing
@testable import CurioCore

@Suite("Craft / Notion Block-Based Note Editor Engine Tests")
struct CurioCraftBlockEditorTests {

    @Test("Lossless Markdown round-trip across headings, lists, checklists, toggles, callouts, quotes, code, dividers, and database embeds")
    func losslessRoundTripAcrossAllCraftBlocks() throws {
        let sample = """
        # Launch Roadmap

        ## Architecture Milestones

        - [x] Ship Short Text and Long Text rich editor
        - [ ] Ship Craft block-based Note editor
          - [ ] Slash command menu
          - [x] Lossless Markdown serializer

        1. First phase
        2. Second phase
          1. Nested step A
          2. Nested step B

        :::callout tip
        Type `/` anywhere to transform or insert blocks.
        :::

        :::toggle[collapsed] Implementation Details
        Stored as clean, portable Markdown with zero vendor lock-in.
        :::

        > Design is how it works.

        ```swift
        let ready = true
        ```

        ---

        [[barcode:qr|https://curio.local]]

        [[card:Apple One Premier|SUBAP2]]

        Final body paragraph with **bold** and [[Apple One Premier|SUBAP2]].
        """

        let parsed = CurioCraftBlockEditorEngine.parse(sample)
        #expect(parsed.count == 18)
        #expect(parsed[0].kind == .heading(level: 1, text: "Launch Roadmap"))
        #expect(parsed[1].kind == .heading(level: 2, text: "Architecture Milestones"))
        #expect(parsed[2].kind == .checklistItem(isChecked: true, text: "Ship Short Text and Long Text rich editor"))
        #expect(parsed[4].indentLevel == 1)
        #expect(parsed[4].kind == .checklistItem(isChecked: false, text: "Slash command menu"))
        #expect(parsed[6].kind == .numberedItem(number: 1, text: "First phase"))
        #expect(parsed[7].kind == .numberedItem(number: 2, text: "Second phase"))
        #expect(parsed[8].indentLevel == 1)
        #expect(parsed[8].kind == .numberedItem(number: 1, text: "Nested step A"))
        #expect(parsed[10].kind == .calloutBlock(tone: .tip, body: "Type `/` anywhere to transform or insert blocks."))
        #expect(
            parsed[11].kind == .toggleBlock(
                title: "Implementation Details",
                body: "Stored as clean, portable Markdown with zero vendor lock-in.",
                isExpanded: false
            )
        )
        #expect(parsed[12].kind == .quoteBlock("Design is how it works."))
        #expect(parsed[13].kind == .codeBlock(language: "swift", code: "let ready = true"))
        #expect(parsed[14].kind == .divider(isThick: false))

        let serialized = CurioCraftBlockEditorEngine.serialize(parsed)
        #expect(serialized == sample)

        // Note sidebar preview & auto-derived title stay completely clean of `:::callout` / `:::toggle` markers
        let preview = CurioNoteMarkdownEngine.cleanListDisplayPreview(from: serialized, maxLines: 20)
        #expect(!preview.contains(":::callout"))
        #expect(!preview.contains(":::toggle"))
        #expect(preview.contains("Implementation Details"))
    }

    @Test("Slash `/` query filtering and in-place block transformation")
    func slashCommandFilteringAndExecution() throws {
        let initial = CurioCraftNoteBlock(kind: .paragraph("/todo"))
        let matchOpt = CurioCraftBlockEditorEngine.detectSlashQuery(in: initial.primaryEditableText)
        let match = try #require(matchOpt)
        #expect(match.query == "todo")
        #expect(match.commands.contains(.checklist))
        #expect(match.textRemovingSlashToken == "")

        let result = CurioCraftBlockEditorEngine.applySlashCommand(.checklist, toBlockID: initial.id, in: [initial])
        #expect(result.blocks.count == 1)
        #expect(result.blocks[0].kind == .checklistItem(isChecked: false, text: ""))

        // Mid-sentence ` /callout` preserves leading text when transforming block
        let midSentence = CurioCraftNoteBlock(kind: .paragraph("Important reminder /warn"))
        let midMatch = try #require(CurioCraftBlockEditorEngine.detectSlashQuery(in: midSentence.primaryEditableText))
        #expect(midMatch.commands.contains(.calloutWarning))
        #expect(midMatch.textRemovingSlashToken == "Important reminder")

        let transformed = CurioCraftBlockEditorEngine.applySlashCommand(
            .calloutWarning,
            toBlockID: midSentence.id,
            in: [midSentence]
        )
        #expect(transformed.blocks[0].kind == .calloutBlock(tone: .warning, body: "Important reminder"))
    }

    @Test("Live Markdown prefix shortcuts, Return list continuation & exit, Backspace unwrap/merge, and auto-renumbering")
    func liveTriggersKeyboardFlowAndRenumbering() throws {
        let p = CurioCraftNoteBlock(kind: .paragraph(""))
        let h2 = try #require(
            CurioCraftBlockEditorEngine.applyLiveMarkdownTriggerIfNeeded(
                blockID: p.id,
                updatedText: "## Release Notes",
                in: [p]
            )
        )
        #expect(h2.blocks[0].kind == .heading(level: 2, text: "Release Notes"))

        // Pressing Return on Heading creates a clean Body paragraph below
        let afterHeadingReturn = CurioCraftBlockEditorEngine.handleReturn(onBlockID: p.id, in: h2.blocks)
        #expect(afterHeadingReturn.blocks.count == 2)
        #expect(afterHeadingReturn.blocks[1].kind == .paragraph(""))

        // Typing `1. First item` turns paragraph into numbered list; Return creates `2. `; empty Return exits to paragraph
        let secondID = afterHeadingReturn.blocks[1].id
        let num1 = try #require(
            CurioCraftBlockEditorEngine.applyLiveMarkdownTriggerIfNeeded(
                blockID: secondID,
                updatedText: "1. First item",
                in: afterHeadingReturn.blocks
            )
        )
        #expect(num1.blocks[1].kind == .numberedItem(number: 1, text: "First item"))

        let num2 = CurioCraftBlockEditorEngine.handleReturn(onBlockID: secondID, in: num1.blocks)
        #expect(num2.blocks.count == 3)
        #expect(num2.blocks[2].kind == .numberedItem(number: 2, text: ""))

        // Pressing Return on empty numbered item exits cleanly to plain paragraph
        let num2ID = num2.blocks[2].id
        let exited = CurioCraftBlockEditorEngine.handleReturn(onBlockID: num2ID, in: num2.blocks)
        #expect(exited.blocks[2].kind == .paragraph(""))

        // Multi-line Markdown paste inside a single paragraph auto-expands into discrete typed blocks
        let pasted = try #require(
            CurioCraftBlockEditorEngine.applyLiveMarkdownTriggerIfNeeded(
                blockID: num2ID,
                updatedText: "### Quick Checklist\n- [ ] Pack charger\n- [x] Sync vault",
                in: exited.blocks
            )
        )
        #expect(pasted.blocks.count == 5)
        #expect(pasted.blocks[2].kind == .heading(level: 3, text: "Quick Checklist"))
        #expect(pasted.blocks[3].kind == .checklistItem(isChecked: false, text: "Pack charger"))
        #expect(pasted.blocks[4].kind == .checklistItem(isChecked: true, text: "Sync vault"))

        // Backspace on checklist item unwraps it to paragraph while preserving its text
        let lastID = pasted.blocks[4].id
        let unwrapped = CurioCraftBlockEditorEngine.handleBackspaceOnEmptyOrStart(onBlockID: lastID, in: pasted.blocks)
        #expect(unwrapped.blocks[4].kind == .paragraph("Sync vault"))
    }
}
