import AppIntents
import AppKit
import CoreImage.CIFilterBuiltins
import CryptoKit
import CurioCore
import SwiftUI
import UniformTypeIdentifiers

struct CurioDocumentLinkPickerPopover: View {
    @Bindable var store: WorkspaceStore
    let targetCollectionID: UUID
    let excludingDocumentID: UUID
    let allowsMultiple: Bool
    let selectedIDs: [UUID]
    var onUpdateIDs: ([UUID]) -> Void

    @State private var searchText: String = ""

    var body: some View {
        let targetCol = store.collections.first(where: { $0.id == targetCollectionID })
        let isWebClipsOfflineBlocked = (targetCol?.containerKind == .webClips && CurioPrivacyPolicy.shared.isOfflineModeEnabled)
        let targetFields = store.fieldsByCollection[targetCollectionID] ?? []
        let trimmed = searchText.trimmingCharacters(in: .whitespacesAndNewlines)

        let allCandidates: [DocumentRecord] = isWebClipsOfflineBlocked ? [] : store.orderedDocumentIDs.compactMap { id in
            guard let doc = store.documentsByID[id],
                  doc.collectionID == targetCollectionID,
                  doc.id != excludingDocumentID else { return nil }
            return doc
        }

        let filtered: [DocumentRecord] = {
            guard !trimmed.isEmpty else { return allCandidates }
            return allCandidates.filter { doc in
                doc.primaryTitle(fields: targetFields).localizedCaseInsensitiveContains(trimmed)
                    || doc.shortID.localizedCaseInsensitiveContains(trimmed)
            }
        }()

        let exactTitleExists = allCandidates.contains {
            $0.primaryTitle(fields: targetFields).caseInsensitiveCompare(trimmed) == .orderedSame
        }

        return CurioFluidPopoverContainer(anchor: .top) {
            VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 12))
                    .foregroundStyle(.tertiary)
                TextField(
                    "",
                    text: $searchText,
                    prompt: Text("Search \(targetCol?.name ?? "documents") or Short ID…")
                        .foregroundStyle(.secondary.opacity(0.6))
                )
                .textFieldStyle(.plain)
                .font(.system(size: 13))

                if !searchText.isEmpty {
                    Button {
                        searchText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    if isWebClipsOfflineBlocked {
                        HStack(spacing: 8) {
                            Image(systemName: "wifi.slash")
                                .foregroundStyle(.secondary)
                            Text(WebClipCollectionSpec.offlineModeReminderMessage)
                                .font(.system(size: 12))
                                .foregroundStyle(.secondary)
                        }
                        .padding(12)
                    } else if !allowsMultiple && !selectedIDs.isEmpty {
                        Button {
                            onUpdateIDs([])
                        } label: {
                            HStack {
                                Text("None (Clear Link)")
                                    .font(.system(size: 12.5))
                                    .foregroundStyle(.secondary)
                                Spacer()
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .contentShape(Rectangle())
                        }
                        .curioInteractiveRowStyle(cornerRadius: 6)
                        Divider()
                    }

                    if filtered.isEmpty {
                        Text(trimmed.isEmpty ? "No documents in \(targetCol?.name ?? "collection") yet." : "No matching documents.")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            .padding(12)
                    } else {
                        ForEach(filtered) { cand in
                            let isSelected = selectedIDs.contains(cand.id)
                            let sub = store.resolvedSubtitle(for: cand, fields: targetFields)
                            Button {
                                if allowsMultiple {
                                    var next = selectedIDs
                                    if let idx = next.firstIndex(of: cand.id) {
                                        next.remove(at: idx)
                                    } else {
                                        next.append(cand.id)
                                    }
                                    onUpdateIDs(next)
                                } else {
                                    onUpdateIDs([cand.id])
                                }
                            } label: {
                                HStack(spacing: 8) {
                                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                        .font(.system(size: 13))
                                        .foregroundStyle(isSelected ? Color.accentColor : Color.secondary.opacity(0.5))

                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(cand.primaryTitle(fields: targetFields))
                                            .font(.system(size: 13, weight: isSelected ? .semibold : .regular))
                                            .foregroundStyle(.primary)
                                            .lineLimit(1)
                                        if !sub.isEmpty {
                                            Text(sub)
                                                .font(.system(size: 11))
                                                .foregroundStyle(.secondary)
                                                .lineLimit(1)
                                        }
                                    }

                                    Spacer()

                                    Text(cand.shortID)
                                        .font(.system(size: 10.5, design: .monospaced))
                                        .foregroundStyle(.tertiary)
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6.5)
                                .background(
                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                        .fill(isSelected ? Color.accentColor.opacity(0.10) : Color.clear)
                                )
                                .contentShape(Rectangle())
                            }
                            .curioInteractiveRowStyle(cornerRadius: 7)
                        }
                    }

                    if !trimmed.isEmpty && !exactTitleExists {
                        Divider().padding(.vertical, 4)
                        Button {
                            if let created = store.quickCreateLinkedDocument(in: targetCollectionID, title: trimmed) {
                                if allowsMultiple {
                                    var next = selectedIDs
                                    next.append(created.id)
                                    onUpdateIDs(next)
                                } else {
                                    onUpdateIDs([created.id])
                                }
                                searchText = ""
                            }
                        } label: {
                            HStack(spacing: 7) {
                                Image(systemName: "plus.circle.fill")
                                    .foregroundStyle(Color.accentColor)
                                Text("Create \"\(trimmed)\" in \(targetCol?.name ?? "Collection")")
                                    .font(.system(size: 12.5, weight: .medium))
                                    .foregroundStyle(Color.accentColor)
                                    .lineLimit(1)
                                Spacer()
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .contentShape(Rectangle())
                        }
                        .curioInteractiveRowStyle(cornerRadius: 7)
                    }
                }
                .padding(6)
            }
            .curioFluidScroll()
            .frame(maxHeight: 250)
            }
            .frame(width: 315)
        }
    }
}

// MARK: - 4. `Lists` Manager Sheet (`Settings → Lists` & `⋯ → Lists`)

public struct ListsManagerSheet: View {
    @Bindable var store: WorkspaceStore
    @Environment(\.dismiss) private var dismiss
    @State private var selectedList: PicklistDefinition?
    @State private var newListName: String = ""
    @State private var newOptionName: String = ""
    @State private var listDeletionPrompt: CurioConfirmationAlertPrompt?

    public init(store: WorkspaceStore) {
        self.store = store
    }

    public var body: some View {
        let listsHeader = ZStack {
            HStack {
                if selectedList != nil {
                    Button {
                        selectedList = nil
                    } label: {
                        CurioMacToolbarIcon("chevron.backward")
                            .frame(width: 24, height: 24)
                    }
                    .curioGlassButton(shape: .circle)
                    .help("Back to Lists")
                    .accessibilityLabel("Back to Lists")
                } else {
                    Button {
                        dismiss()
                    } label: {
                        CurioMacToolbarIcon("xmark")
                            .frame(width: 24, height: 24)
                    }
                    .curioGlassButton(shape: .circle)
                    .help("Close")
                    .accessibilityLabel("Close Lists")
                    .keyboardShortcut(.cancelAction)
                }
                Spacer()
                if let editing = selectedList {
                    Button {
                        store.savePicklist(editing)
                        selectedList = nil
                    } label: {
                        CurioMacToolbarIcon("checkmark")
                            .frame(width: 24, height: 24)
                    }
                    .curioGlassButton(prominent: true, shape: .circle)
                    .help("Save")
                    .accessibilityLabel("Save")
                    .keyboardShortcut(.defaultAction)
                }
            }

            Text(selectedList?.name ?? "Lists")
                .font(CurioTypography.sheetTitle)
        }
        .padding(.horizontal, CurioSpacing.lg)
        .frame(height: CurioSpacing.sheetHeaderHeight)

        Group {
                if var editing = selectedList {
                    ScrollView {
                        VStack(alignment: .leading, spacing: CurioFormMetrics.cardSpacing) {
                            CurioFormCard {
                                CurioFormTextInputRow(
                                    "List Name",
                                    text: Binding(
                                        get: { editing.name },
                                        set: { editing.name = $0; selectedList = editing }
                                    )
                                )
                            }

                            CurioFormCard {
                                ForEach(Array(editing.options.enumerated()), id: \.element.id) { idx, opt in
                                    HStack(spacing: 10) {
                                        Menu {
                                            ForEach(CurioColorPalette.dropdownPresets, id: \.hex) { p in
                                                Button(p.name) {
                                                    editing.options[idx].colorHex = p.hex
                                                    selectedList = editing
                                                }
                                            }
                                        } label: {
                                            Circle().fill(Color(hex: opt.colorHex)).frame(width: 14, height: 14)
                                        }
                                        .menuStyle(.borderlessButton)
                                        .menuIndicator(.hidden)
                                        .fixedSize()

                                        TextField(
                                            "",
                                            text: Binding(
                                                get: { editing.options[idx].name },
                                                set: { editing.options[idx].name = $0; selectedList = editing }
                                            ),
                                            prompt: Text("Option").foregroundStyle(.secondary.opacity(0.55))
                                        )
                                        .textFieldStyle(.plain)
                                        .font(.system(size: 13.5))

                                        Spacer()

                                        Button {
                                            editing.options.remove(at: idx)
                                            selectedList = editing
                                        } label: {
                                            Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                    .frame(maxWidth: .infinity, minHeight: CurioFormMetrics.rowMinHeight)
                                    .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                                    .padding(.vertical, 8)
                                    CurioFormDivider()
                                }

                                HStack(spacing: 8) {
                                    TextField(
                                        "",
                                        text: $newOptionName,
                                        prompt: Text("New option…").foregroundStyle(.secondary.opacity(0.55))
                                    )
                                    .textFieldStyle(.plain)
                                    .font(.system(size: 13.5))
                                    Button("Add") {
                                        let t = newOptionName.trimmingCharacters(in: .whitespaces)
                                        guard !t.isEmpty else { return }
                                        let idx = editing.options.count
                                        let hex = CurioColorPalette.dropdownPresets[idx % CurioColorPalette.dropdownPresets.count].hex
                                        editing.options.append(PicklistOption(name: t, colorHex: hex, sortOrder: idx))
                                        selectedList = editing
                                        newOptionName = ""
                                    }
                                    .controlSize(.small)
                                }
                                .frame(maxWidth: .infinity, minHeight: CurioFormMetrics.rowMinHeight)
                                .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                                .padding(.vertical, 8)
                            }
                        }
                        .padding(.horizontal, CurioFormMetrics.sheetHorizontalPadding)
                        .padding(.top, 4)
                        .padding(.bottom, 22)
                    }
                    .curioFluidScroll { listsHeader }
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: CurioFormMetrics.cardSpacing) {
                            CurioFormCard {
                                HStack(spacing: 8) {
                                    TextField(
                                        "",
                                        text: $newListName,
                                        prompt: Text("New shared list name…").foregroundStyle(.secondary.opacity(0.55))
                                    )
                                    .textFieldStyle(.plain)
                                    .font(.system(size: 13.5))
                                    let canCreateList = !newListName.trimmingCharacters(in: .whitespaces).isEmpty
                                    Button {
                                        let t = newListName.trimmingCharacters(in: .whitespaces)
                                        guard !t.isEmpty else { return }
                                        let created = PicklistDefinition(name: t, options: [])
                                        store.savePicklist(created)
                                        newListName = ""
                                        selectedList = created
                                    } label: {
                                        Image(systemName: "plus.circle.fill")
                                            .font(.system(size: 17))
                                            .foregroundStyle(canCreateList ? Color.accentColor : Color.secondary.opacity(0.4))
                                    }
                                    .buttonStyle(.plain)
                                    .disabled(!canCreateList)
                                    .help("Create List")
                                    .accessibilityLabel("Create List")
                                }
                                .frame(maxWidth: .infinity, minHeight: CurioFormMetrics.rowMinHeight)
                                .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                                .padding(.vertical, 8)
                            }

                            if store.picklists.isEmpty {
                                Text("Reusable Lists can be shared across Single-Select & Multi-Select fields in any collection.")
                                    .font(.system(size: 12.5))
                                    .foregroundStyle(.secondary)
                                    .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                            } else {
                                CurioFormCard {
                                    ForEach(Array(store.picklists.enumerated()), id: \.element.id) { idx, list in
                                        HStack {
                                            Button {
                                                selectedList = list
                                            } label: {
                                                HStack {
                                                    Text(list.name)
                                                        .font(.system(size: 13.5, weight: .medium))
                                                    Spacer()
                                                    Text("^[\(list.options.count) item](inflect: true)")
                                                        .font(.system(size: 12))
                                                        .foregroundStyle(.secondary)
                                                    Image(systemName: "chevron.forward")
                                                        .font(.system(size: 11))
                                                        .foregroundStyle(.tertiary)
                                                }
                                                .contentShape(Rectangle())
                                            }
                                            .buttonStyle(.plain)

                                            Button {
                                                listDeletionPrompt = CurioDestructiveImpact.picklistDeletionPrompt(
                                                    picklist: list,
                                                    in: store.coreStore
                                                ) {
                                                    store.deletePicklist(list.id)
                                                }
                                            } label: {
                                                Image(systemName: "trash")
                                                    .font(.system(size: 12))
                                                    .foregroundStyle(.red.opacity(0.8))
                                            }
                                            .buttonStyle(.plain)
                                            .padding(.leading, 8)
                                        }
                                        .frame(maxWidth: .infinity, minHeight: CurioFormMetrics.rowMinHeight)
                                        .padding(.leading, CurioFormMetrics.rowLeadingPadding)
                                        .padding(.trailing, CurioFormMetrics.rowTrailingPadding)
                                        .padding(.vertical, 8.5)

                                        if idx < store.picklists.count - 1 {
                                            CurioFormDivider()
                                        }
                                    }
                                }
                            }
                        }
                        .padding(.horizontal, CurioFormMetrics.sheetHorizontalPadding)
                        .padding(.top, 4)
                        .padding(.bottom, 22)
                    }
                    .curioFluidScroll { listsHeader }
                }
        }
        .curioFlexibleSheetFrame(idealWidth: 432, idealHeight: 490)
        .alert(
            listDeletionPrompt?.title ?? "Delete Shared List?",
            isPresented: Binding(
                get: { listDeletionPrompt != nil },
                set: { if !$0 { listDeletionPrompt = nil } }
            )
        ) {
            Button("Cancel", role: .cancel) {
                listDeletionPrompt = nil
            }
            if let prompt = listDeletionPrompt {
                Button(prompt.confirmButtonTitle, role: .destructive) {
                    let action = prompt.onConfirm
                    listDeletionPrompt = nil
                    action()
                }
            }
        } message: {
            if let prompt = listDeletionPrompt {
                Text(prompt.message)
            }
        }
    }
}

// MARK: - 5. `Summary` Configuration Sheet (`⋯ → Summary`)

public struct SummaryConfigSheet: View {
    @Bindable var store: WorkspaceStore
    @Environment(\.dismiss) private var dismiss
    @State private var newTitle: String = ""
    @State private var newFieldID: UUID?
    @State private var newFunction: SummaryFunction = .sum

    public init(store: WorkspaceStore) {
        self.store = store
    }

    public var body: some View {
        Group {
            if var col = store.activeCollection {
                let fields = store.fieldsByCollection[col.id] ?? []

                let summaryHeader = ZStack {
                    HStack {
                        Button {
                            dismiss()
                        } label: {
                            CurioMacToolbarIcon("xmark")
                                .frame(width: 24, height: 24)
                        }
                        .curioGlassButton(shape: .circle)
                        .accessibilityLabel("Close Summary Settings")
                        Spacer()
                    }
                    Text("Summary")
                        .font(CurioTypography.sheetTitle)
                }
                .padding(.horizontal, CurioSpacing.lg)
                .frame(height: CurioSpacing.sheetHeaderHeight)

                ScrollView {
                    VStack(alignment: .leading, spacing: CurioFormMetrics.cardSpacing) {
                        CurioFormCard {
                            CurioFormToggleRow(
                                "Show Summary Card",
                                isOn: Binding(
                                    get: { col.showSummaryRibbon },
                                    set: { col.showSummaryRibbon = $0; store.updateCollection(col) }
                                )
                            )

                            CurioFormDivider()

                            CurioFormToggleRow(
                                "Include Document Count",
                                isOn: Binding(
                                    get: { col.showItemCountInSummary },
                                    set: { col.showItemCountInSummary = $0; store.updateCollection(col) }
                                )
                            )

                            CurioFormDivider()

                            CurioFormToggleRow(
                                "Pin Summary to Bottom",
                                isOn: Binding(
                                    get: { col.summaryPinnedToBottom },
                                    set: { col.summaryPinnedToBottom = $0; store.updateCollection(col) }
                                )
                            )
                        }

                        if !col.summaryEntries.isEmpty {
                            VStack(alignment: .leading, spacing: 6) {
                                CurioSectionHeader("Summary Rows")

                                CurioFormCard {
                                    ForEach(Array(col.summaryEntries.enumerated()), id: \.element.id) { idx, entry in
                                        HStack {
                                            VStack(alignment: .leading, spacing: 2) {
                                                Text(entry.title)
                                                    .font(.system(size: 13.5, weight: .medium))
                                                let fName = fields.first(where: { $0.id == entry.fieldID })?.name ?? "Documents"
                                                Text("\(entry.function.displayName) — \(fName)")
                                                    .font(.system(size: 11.5))
                                                    .foregroundStyle(.secondary)
                                            }
                                            Spacer()
                                            Text(store.evaluateSummaryEntry(entry, in: col))
                                                .font(.system(size: 13))
                                                .foregroundStyle(.secondary)
                                            Button {
                                                col.summaryEntries.remove(at: idx)
                                                store.updateCollection(col)
                                            } label: {
                                                Image(systemName: "minus.circle.fill")
                                                    .foregroundStyle(.red)
                                            }
                                            .buttonStyle(.plain)
                                            .padding(.leading, 6)
                                        }
                                        .frame(maxWidth: .infinity, minHeight: CurioFormMetrics.rowMinHeight)
                                        .padding(.leading, CurioFormMetrics.rowLeadingPadding)
                                        .padding(.trailing, CurioFormMetrics.rowTrailingPadding)
                                        .padding(.vertical, 8.5)

                                        if idx < col.summaryEntries.count - 1 {
                                            CurioFormDivider()
                                        }
                                    }
                                }
                            }
                        }

                        VStack(alignment: .leading, spacing: 6) {
                            CurioSectionHeader("Add Summary Metric")

                            CurioFormCard {
                                CurioFormTextInputRow("Label (e.g. Monthly expense)", text: $newTitle)

                                CurioFormDivider()

                                CurioFormControlRow("Field") {
                                    Picker("Field", selection: $newFieldID) {
                                        Text("Select field…").tag(UUID?.none)
                                        ForEach(fields) { f in
                                            Text(f.name).tag(UUID?.some(f.id))
                                        }
                                    }
                                    .labelsHidden()
                                    .fixedSize()
                                }

                                CurioFormDivider()

                                CurioFormControlRow("Function") {
                                    Picker("Function", selection: $newFunction) {
                                        ForEach(SummaryFunction.allCases) { fn in
                                            Text(fn.displayName).tag(fn)
                                        }
                                    }
                                    .labelsHidden()
                                    .fixedSize()
                                }

                                CurioFormDivider()

                                HStack {
                                    Spacer()
                                    Button("Add Summary Row") {
                                        let resolvedField = fields.first(where: { $0.id == newFieldID }) ?? fields.first
                                        let label = newTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                            ? (resolvedField?.name ?? "Summary")
                                            : newTitle.trimmingCharacters(in: .whitespacesAndNewlines)
                                        var updated = col
                                        updated.summaryEntries.append(
                                            CollectionSummaryEntry(
                                                title: label,
                                                fieldID: resolvedField?.id,
                                                function: newFunction
                                            )
                                        )
                                        updated.showSummaryRibbon = true
                                        store.updateCollection(updated)
                                        newTitle = ""
                                    }
                                    .curioGlassButton(prominent: true)
                                    .curioTutorialTarget(
                                        store.isTutorialStepActive(.configureFieldsAndSummary),
                                        step: .configureFieldsAndSummary,
                                        id: "macAddSummaryRowButton",
                                        shape: .capsule,
                                        priority: 52,
                                        insetPadding: 3
                                    )
                                }
                                .frame(maxWidth: .infinity, minHeight: CurioFormMetrics.rowMinHeight)
                                .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                                .padding(.vertical, 8)
                            }
                        }
                    }
                    .padding(.horizontal, CurioFormMetrics.sheetHorizontalPadding)
                    .padding(.top, 4)
                    .padding(.bottom, 22)
                }
                .curioFluidScroll { summaryHeader }
            }
        }
        .curioFlexibleSheetFrame(idealWidth: 442, idealHeight: 530)
        .onAppear {
            if store.isTutorialStepActive(.configureFieldsAndSummary),
               let activeCol = store.activeCollection {
                let colFields = store.fieldsByCollection[activeCol.id] ?? []
                if newTitle.isEmpty {
                    newTitle = SneakerTutorialSpec.summaryTotalTitle
                }
                if newFieldID == nil {
                    newFieldID = colFields.first(where: { $0.kind == .currency || $0.kind == .decimal })?.id
                }
                newFunction = .sum
            }
        }
        .curioMacTutorialModalGuide(
            store: store,
            step: .configureFieldsAndSummary,
            title: "Add Total Value Summary",
            instruction: "Click Add Summary Row.",
            checklistItems: store.tutorialStep2ChecklistPills
        )
    }
}

// MARK: - 6. `New view` Builder Sheet (`⋯ → New view`)

public struct NewViewBuilderSheet: View {
    @Bindable var store: WorkspaceStore
    @Environment(\.dismiss) private var dismiss
    @State private var name: String = ""
    @State private var layout: ViewLayoutMode = .table
    @State private var sortFieldID: UUID?
    @State private var sortAscending: Bool = true
    @State private var matchAll: Bool = true
    @State private var rules: [FilterRule] = []

    public init(store: WorkspaceStore) {
        self.store = store
    }

    public var body: some View {
        let fields = store.activeFields

        let newViewHeader = ZStack {
            HStack {
                Button {
                    dismiss()
                } label: {
                    CurioMacToolbarIcon("xmark")
                        .frame(width: 24, height: 24)
                }
                .curioGlassButton(shape: .circle)
                .help("Cancel")
                .accessibilityLabel("Cancel")
                .keyboardShortcut(.cancelAction)

                Spacer()

                Button {
                    guard let colID = store.selectedCollectionID else { return }
                    let finalName = name.trimmingCharacters(in: .whitespaces).isEmpty ? "Saved View" : name
                    let v = SavedViewDefinition(
                        collectionID: colID,
                        name: finalName,
                        layout: layout,
                        sortFieldID: sortFieldID,
                        sortAscending: sortAscending,
                        matchAllFilters: matchAll,
                        filters: rules
                    )
                    store.saveSmartView(v)
                    dismiss()
                } label: {
                    CurioMacToolbarIcon("checkmark")
                        .frame(width: 24, height: 24)
                }
                .curioGlassButton(prominent: true, shape: .circle)
                .help("Save")
                .accessibilityLabel("Save")
                .keyboardShortcut(.defaultAction)
            }
            Text("New view")
                .font(CurioTypography.sheetTitle)
        }
        .padding(.horizontal, CurioSpacing.lg)
        .frame(height: CurioSpacing.sheetHeaderHeight)

        return ScrollView {
            VStack(alignment: .leading, spacing: CurioFormMetrics.cardSpacing) {
                CurioFormCard {
                    CurioFormTextInputRow("View name", text: $name)
                        }

                        CurioFormCard {
                            CurioFormControlRow("Sort by") {
                                Picker("Sort by", selection: $sortFieldID) {
                                    Text("Default").tag(UUID?.none)
                                    ForEach(fields) { f in
                                        Text(f.name).tag(UUID?.some(f.id))
                                    }
                                }
                                .labelsHidden()
                                .fixedSize()
                            }

                            CurioFormDivider()

                            CurioFormToggleRow("Sort ascending", isOn: $sortAscending)
                        }

                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                CurioSectionHeader("Conditions")
                                Spacer()
                                Picker("Condition Match Mode", selection: $matchAll) {
                                    Text("Match All").tag(true)
                                    Text("Match Any").tag(false)
                                }
                                .labelsHidden()
                                .fixedSize()
                                .padding(.trailing, CurioFormMetrics.switchTrailingPadding)
                            }

                            CurioFormCard {
                                VStack(alignment: .leading, spacing: 8) {
                                    ForEach(Array(rules.enumerated()), id: \.element.id) { idx, _ in
                                        HStack(spacing: 6) {
                                            Picker("Filter Field", selection: $rules[idx].fieldID) {
                                                ForEach(fields) { f in
                                                    Text(f.name).tag(f.id)
                                                }
                                            }
                                            .labelsHidden()
                                            .frame(width: 120)

                                            Picker("Filter Operator", selection: $rules[idx].op) {
                                                ForEach(FilterOperator.allCases) { op in
                                                    Text(op.displayName).tag(op)
                                                }
                                            }
                                            .labelsHidden()
                                            .frame(width: 105)

                                            if rules[idx].op.requiresQueryOperand {
                                                TextField(
                                                    "",
                                                    text: $rules[idx].operand,
                                                    prompt: Text("Value").foregroundStyle(.secondary.opacity(0.55))
                                                )
                                                .textFieldStyle(.roundedBorder)
                                                .accessibilityLabel("Filter Value")
                                            } else {
                                                Spacer()
                                            }

                                            Button {
                                                rules.remove(at: idx)
                                            } label: {
                                                Image(systemName: "minus.circle.fill").foregroundStyle(.red)
                                            }
                                            .buttonStyle(.plain)
                                        }
                                    }

                                    Button("+ Add Condition") {
                                        if let first = fields.first {
                                            rules.append(FilterRule(fieldID: first.id))
                                        }
                                    }
                                    .buttonStyle(.plain)
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundStyle(Color.accentColor)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(CurioFormMetrics.rowLeadingPadding)
                            }
                        }
                    }
                    .padding(.horizontal, CurioFormMetrics.sheetHorizontalPadding)
                    .padding(.top, 4)
                    .padding(.bottom, 22)
        }
        .curioFluidScroll { newViewHeader }
        .curioFlexibleSheetFrame(idealWidth: 462, idealHeight: 480)
    }
}

// MARK: - 8. Online Catalog Auto-Fill Sheet (`⋯ → Auto-Fill`)

public struct CommandAndCatalogSheet: View {
    @Bindable var store: WorkspaceStore
    @State private var query: String = ""
    @State private var catalogCategoryOverride: CatalogCategory?
    @State private var catalogResults: [CatalogSearchItem] = []
    @State private var isSearchingCatalog: Bool = false
    @State private var importingItemID: String?
    @State private var showLocalAutoFillConsent: Bool = false
    @Environment(\.dismiss) private var dismiss

    public init(store: WorkspaceStore, initialTab: Int = 1) {
        self.store = store
    }

    public var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Image(systemName: "sparkles")
                    .foregroundStyle(Color.accentColor)
                TextField(
                    "",
                    text: $query,
                    prompt: Text("Search instant local pack or online catalog…")
                        .foregroundStyle(.secondary.opacity(0.6))
                )
                .textFieldStyle(.plain)
                .font(.system(size: 15))
                .onChange(of: query) { _, newValue in
                    runInstantLocalPreview(for: newValue)
                }
                .onSubmit {
                    runOnlineSearch()
                }

                Button {
                    dismiss()
                } label: {
                    CurioMacToolbarIcon("xmark")
                        .frame(width: 24, height: 24)
                }
                .curioGlassButton(shape: .circle)
                .help("Close")
                .accessibilityLabel("Close Auto-Fill")
            }
            .padding(.horizontal, CurioSpacing.lg)
            .frame(height: CurioSpacing.sheetHeaderHeight)

            onlineCatalogList
        }
        .curioFlexibleSheetFrame(idealWidth: 612, idealHeight: 470)
        .sheet(isPresented: $showLocalAutoFillConsent) {
            OfflineAutoFillConsentSheet(
                onKeepOffline: { showLocalAutoFillConsent = false },
                onAllowAutoFill: {
                    CurioPrivacyPolicy.shared.isOfflineModeEnabled = false
                    CurioPrivacyPolicy.shared.hasSeenAutoFillConsentPrompt = true
                    store.privacyRefreshRevision &+= 1
                    showLocalAutoFillConsent = false
                    executeOnlineSearch()
                }
            )
        }
    }

    private var onlineCatalogList: some View {
        let col = store.activeCollection
        let selectedCategory: CatalogCategory? = catalogCategoryOverride ?? ((col?.autoFillEnabled == true) ? col?.catalogCategory : nil)
        let availableCategories = CatalogCategory.allCases.filter {
            $0 != .customREST || col?.customCatalogConfig != nil
        }
        return VStack(spacing: 12) {
            HStack(spacing: 10) {
                Text("Target: \(col?.name ?? "None")")
                    .font(.system(size: 12.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                Menu {
                    Section("Catalog Source") {
                        ForEach(availableCategories) { cat in
                            Button {
                                catalogCategoryOverride = cat
                                let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
                                if !trimmed.isEmpty {
                                    runInstantLocalPreview(for: trimmed, categoryOverride: cat)
                                    if !CurioPrivacyPolicy.shared.isOfflineModeEnabled {
                                        executeOnlineSearch()
                                    }
                                }
                            } label: {
                                HStack {
                                    Label(cat.displayName, systemImage: cat.symbolName)
                                    if selectedCategory == cat {
                                        Image(systemName: "checkmark")
                                    }
                                }
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: selectedCategory?.symbolName ?? "sparkles")
                            .font(.system(size: 11, weight: .semibold))
                        Text(selectedCategory?.shortName ?? "Select Source")
                            .font(.system(size: 11.5, weight: .medium))
                        Image(systemName: "chevron.down")
                            .font(.system(size: 8, weight: .bold))
                    }
                    .foregroundStyle(Color.accentColor)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.accentColor.opacity(0.11), in: Capsule())
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .help("Select Auto-Fill Source")

                Spacer()

                Button {
                    promptQuickPackImport()
                } label: {
                    Label("Import Pack…", systemImage: "shippingbox")
                }
                .curioPillButton()
                .controlSize(.small)
                .help("\(store.coreStore.localCatalogIndex.totalIndexedItems().formatted()) local FTS5 items indexed — import .curiocatalog.json or .gz domain shard")

                Button("Search") { runOnlineSearch() }
                    .curioGlassButton(prominent: true)
                    .controlSize(.small)
                    .disabled(selectedCategory == nil)
                    .help("Search")
            }
            .padding(.horizontal, CurioFormMetrics.sheetHorizontalPadding)
            .padding(.top, 10)

            if let activeCategory = selectedCategory {
                if isSearchingCatalog {
                    Spacer()
                    ProgressView("Searching \(activeCategory.shortName)…")
                    Spacer()
                } else if catalogResults.isEmpty {
                    Spacer()
                    Text("Type a query above and press Return to auto-fill mapped fields from \(activeCategory.displayName).")
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 28)
                    Spacer()
                } else {
                    ScrollView {
                        VStack(spacing: 8) {
                            ForEach(catalogResults) { item in
                                HStack(spacing: 12) {
                                    if let artURL = item.artworkURL {
                                        GuardedRemoteImageThumb(
                                            url: artURL,
                                            cornerRadius: 8,
                                            insetPadding: 6,
                                            fillFrame: false
                                        )
                                        .frame(width: 48, height: 54)
                                    } else {
                                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                                            .fill(Color.primary.opacity(0.05))
                                            .frame(width: 48, height: 54)
                                            .overlay {
                                                Image(systemName: activeCategory.symbolName)
                                                    .font(.system(size: 15))
                                                    .foregroundStyle(.tertiary)
                                            }
                                    }

                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(item.title)
                                            .font(.system(size: 13.5, weight: .semibold))
                                            .lineLimit(1)
                                        Text([item.creator, item.year.map(String.init) ?? "", item.genre, item.providerName].filter { !$0.isEmpty }.joined(separator: ", "))
                                            .font(.system(size: 12))
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                    }
                                    Spacer()
                                    Button {
                                        importingItemID = item.id
                                        Task {
                                            await store.importCatalogItem(item, categoryOverride: activeCategory)
                                            importingItemID = nil
                                            dismiss()
                                        }
                                    } label: {
                                        if importingItemID == item.id {
                                            ProgressView()
                                                .controlSize(.small)
                                        } else {
                                            Text("Add")
                                        }
                                    }
                                    .curioPillButton()
                                    .disabled(importingItemID != nil)
                                }
                                .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                                .padding(.vertical, 9)
                                .curioGroupedCard(cornerRadius: CurioFormMetrics.cardCornerRadius)
                            }
                        }
                        .padding(.horizontal, CurioFormMetrics.sheetHorizontalPadding)
                        .padding(.bottom, 16)
                    }
                    .curioFluidScroll()
                }
            } else {
                Spacer()
                VStack(spacing: 10) {
                    Text("Select an Auto-Fill source first:")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.secondary)
                    CurioWrappingFlowLayout(horizontalSpacing: 8, verticalSpacing: 8) {
                        ForEach(availableCategories) { cat in
                            Button {
                                catalogCategoryOverride = cat
                            } label: {
                                Label(cat.displayName, systemImage: cat.symbolName)
                            }
                            .curioPillButton()
                            .help("Auto-Fill from \(cat.displayName)")
                        }
                    }
                    .frame(maxWidth: 420)
                }
                Spacer()
            }
        }
    }

    private func runInstantLocalPreview(for rawText: String, categoryOverride: CatalogCategory? = nil) {
        guard let col = store.activeCollection else { return }
        guard let activeCategory = categoryOverride ?? catalogCategoryOverride ?? (col.autoFillEnabled ? col.catalogCategory : nil) else {
            return
        }
        let trimmed = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 2 else {
            if trimmed.isEmpty {
                catalogResults = []
            }
            return
        }
        catalogResults = store.coreStore.searchInstantCatalog(
            query: trimmed,
            category: activeCategory,
            limit: 16
        )
    }

    private func runOnlineSearch() {
        guard let col = store.activeCollection else { return }
        let selectedCategory = catalogCategoryOverride ?? (col.autoFillEnabled ? col.catalogCategory : nil)
        guard let activeCategory = selectedCategory else { return }
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        let localMatches = store.coreStore.searchInstantCatalog(query: q, category: activeCategory, limit: 16)
        if !localMatches.isEmpty {
            catalogResults = localMatches
        }
        if CurioPrivacyPolicy.shared.isOfflineModeEnabled {
            showLocalAutoFillConsent = true
            return
        }
        executeOnlineSearch()
    }

    private func executeOnlineSearch() {
        guard let col = store.activeCollection else { return }
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        guard let activeCategory = catalogCategoryOverride ?? (col.autoFillEnabled ? col.catalogCategory : nil) else { return }
        let instantHits = store.coreStore.searchInstantCatalog(query: q, category: activeCategory, limit: 16)
        if !instantHits.isEmpty && catalogResults.isEmpty {
            catalogResults = instantHits
        }
        isSearchingCatalog = true
        Task {
            do {
                catalogResults = try await store.coreStore.searchHybridCatalog(
                    query: q,
                    category: activeCategory,
                    customConfig: col.customCatalogConfig
                )
            } catch {
                store.alertBannerMessage = error.localizedDescription
                if instantHits.isEmpty {
                    catalogResults = []
                }
            }
            isSearchingCatalog = false
        }
    }

    private func promptQuickPackImport() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = true
        panel.allowedContentTypes = [.json, .gzip, .data]
        panel.allowsOtherFileTypes = true
        panel.prompt = "Import Pack"
        if panel.runModal() == .OK, !panel.urls.isEmpty {
            var count = 0
            for url in panel.urls {
                if let meta = try? store.coreStore.importCatalogPackFile(from: url) {
                    count += meta.itemCount
                }
            }
            if count > 0 {
                store.showUndoDeleteBanner = false
                store.alertBannerMessage = "Indexed \(count.formatted()) catalog items into local FTS5."
                let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
                if trimmed.count >= 2 {
                    runInstantLocalPreview(for: trimmed)
                }
            }
        }
    }
}

