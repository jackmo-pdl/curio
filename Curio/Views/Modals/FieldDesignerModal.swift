import AppIntents
import AppKit
import CoreImage.CIFilterBuiltins
import CryptoKit
import CurioCore
import SwiftUI
import UniformTypeIdentifiers

// MARK: - `Edit field` Screen (`media_...feb469b7.jpg`)

struct EditFieldView: View {
    @Bindable var store: WorkspaceStore
    @State private var field: FieldDefinition
    var onBack: () -> Void
    var onSave: (FieldDefinition) -> Void
    var onDelete: (UUID) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @State private var newOptionText: String = ""
    @State private var draftSharedPicklist: PicklistDefinition?
    @State private var showCreateSharedListInput: Bool = false
    @State private var newSharedListName: String = ""
    @State private var createInverseOnSave: Bool
    @State private var customInverseName: String = ""
    @State private var formulaInsertRequest: FormulaInsertRequest?
    @State private var conditionalFormulaInsertRequest: FormulaInsertRequest?
    @State private var showFormulaGuideSheet: Bool = false

    init(
        store: WorkspaceStore,
        initialField: FieldDefinition,
        onBack: @escaping () -> Void,
        onSave: @escaping (FieldDefinition) -> Void,
        onDelete: @escaping (UUID) -> Void
    ) {
        self.store = store
        self.onBack = onBack
        self.onSave = onSave
        self.onDelete = onDelete
        let isNew = !store.activeFields.contains(where: { $0.id == initialField.id })
        self._field = State(initialValue: initialField)
        self._createInverseOnSave = State(initialValue: isNew && (initialField.kind == .documentReference || initialField.kind == .documents))
    }

    var body: some View {
        let isExisting = store.activeFields.contains(where: { $0.id == field.id })
        let groupingMode = store.activeCollection?.groupingMode ?? .dividers

        return ScrollView {
            VStack(alignment: .leading, spacing: CurioFormMetrics.cardSpacing) {
                // 0. Field Type Summary & `"i"` Explanation Banner
                    CurioFormCard {
                        HStack(spacing: 11) {
                            Image(systemName: field.kind.symbolName)
                                .font(CurioTypography.sheetTitle)
                                .foregroundStyle(Color.accentColor)
                                .frame(width: 28, height: 28)
                                .background(Color.accentColor.opacity(0.11), in: RoundedRectangle(cornerRadius: 7.5, style: .continuous))

                            Text(field.kind.displayName)
                                .font(CurioTypography.rowTitleSemibold)
                                .foregroundStyle(.primary)

                            Spacer(minLength: 12)

                            CurioInfoTooltipButton(
                                title: field.kind.displayName,
                                message: field.kind.tooltipExplanation,
                                example: field.kind.tooltipExample,
                                iconSize: 17,
                                hitDiameter: 28
                            )
                        }
                        .frame(maxWidth: .infinity, minHeight: CurioFormMetrics.rowMinHeight, alignment: .leading)
                        .padding(.leading, CurioFormMetrics.rowLeadingPadding)
                        .padding(.trailing, 11)
                        .padding(.vertical, 9)
                    }

                    // 1. Field Name & Required Card
                    CurioFormCard {
                        CurioFormLabeledTextFieldRow(
                            "Name",
                            text: $field.name,
                            prompt: "Field name",
                            isRequired: true
                        )

                        if !field.kind.isComputed && !field.isPrimaryTitle {
                            CurioFormDivider()
                            CurioFormToggleRow(
                                "Required field",
                                isOn: $field.isRequired,
                                subtitle: "Highlights this field as required when creating or editing items."
                            )
                        }
                    }

                    // 2. Type-Specific Configuration Card
                    typeSpecificCard

                    // 3. `Style`: `Title` vs `Detail` (Single exclusive Title per collection)
                    let siblingTitleField = store.activeFields.first(where: { $0.id != field.id && $0.isPrimaryTitle })
                    VStack(alignment: .leading, spacing: 6) {
                        CurioSectionHeader(
                            "Style",
                            subtitle: (field.listStyle == .title && siblingTitleField != nil)
                                ? "Selecting Title replaces \"\(siblingTitleField!.name)\" as this collection's title field."
                                : nil
                        )

                        CurioFormCard {
                            ForEach(FieldListStyle.allCases) { style in
                                CurioFormCheckmarkRow(
                                    style.displayName,
                                    isSelected: field.listStyle == style
                                ) {
                                    field.listStyle = style
                                }

                                if style == .title {
                                    CurioFormDivider()
                                }
                            }
                        }
                    }

                    // 4. `Visibility`: `Show in list`, `Show in document`, `Hide if empty` & Conditional Visibility
                    VStack(alignment: .leading, spacing: 6) {
                        CurioSectionHeader("Visibility")

                        CurioFormCard {
                            CurioFormToggleRow(
                                "Show in list",
                                isOn: $field.showInList,
                                subtitle: field.isPrimaryTitle
                                    ? "The collection's Title field is always shown in the document list."
                                    : "Displays this field on its own line beneath the document title."
                            )
                            .disabled(field.isPrimaryTitle)

                            CurioFormDivider()

                            CurioFormToggleRow(
                                "Show in document",
                                isOn: $field.showInDocument,
                                subtitle: "Displays this field on the document detail page."
                            )

                            if !field.isPrimaryTitle {
                                CurioFormDivider()

                                CurioFormToggleRow(
                                    "Hide if empty",
                                    isOn: $field.configuration.hideIfEmpty,
                                    subtitle: "Hides empty values on both the collection page and the document detail page."
                                )

                                CurioFormDivider()
                                conditionalVisibilityControls
                            }
                        }
                    }

                    // 5. `List`: `Show caption`, `Number of lines`
                    if field.showInList && field.listStyle == .detail {
                        VStack(alignment: .leading, spacing: 6) {
                            CurioSectionHeader("List")

                            CurioFormCard {
                                CurioFormToggleRow(
                                    "Show caption",
                                    isOn: $field.configuration.showCaptionInList
                                )

                                CurioFormDivider()

                                CurioFormControlRow("Number of lines") {
                                    Picker("Number of lines", selection: $field.configuration.multipleLinesInList) {
                                        Text("Single line").tag(false)
                                        Text("Multiple lines").tag(true)
                                    }
                                    .labelsHidden()
                                    .fixedSize()
                                }
                            }
                        }
                    }

                    // 6. `Layout`: `Add divider` (+ optional Section Title)
                    CurioFormCard {
                        CurioFormToggleRow(
                            "Add divider",
                            isOn: $field.configuration.addDividerAfter
                        )

                        if groupingMode == .sections {
                            CurioFormDivider()
                            CurioFormLabeledTextFieldRow(
                                "Section title",
                                text: Binding(
                                    get: { field.configuration.sectionTitle ?? "" },
                                    set: { field.configuration.sectionTitle = $0.isEmpty ? nil : $0 }
                                ),
                                prompt: "Header above this card"
                            )
                        }
                    }

                    // 8. Delete Field Button (if existing)
                    if isExisting {
                        CurioFormCard {
                            Button(role: .destructive) {
                                onDelete(field.id)
                            } label: {
                                HStack {
                                    Spacer()
                                    Text("Delete Field")
                                        .font(CurioTypography.rowTitleSelected)
                                        .foregroundStyle(.red)
                                    Spacer()
                                }
                                .frame(maxWidth: .infinity, minHeight: CurioFormMetrics.rowMinHeight)
                                .contentShape(Rectangle())
                            }
                            .curioInteractiveRowStyle()
                        }
                    }
                }
                .padding(.horizontal, CurioFormMetrics.sheetHorizontalPadding)
                .padding(.top, 4)
                .padding(.bottom, 24)
        }
        .curioFluidScroll {
            // Header: `<` | `Edit field` | `✓`
            ZStack {
                HStack {
                    Button {
                        flushPendingSharedPicklistIfNeeded()
                        onBack()
                    } label: {
                        CurioMacToolbarIcon("chevron.backward")
                            .frame(width: 24, height: 24)
                    }
                    .curioGlassButton(shape: .circle)
                    .help("Back to Fields")
                    .accessibilityLabel("Back to Fields")

                    Spacer()

                    Button {
                        flushPendingSharedPicklistIfNeeded()
                        onSave(field)
                        if (field.kind == .documentReference || field.kind == .documents) && createInverseOnSave {
                            store.createReciprocalInverseFieldIfNeeded(
                                sourceCollectionID: field.collectionID,
                                sourceField: field,
                                customInverseName: customInverseName
                            )
                        }
                    } label: {
                        CurioMacToolbarIcon("checkmark")
                            .frame(width: 24, height: 24)
                    }
                    .curioGlassButton(prominent: true, shape: .circle)
                    .help("Save")
                    .accessibilityLabel("Save")
                    .keyboardShortcut(.defaultAction)
                }

                Text(isExisting ? "Edit field" : "New field")
                    .font(CurioTypography.sheetTitle)
            }
            .padding(.horizontal, CurioSpacing.lg)
            .frame(height: CurioSpacing.sheetHeaderHeight)
        }
        .task(id: draftSharedPicklist) {
            guard let pending = draftSharedPicklist else { return }
            try? await Task.sleep(nanoseconds: 350_000_000)
            guard !Task.isCancelled else { return }
            if draftSharedPicklist == pending {
                store.savePicklist(pending)
                draftSharedPicklist = nil
            }
        }
        .onDisappear {
            flushPendingSharedPicklistIfNeeded()
        }
    }

    @ViewBuilder
    private var typeSpecificCard: some View {
        switch field.kind {
        case .currency:
            VStack(alignment: .leading, spacing: 6) {
                CurioSectionHeader("Currency")

                CurioFormCard {
                    CurioFormControlRow("Currency Code") {
                        Picker(
                            "",
                            selection: Binding(
                                get: { field.configuration.currencyCode ?? "USD" },
                                set: { field.configuration.currencyCode = $0 }
                            )
                        ) {
                            ForEach(["USD", "EUR", "GBP", "CAD", "AUD", "JPY"], id: \.self) { code in
                                Text(code).tag(code)
                            }
                        }
                        .labelsHidden()
                        .fixedSize()
                    }
                }
            }

        case .select, .multiSelect:
            listItemAndSetConfigCard

        case .documentReference, .documents:
            documentReferenceConfigCard

        case .inverseRelationship:
            inverseRelationshipConfigCard

        case .group:
            groupConfigCard

        case .formula:
            formulaConfigCard

        case .summary:
            summaryRollupConfigCard

        case .codeBlock:
            VStack(alignment: .leading, spacing: 6) {
                CurioSectionHeader("Code Block")

                CurioFormCard {
                    CurioFormControlRow("Default Language") {
                        Picker(
                            "",
                            selection: Binding(
                                get: { CodeBlockLanguage.fromAlias(field.configuration.codeLanguage) ?? .auto },
                                set: { field.configuration.codeLanguage = $0.rawValue }
                            )
                        ) {
                            ForEach(CodeBlockLanguage.allCases) { lang in
                                Text(lang.displayName).tag(lang)
                            }
                        }
                        .labelsHidden()
                        .fixedSize()
                    }

                    CurioFormDivider()

                    CurioFormToggleRow(
                        "Show line numbers",
                        isOn: $field.configuration.showCodeLineNumbers
                    )
                }
            }

        case .date:
            VStack(alignment: .leading, spacing: 6) {
                CurioSectionHeader("Date Alerts & Reminders")

                CurioFormCard {
                    CurioFormToggleRow(
                        "Local expiry / reminder notification",
                        isOn: $field.configuration.dateAlertEnabled
                    )

                    if field.configuration.dateAlertEnabled {
                        CurioFormDivider()

                        CurioFormControlRow("Notify") {
                            Picker("Notify", selection: $field.configuration.dateAlertLeadOffset) {
                                ForEach(DateAlertLeadOffset.allCases) { lead in
                                    Text(lead.displayName).tag(lead)
                                }
                            }
                            .labelsHidden()
                            .fixedSize()
                        }

                        CurioFormDivider()

                        CurioFormControlRow("Repeat") {
                            Picker("Repeat", selection: $field.configuration.dateAlertRepeatRule) {
                                ForEach(DateAlertRepeatRule.allCases) { rule in
                                    Text(rule.displayName).tag(rule)
                                }
                            }
                            .labelsHidden()
                            .fixedSize()
                        }
                    }
                }
            }

        case .barcode:
            VStack(alignment: .leading, spacing: 6) {
                CurioSectionHeader("Barcode & QR Code")

                CurioFormCard {
                    CurioFormControlRow(
                        "Format",
                        helpTitle: "Barcode Format",
                        helpMessage: CurioBarcodeFriendlyCopy.plainSubtitle(for: field.configuration.barcodeSymbology)
                    ) {
                        Picker("Format", selection: $field.configuration.barcodeSymbology) {
                            ForEach(BarcodeSymbologyKind.allCases) { sym in
                                Text(CurioBarcodeFriendlyCopy.friendlyTitle(for: sym)).tag(sym)
                            }
                        }
                        .labelsHidden()
                        .fixedSize()
                    }

                    CurioFormDivider()

                    CurioFormControlRow("Size in Document") {
                        Picker("Size in Document", selection: $field.configuration.barcodeDisplaySize) {
                            ForEach(BarcodeDisplaySize.allCases) { size in
                                Text(size.displayName).tag(size)
                            }
                        }
                        .labelsHidden()
                        .fixedSize()
                    }
                }
            }

        case .address:
            VStack(alignment: .leading, spacing: 6) {
                CurioSectionHeader("Address & Map")

                CurioFormCard {
                    CurioFormControlRow("Map in Document") {
                        Picker("Map in Document", selection: $field.configuration.documentMapDisplay) {
                            ForEach(AddressMapDisplaySize.allCases) { size in
                                Text(size.displayName).tag(size)
                            }
                        }
                        .labelsHidden()
                        .fixedSize()
                    }

                    CurioFormDivider()

                    CurioFormControlRow("Map in Collection") {
                        Picker("Map in Collection", selection: $field.configuration.collectionMapDisplay) {
                            ForEach(AddressMapDisplaySize.allCases) { size in
                                Text(size.displayName).tag(size)
                            }
                        }
                        .labelsHidden()
                        .fixedSize()
                    }
                }
            }

        case .image:
            VStack(alignment: .leading, spacing: 6) {
                CurioSectionHeader("Image Options")

                CurioFormCard {
                    CurioFormToggleRow(
                        "Use as Preferred Card Image",
                        isOn: $field.isCoverImage,
                        iconName: "rectangle.grid.2x2",
                        subtitle: "Prioritized on Gallery, Board, and List cards in Automatic mode"
                    )

                    CurioFormDivider()

                    CurioFormToggleRow(
                        "Allow Web Image & Logo Search",
                        isOn: $field.configuration.allowWebImageSearch,
                        iconName: "globe",
                        subtitle: "Requires Offline Mode to be turned off"
                    )
                }
            }

        case .attachment:
            VStack(alignment: .leading, spacing: 6) {
                CurioSectionHeader("File & OCR Search")

                CurioFormCard {
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: "doc.text.magnifyingglass")
                            .font(CurioTypography.rowTitleSemibold)
                            .foregroundStyle(.secondary)
                            .padding(.top, 1)
                        Text("Supports PDFs, scanned receipts, manuals, and files up to 50 MB. Unlocked collections index extracted PDF & on-device Vision OCR text for instant search; locked collections encrypt attachments with AES-256-GCM and omit search indexing.")
                            .font(CurioTypography.secondaryMeta)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                    .padding(.vertical, 10)
                }
            }

        default:
            EmptyView()
        }
    }

    // MARK: `Single-Select` & `Multi-Select` Configuration Card

    private func flushPendingSharedPicklistIfNeeded() {
        if let pending = draftSharedPicklist {
            store.savePicklist(pending)
            draftSharedPicklist = nil
        }
    }

    private var listItemAndSetConfigCard: some View {
        let activeSharedList: PicklistDefinition? = field.configuration.sharedPicklistID.flatMap { id in
            if let draft = draftSharedPicklist, draft.id == id {
                return draft
            }
            return store.picklists.first(where: { $0.id == id })
        }

        return VStack(alignment: .leading, spacing: 6) {
            CurioSectionHeader(
                "Selection Options",
                helpTitle: "Single-Select vs Multi-Select & Shared Lists",
                helpMessage: "• Single-Select: picks ONE option per document (ideal for Status or Kanban columns).\n• Multi-Select: toggles MULTIPLE color-coded options or tags per document.\n• Shared List: reuses the same option set across multiple collections.",
                helpExample: "CONTAINS({Genres}, \"Sci-Fi\")\nCOUNT_ITEMS({Genres})"
            )

            CurioFormCard {
                CurioFormControlRow("Selection Mode") {
                    Picker(
                        "",
                        selection: Binding(
                            get: { field.kind == .multiSelect },
                            set: { isMulti in
                                field.kind = isMulti ? .multiSelect : .select
                            }
                        )
                    ) {
                        Text("Single").tag(false)
                        Text("Multiple").tag(true)
                    }
                    .labelsHidden()
                    .fixedSize()
                }

                CurioFormDivider()

                CurioFormControlRow("Options Source") {
                    Picker("Options Source", selection: $field.configuration.sharedPicklistID) {
                        Text("Custom").tag(UUID?.none)
                        ForEach(store.picklists) { list in
                            Text("Shared: \(list.name)").tag(UUID?.some(list.id))
                        }
                    }
                    .labelsHidden()
                    .fixedSize()
                }

                CurioFormDivider()

                // Inline Create New Shared List bar
                if showCreateSharedListInput {
                    HStack(spacing: 8) {
                        TextField(
                            "",
                            text: $newSharedListName,
                            prompt: Text("New Shared List name…").foregroundStyle(.secondary.opacity(0.55))
                        )
                        .textFieldStyle(.plain)
                        .font(CurioTypography.rowTitle)
                        .onSubmit { createSharedListInline() }
                        Button {
                            createSharedListInline()
                        } label: {
                            Image(systemName: "checkmark.circle.fill")
                                .font(CurioTypography.text(size: 16))
                                .foregroundStyle(
                                    newSharedListName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                        ? Color.secondary.opacity(0.4)
                                        : Color.accentColor
                                )
                        }
                        .buttonStyle(.plain)
                        .disabled(newSharedListName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        .help("Create Shared List")
                        .accessibilityLabel("Create Shared List")

                        Button {
                            showCreateSharedListInput = false
                            newSharedListName = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(CurioTypography.text(size: 16))
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                        .help("Cancel")
                        .accessibilityLabel("Cancel")
                    }
                    .frame(maxWidth: .infinity, minHeight: CurioFormMetrics.rowMinHeight)
                    .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                    .padding(.vertical, 8)
                    CurioFormDivider()
                } else {
                    HStack {
                        Button {
                            newSharedListName = field.name.isEmpty ? "Shared List" : field.name
                            showCreateSharedListInput = true
                        } label: {
                            Label("New Shared List from Options…", systemImage: "plus.rectangle.on.folder")
                                .font(CurioTypography.secondaryMetaMedium)
                                .foregroundStyle(Color.accentColor)
                        }
                        .buttonStyle(.plain)
                        Spacer()
                    }
                    .frame(maxWidth: .infinity, minHeight: 38)
                    .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                    .padding(.vertical, 7)
                    CurioFormDivider()
                }

                // Options Editor (edits either Custom Inline Options OR the selected Shared List directly!)
                if let shared = activeSharedList {
                    ForEach(Array(shared.options.enumerated()), id: \.element.id) { idx, opt in
                        HStack(spacing: 10) {
                            Menu {
                                ForEach(CurioColorPalette.dropdownPresets, id: \.hex) { preset in
                                    Button(preset.name) {
                                        var copy = shared
                                        copy.options[idx].colorHex = preset.hex
                                        store.savePicklist(copy)
                                    }
                                }
                            } label: {
                                Circle()
                                    .fill(Color(hex: opt.colorHex))
                                    .frame(width: 14, height: 14)
                            }
                            .menuStyle(.borderlessButton)
                            .menuIndicator(.hidden)
                            .fixedSize()

                            TextField(
                                "",
                                text: Binding(
                                    get: { opt.name },
                                    set: { newVal in
                                        var copy = shared
                                        copy.options[idx].name = newVal
                                        draftSharedPicklist = copy
                                    }
                                ),
                                prompt: Text("Option").foregroundStyle(.secondary.opacity(0.55))
                            )
                            .textFieldStyle(.plain)
                            .font(CurioTypography.rowTitle)

                            Spacer()

                            Button {
                                var copy = shared
                                copy.options.remove(at: idx)
                                store.savePicklist(copy)
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundStyle(.secondary)
                                    .frame(width: 24, height: 24)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Remove option \(opt.name)")
                        }
                        .frame(maxWidth: .infinity, minHeight: 38)
                        .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                        .padding(.vertical, 7)
                        CurioFormDivider()
                    }

                    HStack(spacing: 8) {
                        TextField(
                            "",
                            text: $newOptionText,
                            prompt: Text("Add item to \"\(shared.name)\"…").foregroundStyle(.secondary.opacity(0.55))
                        )
                        .textFieldStyle(.plain)
                        .font(CurioTypography.rowTitle)
                        .onSubmit { appendOptionToListOrInline() }
                        Button("Add") { appendOptionToListOrInline() }
                            .disabled(newOptionText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                            .controlSize(.small)
                    }
                    .frame(maxWidth: .infinity, minHeight: CurioFormMetrics.rowMinHeight)
                    .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                    .padding(.vertical, 8)
                } else {
                    ForEach(Array(field.configuration.inlineOptions.enumerated()), id: \.element.id) { idx, opt in
                        HStack(spacing: 10) {
                            Menu {
                                ForEach(CurioColorPalette.dropdownPresets, id: \.hex) { preset in
                                    Button(preset.name) {
                                        field.configuration.inlineOptions[idx].colorHex = preset.hex
                                    }
                                }
                            } label: {
                                Circle()
                                    .fill(Color(hex: opt.colorHex))
                                    .frame(width: 14, height: 14)
                            }
                            .menuStyle(.borderlessButton)
                            .menuIndicator(.hidden)
                            .fixedSize()

                            TextField(
                                "",
                                text: $field.configuration.inlineOptions[idx].name,
                                prompt: Text("Option").foregroundStyle(.secondary.opacity(0.55))
                            )
                            .textFieldStyle(.plain)
                            .font(CurioTypography.rowTitle)

                            Spacer()

                            Button {
                                field.configuration.inlineOptions.remove(at: idx)
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundStyle(.secondary)
                                    .frame(width: 24, height: 24)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Remove option \(opt.name)")
                        }
                        .frame(maxWidth: .infinity, minHeight: 38)
                        .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                        .padding(.vertical, 7)
                        CurioFormDivider()
                    }

                    HStack(spacing: 8) {
                        TextField(
                            "",
                            text: $newOptionText,
                            prompt: Text("Add option…").foregroundStyle(.secondary.opacity(0.55))
                        )
                        .textFieldStyle(.plain)
                        .font(CurioTypography.rowTitle)
                        .onSubmit { appendOptionToListOrInline() }
                        Button("Add") { appendOptionToListOrInline() }
                            .disabled(newOptionText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                            .controlSize(.small)
                    }
                    .frame(maxWidth: .infinity, minHeight: CurioFormMetrics.rowMinHeight)
                    .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                    .padding(.vertical, 8)
                }
            }
        }
    }

    // MARK: `Document` & `Documents` Relationship Configuration Card

    private var documentReferenceConfigCard: some View {
        let targetCol = store.collections.first(where: { $0.id == field.configuration.targetCollectionID })
        let existingInverse: FieldDefinition? = {
            guard let targetCol else { return nil }
            let targetFields = store.fieldsByCollection[targetCol.id] ?? []
            return targetFields.first {
                $0.kind == .inverseRelationship
                    && $0.configuration.inverseSourceCollectionID == field.collectionID
                    && $0.configuration.inverseSourceFieldID == field.id
            }
        }()

        return VStack(alignment: .leading, spacing: 6) {
            CurioSectionHeader(
                "Document Relationship",
                helpTitle: "Document vs Documents & Two-Way Links",
                helpMessage: "Links records in this collection to records in a Target Collection. Enable the automatic Inverse Relationship toggle below so the Target Collection automatically lists every record linking to it!",
                helpExample: "Books.Author (Document) ⇄ Authors.Books (Inverse Relationship)"
            )

            CurioFormCard {
                CurioFormControlRow("Target Collection") {
                    Picker("Target Collection", selection: $field.configuration.targetCollectionID) {
                        Text("Select…").tag(UUID?.none)
                        let isOffline = CurioPrivacyPolicy.shared.isOfflineModeEnabled
                        ForEach(store.collections.filter { col in
                            guard store.isCollectionUnlocked(col) else { return false }
                            if isOffline && col.containerKind == .webClips && field.configuration.targetCollectionID != col.id {
                                return false
                            }
                            return true
                        }) { col in
                            Text(col.id == field.collectionID ? "\(col.name) (Self)" : col.name)
                                .tag(UUID?.some(col.id))
                        }
                    }
                    .labelsHidden()
                    .fixedSize()
                }
                .onAppear {
                    if !CurioPrivacyPolicy.shared.isOfflineModeEnabled {
                        _ = try? store.coreStore.ensureWebClipsCollection(scheduleSync: false)
                    }
                }

                CurioFormDivider()

                CurioFormControlRow("Link Type") {
                    Picker(
                        "Link Type",
                        selection: Binding(
                            get: { field.kind == .documents },
                            set: { multi in
                                field.kind = multi ? .documents : .documentReference
                            }
                        )
                    ) {
                        Text("Single").tag(false)
                        Text("Multiple").tag(true)
                    }
                    .labelsHidden()
                    .fixedSize()
                }

                if let targetCol {
                    CurioFormDivider()

                    if let existingInverse {
                        HStack(spacing: 7) {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(.green)
                                .font(CurioTypography.rowTitle)
                            Text("Two-way backlink active in \(targetCol.name) (\"\(existingInverse.name)\")")
                                .font(CurioTypography.secondaryMeta)
                                .foregroundStyle(.secondary)
                            Spacer()
                        }
                        .frame(maxWidth: .infinity, minHeight: CurioFormMetrics.rowMinHeight)
                        .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                        .padding(.vertical, 9)
                    } else {
                        CurioFormToggleRow(
                            "Add Inverse Relationship in \(targetCol.name)",
                            isOn: $createInverseOnSave,
                            helpTitle: "Two-Way Relationship",
                            helpMessage: "Automatically creates a matching 'Inverse Relationship' field inside \(targetCol.name) when you click Save, so linked documents show backlinks in both directions."
                        )

                        if createInverseOnSave {
                            CurioFormDivider()
                            let defaultBacklink = targetCol.id == field.collectionID
                                ? "Referenced By (\(field.name))"
                                : (store.activeCollection?.name ?? "Backlinks")
                            CurioFormControlRow(
                                "Backlink Field Name",
                                secondaryLabelStyle: true,
                                trailingInset: CurioFormMetrics.rowTrailingPadding
                            ) {
                                TextField(
                                    "",
                                    text: $customInverseName,
                                    prompt: Text(defaultBacklink).foregroundStyle(.secondary.opacity(0.55))
                                )
                                .multilineTextAlignment(.trailing)
                                .textFieldStyle(.plain)
                                .font(CurioTypography.rowTitle)
                                .frame(width: 170)
                            }
                        }
                    }
                }
            }
        }
    }

    // MARK: `Inverse Relationship` Configuration Card

    private var inverseRelationshipConfigCard: some View {
        let incoming = store.incomingReferenceCandidates(for: field.collectionID)
        let currentColName = store.activeCollection?.name ?? "this collection"

        return VStack(alignment: .leading, spacing: 6) {
            CurioSectionHeader(
                "Inverse Relationship (Backlink)",
                helpTitle: "How Inverse Relationship Works",
                helpMessage: FieldKind.inverseRelationship.tooltipExplanation,
                helpExample: FieldKind.inverseRelationship.tooltipExample
            )

            CurioFormCard {
                if !incoming.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Detected Incoming Reference Fields")
                            .font(CurioTypography.badge)
                            .foregroundStyle(.secondary)

                        ForEach(Array(incoming.enumerated()), id: \.element.field.id) { _, pair in
                            let isSelected = field.configuration.inverseSourceCollectionID == pair.collection.id
                                && field.configuration.inverseSourceFieldID == pair.field.id
                            Button {
                                field.configuration.inverseSourceCollectionID = pair.collection.id
                                field.configuration.inverseSourceFieldID = pair.field.id
                                if field.name == "Linked From" || field.name == FieldKind.inverseRelationship.displayName {
                                    field.name = pair.collection.id == field.collectionID
                                        ? "Referenced By (\(pair.field.name))"
                                        : pair.collection.name
                                }
                            } label: {
                                HStack(spacing: 8) {
                                    Image(systemName: pair.collection.iconName)
                                        .font(CurioTypography.sectionHeader)
                                        .foregroundStyle(Color.curioAccessibleForeground(hex: pair.collection.accentHex, colorScheme: colorScheme))
                                        .frame(width: 18)
                                    Text("\(pair.collection.name) → \(pair.field.name)")
                                        .font(isSelected ? CurioTypography.rowTitleSemibold : CurioTypography.rowTitle)
                                        .foregroundStyle(.primary)
                                    Spacer()
                                    if isSelected {
                                        Image(systemName: "checkmark")
                                            .font(CurioTypography.sectionHeader)
                                            .foregroundStyle(Color.accentColor)
                                    }
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 7)
                                .background(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .fill(isSelected ? Color.accentColor.opacity(0.11) : Color.primary.opacity(0.035))
                                )
                                .contentShape(Rectangle())
                            }
                            .curioInteractiveRowStyle()
                        }
                    }
                    .padding(CurioFormMetrics.rowLeadingPadding)

                    CurioFormDivider()
                } else {
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "info.circle")
                            .foregroundStyle(.orange)
                            .font(CurioTypography.rowTitle)
                            .padding(.top, 1)
                        Text("No Document or Documents field currently targets \"\(currentColName)\". First add a Document/Documents field in another collection pointing to \"\(currentColName)\", or choose manually below.")
                            .font(CurioTypography.secondaryMeta)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(CurioFormMetrics.rowLeadingPadding)

                    CurioFormDivider()
                }

                CurioFormControlRow("Source Collection") {
                    Picker("Source Collection", selection: $field.configuration.inverseSourceCollectionID) {
                        Text("Select…").tag(UUID?.none)
                        ForEach(store.collections.filter { store.isCollectionUnlocked($0) }) { col in
                            Text(col.name).tag(UUID?.some(col.id))
                        }
                    }
                    .labelsHidden()
                    .fixedSize()
                }

                if let srcColID = field.configuration.inverseSourceCollectionID {
                    let refFields = (store.fieldsByCollection[srcColID] ?? []).filter {
                        $0.kind == .documentReference || $0.kind == .documents
                    }
                    CurioFormDivider()
                    CurioFormControlRow("Reference Field") {
                        Picker("Reference Field", selection: $field.configuration.inverseSourceFieldID) {
                            Text("Select…").tag(UUID?.none)
                            ForEach(refFields) { rf in
                                Text(rf.name).tag(UUID?.some(rf.id))
                            }
                        }
                        .labelsHidden()
                        .fixedSize()
                    }
                }
            }
        }
    }

    // MARK: `Formula` 2.0 Cursor-Aware Configuration Card (Interactive Function Catalog + Live Validation)

    private var formulaConfigCard: some View {
        let siblingFields = store.activeFields.filter { $0.id != field.id }
        let currentExpr = field.configuration.formulaExpression ?? ""
        let validationError = FormulaAndSummaryEngine.validateExpression(
            currentExpr,
            collectionFields: siblingFields + [field],
            fieldsByCollection: store.fieldsByCollection
        )
        let sampleDoc = store.primarySelectedDocument.flatMap { $0.collectionID == field.collectionID ? $0 : nil }
            ?? store.visibleDocuments.first(where: { $0.collectionID == field.collectionID })

        let crossCollectionTokens: [String] = {
            var tokens: [String] = []
            for rel in siblingFields where (rel.kind == .documentReference || rel.kind == .documents || rel.kind == .inverseRelationship) {
                let tFields = store.targetFieldsForRelationshipField(rel).prefix(3)
                for tf in tFields {
                    tokens.append("{\(rel.name).\(tf.name)}")
                }
            }
            return Array(tokens.prefix(6))
        }()

        let selectedFormatTag: String = {
            if let c = field.configuration.currencyCode, !c.isEmpty { return "CURR:\(c)" }
            if let f = field.configuration.formulaFormat, !f.isEmpty { return "FMT:\(f)" }
            return "AUTO"
        }()

        return VStack(alignment: .leading, spacing: 6) {
            CurioSectionHeader(
                "Formula",
                helpTitle: "Live Formulas",
                helpMessage: "Wrap field names in curly braces like {Amount} * 12 or cross-collection dot lookups like {Publisher.Country}. Click any field chip to insert at your cursor.",
                helpExample: "MONTHLY_COST({Amount}, {Duration})"
            )

            CurioFormCard {
                VStack(alignment: .leading, spacing: 10) {
                    ZStack(alignment: .topLeading) {
                        if currentExpr.isEmpty {
                            Text("MONTHLY_COST({Amount}, {Duration})")
                                .font(CurioTypography.codeSecondary)
                                .foregroundStyle(.secondary.opacity(0.55))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 8)
                                .allowsHitTesting(false)
                        }

                        CursorAwareFormulaTextField(
                            text: Binding(
                                get: { field.configuration.formulaExpression ?? "" },
                                set: { field.configuration.formulaExpression = $0 }
                            ),
                            placeholder: "MONTHLY_COST({Amount}, {Duration})",
                            insertRequest: formulaInsertRequest
                        )
                        .frame(height: 68)
                        .padding(2)
                    }
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Color.primary.opacity(0.045))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.75)
                    )

                    if let validationError {
                        HStack(spacing: 6) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(CurioTypography.captionMeta)
                                .foregroundStyle(.orange)
                            Text(validationError)
                                .font(CurioTypography.captionMeta)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.orange.opacity(0.10), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                    } else if !currentExpr.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, let sampleDoc {
                        let previewVal = FormulaAndSummaryEngine.evaluateField(field, for: sampleDoc, in: store.formulaContext)
                        let previewText = previewVal.formatted(for: field)
                        let sampleTitle = sampleDoc.primaryTitle(fields: siblingFields)
                        HStack(spacing: 6) {
                            Image(systemName: "sparkles")
                                .font(CurioTypography.captionMeta)
                                .foregroundStyle(Color.accentColor)
                            Text("Preview on \"\(sampleTitle)\"")
                                .font(CurioTypography.captionMeta)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                            Spacer()
                            Text(previewText.isEmpty ? "—" : previewText)
                                .font(CurioTypography.codeSecondary)
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Color.accentColor.opacity(0.08), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                    }

                    if !siblingFields.isEmpty {
                        VStack(alignment: .leading, spacing: 5) {
                            Text("Fields")
                                .font(CurioTypography.captionMetaMedium)
                                .foregroundStyle(.secondary)
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 5) {
                                    ForEach(siblingFields) { sf in
                                        Button {
                                            insertAtFormulaCursor("{\(sf.name)}")
                                        } label: {
                                            Text("{\(sf.name)}")
                                                .font(CurioTypography.codeCaption)
                                        }
                                        .curioPillButton(compact: true)
                                    }
                                    ForEach(crossCollectionTokens, id: \.self) { token in
                                        Button {
                                            insertAtFormulaCursor(token)
                                        } label: {
                                            Text(token)
                                                .font(CurioTypography.codeCaption)
                                        }
                                        .curioPillButton(compact: true)
                                        .help("Linked field reference")
                                    }
                                }
                            }
                            .curioFluidScroll(axes: .horizontal, edgeBlurLength: 14)
                        }
                    }
                }
                .padding(CurioFormMetrics.rowLeadingPadding)

                CurioFormDivider()

                Button {
                    showFormulaGuideSheet = true
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "function")
                            .font(CurioTypography.sectionHeader)
                            .foregroundStyle(Color.accentColor)
                            .frame(width: 20)
                        Text("Functions & Examples")
                            .font(CurioTypography.rowTitle)
                            .foregroundStyle(.primary)
                        Spacer()
                        Image(systemName: "chevron.forward")
                            .font(CurioTypography.badge)
                            .foregroundStyle(.tertiary)
                    }
                    .frame(maxWidth: .infinity, minHeight: CurioFormMetrics.rowMinHeight)
                    .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                CurioFormDivider()

                CurioFormControlRow("Display Format") {
                    Picker(
                        "",
                        selection: Binding(
                            get: { selectedFormatTag },
                            set: { tag in
                                if tag == "AUTO" {
                                    field.configuration.currencyCode = nil
                                    field.configuration.formulaFormat = nil
                                } else if tag.hasPrefix("FMT:") {
                                    field.configuration.currencyCode = nil
                                    field.configuration.formulaFormat = String(tag.dropFirst(4))
                                } else if tag.hasPrefix("CURR:") {
                                    field.configuration.formulaFormat = nil
                                    field.configuration.currencyCode = String(tag.dropFirst(5))
                                }
                            }
                        )
                    ) {
                        Text("Auto (Number / Text)").tag("AUTO")
                        Text("Integer (0 decimals)").tag("FMT:integer")
                        Text("Percent (%)").tag("FMT:percent")
                        Divider()
                        Text("USD ($)").tag("CURR:USD")
                        Text("EUR (€)").tag("CURR:EUR")
                        Text("GBP (£)").tag("CURR:GBP")
                        Text("CAD ($)").tag("CURR:CAD")
                        Text("AUD ($)").tag("CURR:AUD")
                        Text("JPY (¥)").tag("CURR:JPY")
                    }
                    .labelsHidden()
                    .fixedSize()
                }
            }
        }
        .sheet(isPresented: $showFormulaGuideSheet) {
            FormulaReferenceGuideSheet(
                siblingFields: siblingFields,
                onInsertSnippet: { spec in
                    formulaInsertRequest = FormulaInsertRequest(
                        snippet: spec.insertSnippet,
                        cursorOffset: spec.cursorOffsetInSnippet
                    )
                },
                onUseExample: { spec in
                    formulaInsertRequest = FormulaInsertRequest(
                        snippet: spec.example,
                        replaceEntireExpression: true
                    )
                }
            )
        }
    }

    // MARK: `Summary` Rollup Configuration Card (Real Target Field Picker + Function Tooltip + Live Preview)

    private var summaryRollupConfigCard: some View {
        let linkFields = store.activeFields.filter {
            $0.kind == .documents || $0.kind == .inverseRelationship || $0.kind == .documentReference
        }
        let selectedLinkField = linkFields.first { $0.id == field.configuration.rollupLinkFieldID }
        let targetFields = selectedLinkField.map { store.targetFieldsForRelationshipField($0) } ?? []
        let activeFn = field.configuration.rollupFunction ?? .count
        let sampleDoc = store.primarySelectedDocument.flatMap { $0.collectionID == field.collectionID ? $0 : nil }
            ?? store.visibleDocuments.first(where: { $0.collectionID == field.collectionID })

        return VStack(alignment: .leading, spacing: 6) {
            CurioSectionHeader(
                "Summary Rollup",
                helpTitle: "Summary Rollup Aggregations",
                helpMessage: "• Count: total linked documents.\n• Filled: linked documents where Target Field is non-empty.\n• Sum / Average / Min / Max: aggregates a numeric or rating Target Field across linked documents.\n• % Checked: percentage of linked documents where a Checkbox Target Field is checked.",
                helpExample: FieldKind.summary.tooltipExample
            )

            CurioFormCard {
                if linkFields.isEmpty {
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "info.circle")
                            .foregroundStyle(.orange)
                            .font(CurioTypography.rowTitle)
                            .padding(.top, 1)
                        Text("Add a Document, Documents, or Inverse Relationship field to this collection first so Summary has linked records to aggregate.")
                            .font(CurioTypography.secondaryMeta)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(CurioFormMetrics.rowLeadingPadding)
                } else {
                    CurioFormControlRow("Relationship Field") {
                        Picker("Relationship Field", selection: $field.configuration.rollupLinkFieldID) {
                            Text("Select…").tag(UUID?.none)
                            ForEach(linkFields) { lf in
                                Text(lf.name).tag(UUID?.some(lf.id))
                            }
                        }
                        .labelsHidden()
                        .fixedSize()
                        .onChange(of: field.configuration.rollupLinkFieldID) { _, newID in
                            guard let newID, let lf = linkFields.first(where: { $0.id == newID }) else { return }
                            let tfs = store.targetFieldsForRelationshipField(lf)
                            if let cur = field.configuration.rollupTargetFieldName,
                               tfs.contains(where: { $0.name == cur }) {
                                return
                            }
                            field.configuration.rollupTargetFieldName = tfs.first(where: {
                                $0.kind == .currency || $0.kind == .decimal || $0.kind == .integer || $0.kind == .rating
                            })?.name ?? tfs.first?.name
                        }
                    }

                    CurioFormDivider()

                    CurioFormControlRow("Function") {
                        Picker(
                            "Function",
                            selection: Binding(
                                get: { field.configuration.rollupFunction ?? .count },
                                set: { newFn in
                                    field.configuration.rollupFunction = newFn
                                    if newFn != .count,
                                       (field.configuration.rollupTargetFieldName ?? "").isEmpty,
                                       let firstTF = targetFields.first {
                                        field.configuration.rollupTargetFieldName = firstTF.name
                                    }
                                }
                            )
                        ) {
                            ForEach(SummaryFunction.allCases) { fn in
                                Text(fn.displayName).tag(fn)
                            }
                        }
                        .labelsHidden()
                        .fixedSize()
                    }

                    if activeFn != .count {
                        CurioFormDivider()

                        CurioFormControlRow(
                            "Target Field",
                            trailingInset: targetFields.isEmpty ? CurioFormMetrics.rowTrailingPadding : CurioFormMetrics.switchTrailingPadding
                        ) {
                            if !targetFields.isEmpty {
                                Picker(
                                    "Target Field",
                                    selection: Binding(
                                        get: { field.configuration.rollupTargetFieldName ?? "" },
                                        set: { field.configuration.rollupTargetFieldName = $0.isEmpty ? nil : $0 }
                                    )
                                ) {
                                    Text("Select field…").tag("")
                                    ForEach(targetFields) { tf in
                                        Text(tf.name).tag(tf.name)
                                    }
                                }
                                .labelsHidden()
                                .fixedSize()
                            } else {
                                TextField(
                                    "",
                                    text: Binding(
                                        get: { field.configuration.rollupTargetFieldName ?? "" },
                                        set: { field.configuration.rollupTargetFieldName = $0 }
                                    ),
                                    prompt: Text("Target field name").foregroundStyle(.secondary.opacity(0.55))
                                )
                                .multilineTextAlignment(.trailing)
                                .textFieldStyle(.plain)
                                .font(CurioTypography.rowTitle)
                                .frame(width: 150)
                                .accessibilityLabel("Target Field")
                            }
                        }
                    }

                    CurioFormDivider()

                    CurioFormControlRow("Format") {
                        Picker(
                            "Format",
                            selection: Binding(
                                get: {
                                    if let c = field.configuration.currencyCode, !c.isEmpty { return "CURR:\(c)" }
                                    if let f = field.configuration.formulaFormat, !f.isEmpty { return "FMT:\(f)" }
                                    return "AUTO"
                                },
                                set: { tag in
                                    if tag == "AUTO" {
                                        field.configuration.currencyCode = nil
                                        field.configuration.formulaFormat = nil
                                    } else if tag.hasPrefix("FMT:") {
                                        field.configuration.currencyCode = nil
                                        field.configuration.formulaFormat = String(tag.dropFirst(4))
                                    } else if tag.hasPrefix("CURR:") {
                                        field.configuration.formulaFormat = nil
                                        field.configuration.currencyCode = String(tag.dropFirst(5))
                                    }
                                }
                            )
                        ) {
                            Text("Auto").tag("AUTO")
                            Text("Integer").tag("FMT:integer")
                            Text("Percent (%)").tag("FMT:percent")
                            Divider()
                            Text("USD ($)").tag("CURR:USD")
                            Text("EUR (€)").tag("CURR:EUR")
                            Text("GBP (£)").tag("CURR:GBP")
                        }
                        .labelsHidden()
                        .fixedSize()
                    }

                    if let sampleDoc, field.configuration.rollupLinkFieldID != nil {
                        let previewVal = FormulaAndSummaryEngine.evaluateField(field, for: sampleDoc, in: store.formulaContext)
                        let previewStr = previewVal.formatted(for: field)
                        let sampleTitle = sampleDoc.primaryTitle(fields: store.activeFields)
                        CurioFormDivider()
                        CurioFormControlRow(
                            "Preview on \"\(sampleTitle)\"",
                            secondaryLabelStyle: true,
                            trailingInset: CurioFormMetrics.rowTrailingPadding
                        ) {
                            Text(previewStr.isEmpty ? "—" : previewStr)
                                .font(CurioTypography.codeSecondary)
                                .foregroundStyle(Color.accentColor)
                        }
                    }
                }
            }
        }
    }

    private func insertAtFormulaCursor(_ token: String) {
        formulaInsertRequest = FormulaInsertRequest(snippet: token)
    }

    private func createSharedListInline() {
        let trimmed = newSharedListName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let seedOptions = field.configuration.inlineOptions.isEmpty
            ? [
                PicklistOption(name: "Option 1", colorHex: "#007AFF", sortOrder: 0),
                PicklistOption(name: "Option 2", colorHex: "#34C759", sortOrder: 1)
            ]
            : field.configuration.inlineOptions
        let newList = PicklistDefinition(name: trimmed, options: seedOptions)
        store.savePicklist(newList)
        field.configuration.sharedPicklistID = newList.id
        showCreateSharedListInput = false
        newSharedListName = ""
    }

    private func appendOptionToListOrInline() {
        let trimmed = newOptionText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if let sharedID = field.configuration.sharedPicklistID,
           var shared = (draftSharedPicklist?.id == sharedID ? draftSharedPicklist : nil)
               ?? store.picklists.first(where: { $0.id == sharedID }) {
            let idx = shared.options.count
            let paletteHex = CurioColorPalette.dropdownPresets[idx % CurioColorPalette.dropdownPresets.count].hex
            shared.options.append(PicklistOption(name: trimmed, colorHex: paletteHex, sortOrder: idx))
            draftSharedPicklist = nil
            store.savePicklist(shared)
        } else {
            let idx = field.configuration.inlineOptions.count
            let paletteHex = CurioColorPalette.dropdownPresets[idx % CurioColorPalette.dropdownPresets.count].hex
            field.configuration.inlineOptions.append(
                PicklistOption(name: trimmed, colorHex: paletteHex, sortOrder: idx)
            )
        }
        newOptionText = ""
    }

    // MARK: `Group` Field Configuration Card (`FieldKind.group`)

    private var groupConfigCard: some View {
        let itemKind = field.configuration.groupItemKind ?? .text

        return VStack(alignment: .leading, spacing: CurioFormMetrics.cardSpacing) {
            VStack(alignment: .leading, spacing: 6) {
                CurioSectionHeader(
                    "Group Configuration",
                    helpTitle: "Repeating Group Fields",
                    helpMessage: "Create either a dynamic list ('+ Add \(field.groupSingularItemLabel)') or an exact fixed count of numbered fields on every document.",
                    helpExample: "COUNT_ITEMS({\(field.name)})\nITEM_AT({\(field.name)}, 1)"
                )

                CurioFormCard {
                    CurioFormControlRow("Item Type") {
                        Picker(
                            "Item Type",
                            selection: Binding(
                                get: { field.configuration.groupItemKind ?? .text },
                                set: { newKind in
                                    field.configuration.groupItemKind = newKind
                                    if newKind == .currency && field.configuration.currencyCode == nil {
                                        field.configuration.currencyCode = "USD"
                                    } else if (newKind == .select || newKind == .multiSelect)
                                        && field.configuration.inlineOptions.isEmpty
                                        && field.configuration.sharedPicklistID == nil {
                                        field.configuration.inlineOptions = [
                                            PicklistOption(name: "Option 1", colorHex: "#007AFF", sortOrder: 0),
                                            PicklistOption(name: "Option 2", colorHex: "#34C759", sortOrder: 1)
                                        ]
                                    } else if newKind == .documentReference && field.configuration.targetCollectionID == nil {
                                        let defaultTarget = store.collections.first(where: { store.isCollectionUnlocked($0) })?.id ?? field.collectionID
                                        field.configuration.targetCollectionID = defaultTarget
                                    }
                                }
                            )
                        ) {
                            ForEach(FieldKind.allowedGroupItemKinds) { k in
                                Label(k.displayName, systemImage: k.symbolName).tag(k)
                            }
                        }
                        .labelsHidden()
                        .fixedSize()
                    }

                    CurioFormDivider()

                    CurioFormTextInputRow(
                        field.groupSingularItemLabel,
                        text: Binding(
                            get: { field.configuration.groupItemLabel ?? "" },
                            set: { field.configuration.groupItemLabel = $0.isEmpty ? nil : $0 }
                        ),
                        trailingCaption: field.configuration.groupRepeatMode == .dynamic
                            ? "+ Add \(field.groupSingularItemLabel)"
                            : "Item Label"
                    )

                    CurioFormDivider()

                    CurioFormControlRow("Repeat Mode") {
                        Picker("Repeat Mode", selection: $field.configuration.groupRepeatMode) {
                            ForEach(GroupRepeatMode.allCases) { mode in
                                Text(mode.displayName).tag(mode)
                            }
                        }
                        .labelsHidden()
                        .fixedSize()
                    }

                    if field.configuration.groupRepeatMode == .fixedCount {
                        CurioFormDivider()

                        CurioFormControlRow("Number of Fields") {
                            HStack(spacing: 10) {
                                Text("\(field.configuration.groupFixedCount)")
                                    .font(CurioTypography.codeValue)
                                    .foregroundStyle(.primary)
                                Stepper(
                                    "Number of Fields",
                                    value: Binding(
                                        get: { max(1, min(50, field.configuration.groupFixedCount)) },
                                        set: { field.configuration.groupFixedCount = max(1, min(50, $0)) }
                                    ),
                                    in: 1...50
                                )
                                .labelsHidden()
                            }
                        }
                    }
                }
            }

            switch itemKind {
            case .currency:
                VStack(alignment: .leading, spacing: 6) {
                    CurioSectionHeader("Currency")
                    CurioFormCard {
                        CurioFormControlRow("Currency Code") {
                            Picker(
                                "Currency Code",
                                selection: Binding(
                                    get: { field.configuration.currencyCode ?? "USD" },
                                    set: { field.configuration.currencyCode = $0 }
                                )
                            ) {
                                ForEach(["USD", "EUR", "GBP", "CAD", "AUD", "JPY"], id: \.self) { code in
                                    Text(code).tag(code)
                                }
                            }
                            .labelsHidden()
                            .fixedSize()
                        }
                    }
                }

            case .select, .multiSelect:
                listItemAndSetConfigCard

            case .documentReference:
                VStack(alignment: .leading, spacing: 6) {
                    CurioSectionHeader("Target Collection")
                    CurioFormCard {
                        CurioFormControlRow("Collection") {
                            Picker("Collection", selection: $field.configuration.targetCollectionID) {
                                Text("Select…").tag(UUID?.none)
                                ForEach(store.collections.filter { store.isCollectionUnlocked($0) }) { col in
                                    Text(col.name).tag(UUID?.some(col.id))
                                }
                            }
                            .labelsHidden()
                            .fixedSize()
                        }
                    }
                }

            case .image:
                VStack(alignment: .leading, spacing: 6) {
                    CurioSectionHeader("Image Options")
                    CurioFormCard {
                        CurioFormToggleRow(
                            "Allow Web Image & Logo Search",
                            isOn: $field.configuration.allowWebImageSearch,
                            iconName: "globe",
                            helpMessage: "Searches product images, logos, and web photography when Offline Mode is turned off."
                        )
                    }
                }

            default:
                EmptyView()
            }
        }
    }

    // MARK: Conditional Field Visibility (`Show Only When Conditions Match` — Visual Rules + Formula)

    private var conditionalVisibilityControls: some View {
        let siblingFields = store.activeFields.filter { $0.id != field.id }
        let rule = field.configuration.conditionalVisibility ?? ConditionalVisibilityRule()

        return VStack(alignment: .leading, spacing: 0) {
            CurioFormToggleRow(
                "Show Only When Conditions Match",
                isOn: Binding(
                    get: { field.configuration.conditionalVisibility?.isEnabled ?? false },
                    set: { enabled in
                        CurioMotion.performStateChange(reduceMotion: reduceMotion) {
                            var next = field.configuration.conditionalVisibility ?? ConditionalVisibilityRule()
                            next.isEnabled = enabled
                            if enabled && next.clauses.isEmpty, let firstSibling = siblingFields.first {
                                next.clauses = [makeDefaultVisibilityClause(for: firstSibling)]
                            }
                            field.configuration.conditionalVisibility = next
                        }
                    }
                ),
                iconName: "eye.trianglebadge.exclamationmark"
            )

            if rule.isEnabled {
                CurioFormDivider()

                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("Condition Mode")
                            .font(CurioTypography.secondaryMetaMedium)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Picker(
                            "",
                            selection: Binding(
                                get: { field.configuration.conditionalVisibility?.mode ?? .rules },
                                set: { newMode in
                                    CurioMotion.performStateChange(reduceMotion: reduceMotion) {
                                        var next = field.configuration.conditionalVisibility ?? ConditionalVisibilityRule(isEnabled: true)
                                        next.mode = newMode
                                        field.configuration.conditionalVisibility = next
                                    }
                                }
                            )
                        ) {
                            ForEach(ConditionalVisibilityMode.allCases) { m in
                                Text(m.displayName).tag(m)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.segmented)
                        .frame(width: 196)
                    }

                    if rule.mode == .rules {
                        visualVisibilityRulesEditor(rule: rule, siblingFields: siblingFields)
                    } else {
                        formulaVisibilityConditionEditor(rule: rule, siblingFields: siblingFields)
                    }
                }
                .padding(CurioFormMetrics.rowLeadingPadding)
            }
        }
    }

    private func makeDefaultVisibilityClause(for sourceField: FieldDefinition) -> VisibilityConditionClause {
        let ops = VisibilityConditionOperator.supportedOperators(for: sourceField.kind)
        let defaultOp = ops.first ?? .equals
        let initialValue: String = {
            guard defaultOp.requiresComparisonValue else { return "" }
            if sourceField.kind == .select || sourceField.kind == .multiSelect {
                return store.resolvedOptions(for: sourceField).first?.name ?? ""
            }
            return ""
        }()
        return VisibilityConditionClause(
            sourceFieldID: sourceField.id,
            op: defaultOp,
            comparisonValue: initialValue
        )
    }

    @ViewBuilder
    private func visualVisibilityRulesEditor(
        rule: ConditionalVisibilityRule,
        siblingFields: [FieldDefinition]
    ) -> some View {
        if siblingFields.isEmpty {
            Text("Add at least one other field to this collection to create visual rules, or switch to Formula mode.")
                .font(CurioTypography.secondaryMeta)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        } else {
            VStack(alignment: .leading, spacing: 8) {
                if rule.clauses.count > 1 {
                    HStack {
                        Text("Match")
                            .font(CurioTypography.secondaryMetaMedium)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Picker(
                            "",
                            selection: Binding(
                                get: { field.configuration.conditionalVisibility?.matchLogic ?? .all },
                                set: { newLogic in
                                    var next = field.configuration.conditionalVisibility ?? rule
                                    next.matchLogic = newLogic
                                    field.configuration.conditionalVisibility = next
                                }
                            )
                        ) {
                            ForEach(VisibilityMatchLogic.allCases) { logic in
                                Text(logic.displayName).tag(logic)
                            }
                        }
                        .labelsHidden()
                        .fixedSize()
                    }
                }

                ForEach(rule.clauses) { clause in
                    let sourceField = siblingFields.first(where: { $0.id == clause.sourceFieldID }) ?? siblingFields[0]
                    let supportedOps = VisibilityConditionOperator.supportedOperators(for: sourceField.kind)
                    let activeOp = supportedOps.contains(clause.op) ? clause.op : (supportedOps.first ?? .equals)

                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 6) {
                            // 1. Sibling Field Picker
                            Picker(
                                "",
                                selection: Binding(
                                    get: { sourceField.id },
                                    set: { newFieldID in
                                        guard let picked = siblingFields.first(where: { $0.id == newFieldID }) else { return }
                                        updateVisibilityClause(clause.id) { c in
                                            c.sourceFieldID = picked.id
                                            let nextOps = VisibilityConditionOperator.supportedOperators(for: picked.kind)
                                            if !nextOps.contains(c.op) {
                                                c.op = nextOps.first ?? .equals
                                            }
                                            if !c.op.requiresComparisonValue {
                                                c.comparisonValue = ""
                                            } else if picked.kind == .select || picked.kind == .multiSelect {
                                                let opts = store.resolvedOptions(for: picked)
                                                if !opts.contains(where: { $0.name == c.comparisonValue }) {
                                                    c.comparisonValue = opts.first?.name ?? ""
                                                }
                                            }
                                        }
                                    }
                                )
                            ) {
                                ForEach(siblingFields) { sf in
                                    Text(sf.name).tag(sf.id)
                                }
                            }
                            .labelsHidden()
                            .frame(maxWidth: 165)

                            // 2. Supported Operator Picker
                            Picker(
                                "",
                                selection: Binding(
                                    get: { activeOp },
                                    set: { newOp in
                                        updateVisibilityClause(clause.id) { c in
                                            c.op = newOp
                                            if !newOp.requiresComparisonValue {
                                                c.comparisonValue = ""
                                            } else if c.comparisonValue.isEmpty,
                                                      (sourceField.kind == .select || sourceField.kind == .multiSelect) {
                                                c.comparisonValue = store.resolvedOptions(for: sourceField).first?.name ?? ""
                                            }
                                        }
                                    }
                                )
                            ) {
                                ForEach(supportedOps) { op in
                                    Text(op.displayName).tag(op)
                                }
                            }
                            .labelsHidden()
                            .fixedSize()

                            Spacer(minLength: 4)

                            Button {
                                CurioMotion.performStateChange(reduceMotion: reduceMotion) {
                                    var next = field.configuration.conditionalVisibility ?? rule
                                    next.clauses.removeAll { $0.id == clause.id }
                                    field.configuration.conditionalVisibility = next
                                }
                            } label: {
                                Image(systemName: "minus.circle.fill")
                                    .font(CurioTypography.rowTitle)
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                            .help("Remove condition")
                        }

                        // 3. Smart Comparison Value Control (Option Dropdown for List Item / Set, Input for Text/Numbers, hidden for Unary)
                        if activeOp.requiresComparisonValue {
                            smartVisibilityValueControl(for: clause, sourceField: sourceField)
                        }
                    }
                    .padding(9)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Color.primary.opacity(0.038))
                    )
                }

                HStack {
                    Button {
                        guard let firstSibling = siblingFields.first else { return }
                        CurioMotion.performStateChange(reduceMotion: reduceMotion) {
                            var next = field.configuration.conditionalVisibility ?? rule
                            next.clauses.append(makeDefaultVisibilityClause(for: firstSibling))
                            field.configuration.conditionalVisibility = next
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "plus")
                                .font(CurioTypography.badge)
                            Text("Add Condition")
                                .font(CurioTypography.secondaryMetaMedium)
                        }
                    }
                    .curioPillButton(compact: true)
                    Spacer()
                }
            }
        }
    }

    @ViewBuilder
    private func smartVisibilityValueControl(
        for clause: VisibilityConditionClause,
        sourceField: FieldDefinition
    ) -> some View {
        let isOptionField = sourceField.kind == .select
            || sourceField.kind == .multiSelect
            || (sourceField.kind == .group && (sourceField.configuration.groupItemKind == .select || sourceField.configuration.groupItemKind == .multiSelect))
        let options = isOptionField ? store.resolvedOptions(for: sourceField) : []

        if isOptionField && !options.isEmpty {
            HStack(spacing: 8) {
                Text("Option")
                    .font(CurioTypography.captionMeta)
                    .foregroundStyle(.secondary)
                Spacer()
                Menu {
                    ForEach(options) { opt in
                        Button {
                            updateVisibilityClause(clause.id) { $0.comparisonValue = opt.name }
                        } label: {
                            HStack {
                                Text(opt.name)
                                if opt.name.caseInsensitiveCompare(clause.comparisonValue) == .orderedSame {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                } label: {
                    let matchedOpt = options.first { $0.name.caseInsensitiveCompare(clause.comparisonValue) == .orderedSame }
                    HStack(spacing: 6) {
                        if let hex = matchedOpt?.colorHex {
                            Circle()
                                .fill(Color(hex: hex))
                                .frame(width: 7, height: 7)
                        }
                        Text(clause.comparisonValue.isEmpty ? "Choose Option…" : (matchedOpt?.name ?? clause.comparisonValue))
                            .font(CurioTypography.secondaryMetaMedium)
                            .foregroundStyle(clause.comparisonValue.isEmpty ? .secondary : .primary)
                        Image(systemName: "chevron.up.chevron.down")
                            .font(CurioTypography.badge).imageScale(.small)
                            .foregroundStyle(.tertiary)
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(Color.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
            }
        } else {
            let promptText: String = {
                switch sourceField.kind {
                case .integer, .decimal, .currency, .timeInterval:
                    return "Enter number…"
                case .rating:
                    return "Rating (1 – 5)…"
                case .date:
                    return "YYYY-MM-DD…"
                default:
                    return "Comparison value…"
                }
            }()

            TextField(
                "",
                text: Binding(
                    get: { clause.comparisonValue },
                    set: { val in
                        updateVisibilityClause(clause.id) { $0.comparisonValue = val }
                    }
                ),
                prompt: Text(promptText).foregroundStyle(.secondary.opacity(0.55))
            )
            .textFieldStyle(.plain)
            .font(CurioTypography.secondaryMeta)
            .padding(.horizontal, 9)
            .padding(.vertical, 5.5)
            .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
        }
    }

    private func updateVisibilityClause(
        _ id: UUID,
        mutate: (inout VisibilityConditionClause) -> Void
    ) {
        var next = field.configuration.conditionalVisibility ?? ConditionalVisibilityRule(isEnabled: true)
        guard let idx = next.clauses.firstIndex(where: { $0.id == id }) else { return }
        mutate(&next.clauses[idx])
        field.configuration.conditionalVisibility = next
    }

    private func formulaVisibilityConditionEditor(
        rule: ConditionalVisibilityRule,
        siblingFields: [FieldDefinition]
    ) -> some View {
        let expr = rule.formulaCondition
        let validationError = expr.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? nil
            : FormulaAndSummaryEngine.validateExpression(expr, collectionFields: siblingFields)

        return VStack(alignment: .leading, spacing: 8) {
            ZStack(alignment: .topLeading) {
                if expr.isEmpty {
                    Text("e.g. {Price} > 100 && INCLUDES({Tags}, \"VIP\")")
                        .font(CurioTypography.codeSecondary)
                        .foregroundStyle(.secondary.opacity(0.55))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .allowsHitTesting(false)
                }

                CursorAwareFormulaTextField(
                    text: Binding(
                        get: { field.configuration.conditionalVisibility?.formulaCondition ?? "" },
                        set: { newExpr in
                            var next = field.configuration.conditionalVisibility ?? ConditionalVisibilityRule(isEnabled: true, mode: .formula)
                            next.formulaCondition = newExpr
                            field.configuration.conditionalVisibility = next
                        }
                    ),
                    placeholder: "e.g. {Price} > 100 && INCLUDES({Tags}, \"VIP\")",
                    insertRequest: conditionalFormulaInsertRequest
                )
                .frame(height: 54)
                .padding(2)
            }
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.primary.opacity(0.045))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.75)
            )

            if let validationError {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(CurioTypography.captionMeta)
                        .foregroundStyle(.orange)
                    Text(validationError)
                        .font(CurioTypography.captionMeta)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            if !siblingFields.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 5) {
                        ForEach(siblingFields) { sf in
                            Button {
                                conditionalFormulaInsertRequest = FormulaInsertRequest(snippet: "{\(sf.name)}")
                            } label: {
                                Text("{\(sf.name)}")
                                    .font(CurioTypography.codeCaption)
                            }
                            .curioPillButton(compact: true)
                        }
                    }
                }
                .curioFluidScroll(axes: .horizontal, edgeBlurLength: 14)
            }
        }
    }
}

