import Accessibility
import Charts
import CryptoKit
import CurioCore
import PhotosUI
import SwiftUI
import UIKit

// MARK: - 3. Fields Manager Sheet (`Fields` -> `Edit field` / `New field`, 1:1 Mac Verbiage)

public struct MobileFieldsManagerSheet: View {
    @Bindable var store: MobileWorkspaceStore
    public let collectionID: UUID
    @Environment(\.dismiss) private var dismiss

    @State private var isEditMode: Bool
    @State private var editingField: FieldDefinition?
    @State private var isAddingNewField: Bool = false
    @State private var showSummarySheetFromFields: Bool = false
    @State private var infoKind: FieldKind?
    @State private var fieldDeletionPrompt: CurioConfirmationAlertPrompt?

    public init(store: MobileWorkspaceStore, collectionID: UUID, initialEditMode: Bool = false) {
        self.store = store
        self.collectionID = collectionID
        self._isEditMode = State(initialValue: initialEditMode)
    }

    private var mobileFieldsTutorialInstruction: String {
        if store.isTutorialStepActive(.addBarcodeField) {
            return "Tap the glowing Barcode / QR Code row."
        }
        let prog = store.tourCoordinator.schemaProgress
        if !prog.hasConditionDropdown {
            return "Tap the glowing Single-Select row to add Condition."
        } else if !prog.hasPhotoField {
            return "Tap the glowing Image row to add Photo."
        } else {
            return "Tap the glowing Collection Summary Totals row."
        }
    }

    public var body: some View {
        let existing = store.fields(for: collectionID)
        let activeCol = store.collections.first(where: { $0.id == collectionID })
        let expectedKind = store.isOnboardingTutorialActive ? store.tourCoordinator.expectedFieldKindToAdd : nil
        let highlightSummaryShortcut = store.isOnboardingTutorialActive && store.tourCoordinator.needsSummarySetupInStep2

        return NavigationStack {
            ScrollViewReader { scrollProxy in
                List {
                    if !existing.isEmpty {
                        Section {
                            ForEach(existing) { field in
                                HStack(spacing: 12) {
                                    if isEditMode && existing.count > 1 {
                                        Button {
                                            fieldDeletionPrompt = CurioDestructiveImpact.fieldDeletionPrompt(
                                                field: field,
                                                collectionID: collectionID,
                                                in: store.coreStore
                                            ) {
                                                withAnimation(CurioMobileAppleMotion.selectionSpring) {
                                                    store.deleteField(field.id)
                                                }
                                            }
                                        } label: {
                                            Image(systemName: "minus.circle.fill")
                                                .foregroundStyle(.red)
                                                .font(.title3)
                                        }
                                        .buttonStyle(.plain)
                                    }

                                    Button {
                                        guard !isEditMode else { return }
                                        isAddingNewField = false
                                        editingField = field
                                    } label: {
                                        HStack(spacing: 12) {
                                            Image(systemName: field.kind.symbolName)
                                                .foregroundStyle(.secondary)
                                                .frame(width: 22)

                                            Text(field.name)
                                                .font(.body)
                                                .foregroundStyle(.primary)

                                            Spacer()

                                            if !isEditMode {
                                                Text(field.isPrimaryTitle ? "\(field.kind.displayName) · Title" : field.kind.displayName)
                                                    .font(.footnote)
                                                    .foregroundStyle(field.isPrimaryTitle ? Color.accentColor : Color.secondary)
                                                CurioAppleDisclosureChevron()
                                            }
                                        }
                                        .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                    .disabled(isEditMode)
                                    .hoverEffect(.highlight)
                                }
                            }
                            .onMove { indices, newOffset in
                                var updated = existing
                                updated.move(fromOffsets: indices, toOffset: newOffset)
                                store.reorderFields(in: collectionID, orderedFields: updated)
                            }
                        }
                    }

                    if let activeCol, activeCol.containerKind == .collection {
                        Section {
                            Button {
                                showSummarySheetFromFields = true
                            } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: "sum")
                                        .foregroundStyle(Color.accentColor)
                                        .frame(width: 22)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("Collection Summary Totals…")
                                            .font(.body.weight(.medium))
                                            .foregroundStyle(.primary)
                                        Text(
                                            activeCol.summaryEntries.isEmpty
                                                ? "Calculate Sum, Average, or Count across items"
                                                : "^[\(activeCol.summaryEntries.count) summary metric](inflect: true) configured"
                                        )
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    CurioAppleDisclosureChevron()
                                }
                            }
                            .buttonStyle(.plain)
                            .curioTutorialTarget(
                                highlightSummaryShortcut,
                                step: .configureFieldsAndSummary,
                                id: "mobileCollectionSummaryShortcutRow",
                                shape: .roundedRect(12),
                                priority: 48,
                                insetPadding: 4
                            )
                            .id("mobileSummaryShortcutRow")
                        } header: {
                            CurioMobileSectionHeader("Collection Summary")
                        }
                        .textCase(nil)
                    }

                    Section {
                        ForEach(FieldKind.allFieldsCatalogOrder) { kind in
                            let isTargetKind = (expectedKind == kind)
                            HStack(spacing: 12) {
                                Button {
                                    beginNewField(of: kind, sortOrder: existing.count)
                                } label: {
                                    HStack(spacing: 12) {
                                        if isEditMode {
                                            Image(systemName: "plus.circle.fill")
                                                .foregroundStyle(.green)
                                                .font(.title3)
                                        }
                                        Image(systemName: kind.symbolName)
                                            .foregroundStyle(isTargetKind ? Color.blue : .secondary)
                                            .frame(width: 22)
                                        Text(kind.displayName)
                                            .font(isTargetKind ? .body.weight(.semibold) : .body)
                                            .foregroundStyle(.primary)
                                        Spacer()
                                    }
                                }
                                .buttonStyle(.plain)

                                if kind.needsFieldsCatalogInfoButton && !isEditMode {
                                    Button {
                                        infoKind = kind
                                    } label: {
                                        Image(systemName: "info.circle")
                                            .foregroundStyle(.secondary)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .curioTutorialTarget(
                                isTargetKind,
                                step: store.tourCoordinator.activeStep ?? .configureFieldsAndSummary,
                                id: "mobileCatalogFieldRow:\(kind.rawValue)",
                                shape: .roundedRect(10),
                                priority: 45,
                                insetPadding: 4
                            )
                            .id("mobileCatalogKind:\(kind.rawValue)")
                        }
                    } header: {
                        CurioMobileSectionHeader("All Fields")
                    }
                    .textCase(nil)
                }
                .contentMargins(.bottom, store.isOnboardingTutorialActive ? 96 : 0, for: .scrollContent)
                .onAppear {
                    scrollMobileFieldsTarget(proxy: scrollProxy, expectedKind: expectedKind, summaryNeeded: highlightSummaryShortcut)
                }
                .onChange(of: expectedKind) { _, nextKind in
                    scrollMobileFieldsTarget(proxy: scrollProxy, expectedKind: nextKind, summaryNeeded: store.tourCoordinator.needsSummarySetupInStep2)
                }
                .onChange(of: highlightSummaryShortcut) { _, needed in
                    if needed {
                        withAnimation(.easeInOut(duration: 0.25)) {
                            scrollProxy.scrollTo("mobileSummaryShortcutRow", anchor: .center)
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .curioMobileListEdgeBlur()
            .environment(\.editMode, .constant(isEditMode ? .active : .inactive))
            .navigationTitle("Fields")
            .navigationBarTitleDisplayMode(.inline)
            .scrollDismissesKeyboard(.interactively)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        dismiss()
                    } label: {
                        CurioAppleToolbarIcon("xmark")
                    }
                    .accessibilityLabel("Close")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        withAnimation(CurioMobileAppleMotion.selectionSpring) {
                            isEditMode.toggle()
                        }
                    } label: {
                        CurioAppleToolbarIcon(isEditMode ? "checkmark" : "slider.horizontal.3")
                    }
                    .accessibilityLabel(isEditMode ? "Done" : "Edit")
                }
            }
            .sheet(item: $editingField) { field in
                MobileEditSingleFieldSheet(
                    store: store,
                    field: field,
                    isNew: isAddingNewField,
                    canDelete: existing.count > 1
                )
            }
            .sheet(isPresented: $showSummarySheetFromFields) {
                MobileSummaryConfigSheet(store: store, collectionID: collectionID)
            }
            .sheet(item: $infoKind) { kind in
                MobileInfoGuideSheet(
                    title: kind.displayName,
                    summary: kind.tooltipExplanation
                        .replacingOccurrences(of: "Touch ID", with: "Face ID")
                        .replacingOccurrences(of: "macOS Keychain", with: "Keychain")
                        .replacingOccurrences(of: "records", with: "documents")
                        .replacingOccurrences(of: "record", with: "document"),
                    steps: [],
                    example: kind.tooltipExample
                )
                .presentationDetents([.medium])
            }
            .alert(
                fieldDeletionPrompt?.title ?? "Delete Field?",
                isPresented: Binding(
                    get: { fieldDeletionPrompt != nil },
                    set: { if !$0 { fieldDeletionPrompt = nil } }
                )
            ) {
                Button("Cancel", role: .cancel) { fieldDeletionPrompt = nil }
                if let prompt = fieldDeletionPrompt {
                    Button(prompt.confirmButtonTitle, role: .destructive) {
                        let action = prompt.onConfirm
                        fieldDeletionPrompt = nil
                        action()
                    }
                }
            } message: {
                if let prompt = fieldDeletionPrompt {
                    Text(prompt.message)
                }
            }
        }
        .curioMobileTutorialModalGuide(
            store: store,
            step: store.isTutorialStepActive(.addBarcodeField) ? .addBarcodeField : .configureFieldsAndSummary,
            title: store.isTutorialStepActive(.addBarcodeField) ? "Add Barcode Field" : "Configure Sneaker Fields",
            instruction: mobileFieldsTutorialInstruction,
            checklistItems: store.tutorialStep2ChecklistPills
        )
    }

    private func scrollMobileFieldsTarget(
        proxy: ScrollViewProxy,
        expectedKind: FieldKind?,
        summaryNeeded: Bool
    ) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.10) {
            withAnimation(.easeInOut(duration: 0.25)) {
                if summaryNeeded {
                    proxy.scrollTo("mobileSummaryShortcutRow", anchor: .center)
                } else if let expectedKind {
                    proxy.scrollTo("mobileCatalogKind:\(expectedKind.rawValue)", anchor: .center)
                }
            }
        }
    }

    private func beginNewField(of kind: FieldKind, sortOrder: Int) {
        if store.isOnboardingTutorialActive {
            if kind == .summary && store.isTutorialStepActive(.configureFieldsAndSummary) {
                showSummarySheetFromFields = true
                return
            }
            if let prefilled = store.coreStore.makeTutorialPrefilledFieldDraft(
                kind: kind,
                in: collectionID,
                activeStep: store.tourCoordinator.activeStep
            ) {
                isAddingNewField = true
                editingField = prefilled
                return
            }
        }
        var config = FieldConfiguration()
        if kind == .currency { config.currencyCode = "USD" }
        if kind == .documentReference || kind == .documents {
            config.targetCollectionID = store.collections.first(where: { $0.id != collectionID })?.id ?? collectionID
        }
        if kind == .group {
            config.groupItemKind = .text
            config.groupRepeatMode = .dynamic
            config.groupFixedCount = 3
        }
        if kind == .codeBlock {
            config.codeLanguage = "auto"
            config.showCodeLineNumbers = true
        }
        if kind == .address {
            config.documentMapDisplay = .small
            config.collectionMapDisplay = .none
        }
        let draft = FieldDefinition(
            collectionID: collectionID,
            name: kind.displayName,
            kind: kind,
            sortOrder: sortOrder,
            showInTable: kind != .image && kind != .secret && kind != .multilineText && kind != .codeBlock,
            configuration: config
        )
        isAddingNewField = true
        editingField = draft
    }
}

struct MobileEditSingleFieldSheet: View {
    @Bindable var store: MobileWorkspaceStore
    @State var field: FieldDefinition
    let isNew: Bool
    let canDelete: Bool
    @Environment(\.dismiss) private var dismiss

    @State private var newOptionText: String = ""
    @State private var addInverseRelationship: Bool = true
    @State private var formulaSelectedRange: NSRange = NSRange(location: 0, length: 0)
    @State private var formulaFocusTrigger: Int = 0
    @State private var visibilityFormulaRange: NSRange = NSRange(location: 0, length: 0)
    @State private var visibilityFormulaFocusTrigger: Int = 0
    @State private var fieldDeletionPrompt: CurioConfirmationAlertPrompt?

    private let currencyChoices = ["USD", "EUR", "GBP", "CAD", "AUD", "JPY", "CHF"]

    private var formulaVariableTokens: [String] {
        let sibs = store.fields(for: field.collectionID).filter { $0.id != field.id }
        var tokens: [String] = sibs
            .filter { $0.kind != .image && $0.kind != .secret }
            .map(\.name)
        for linkField in sibs where (linkField.kind == .documentReference || linkField.kind == .documents || linkField.kind == .inverseRelationship) {
            let targetFields = store.targetFieldsForRelationshipField(linkField)
                .filter { $0.kind != .image && $0.kind != .secret && $0.kind != .inverseRelationship }
            for tf in targetFields.prefix(8) {
                tokens.append("\(linkField.name).\(tf.name)")
            }
        }
        return tokens
    }

    private func insertFormulaToken(_ snippet: String, cursorOffsetInSnippet: Int? = nil) {
        let current = field.configuration.formulaExpression ?? ""
        let currentNS = current as NSString
        let safeLoc = min(max(0, formulaSelectedRange.location), currentNS.length)
        let safeLen = min(max(0, formulaSelectedRange.length), currentNS.length - safeLoc)
        let replaceRange = NSRange(location: safeLoc, length: safeLen)
        let updated = currentNS.replacingCharacters(in: replaceRange, with: snippet)
        let snippetLen = (snippet as NSString).length
        let offset = cursorOffsetInSnippet.map { min(max(0, $0), snippetLen) } ?? snippetLen
        field.configuration.formulaExpression = updated
        formulaSelectedRange = NSRange(location: safeLoc + offset, length: 0)
        formulaFocusTrigger &+= 1
    }

    private func applyFullFormulaExample(_ example: String) {
        field.configuration.formulaExpression = example
        formulaSelectedRange = NSRange(location: (example as NSString).length, length: 0)
        formulaFocusTrigger &+= 1
    }

    private func insertVisibilityFormulaToken(_ snippet: String) {
        var rule = field.configuration.conditionalVisibility ?? ConditionalVisibilityRule(isEnabled: true, mode: .formula)
        let currentNS = rule.formulaCondition as NSString
        let safeLoc = min(max(0, visibilityFormulaRange.location), currentNS.length)
        let safeLen = min(max(0, visibilityFormulaRange.length), currentNS.length - safeLoc)
        let replaceRange = NSRange(location: safeLoc, length: safeLen)
        rule.formulaCondition = currentNS.replacingCharacters(in: replaceRange, with: snippet)
        field.configuration.conditionalVisibility = rule
        visibilityFormulaRange = NSRange(location: safeLoc + (snippet as NSString).length, length: 0)
        visibilityFormulaFocusTrigger &+= 1
    }

    private func makeDefaultVisibilityClause(from siblings: [FieldDefinition]) -> VisibilityConditionClause? {
        guard let firstSib = siblings.first else { return nil }
        let defaultOp = VisibilityConditionOperator.supportedOperators(for: firstSib.kind).first ?? .equals
        let defaultVal: String = {
            if firstSib.kind == .select || firstSib.kind == .multiSelect {
                return store.resolvedOptions(for: firstSib).first?.name ?? ""
            }
            return ""
        }()
        return VisibilityConditionClause(sourceFieldID: firstSib.id, op: defaultOp, comparisonValue: defaultVal)
    }

    var body: some View {
        let col = store.collections.first(where: { $0.id == field.collectionID })
        let siblingFields = store.fields(for: field.collectionID).filter { $0.id != field.id }

        return NavigationStack {
            Form {
                Section {
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text("Name")
                            .frame(minWidth: 72, alignment: .leading)
                        TextField("Field name", text: $field.name)
                            .multilineTextAlignment(.trailing)
                    }
                    if !field.kind.isComputed && !field.isPrimaryTitle {
                        Toggle("Required Field", isOn: $field.isRequired)
                    }
                }

                // Type-specific configuration
                switch field.kind {
                case .currency:
                    Section {
                        Picker("Currency", selection: Binding(
                            get: { field.configuration.currencyCode ?? "USD" },
                            set: { field.configuration.currencyCode = $0 }
                        )) {
                            ForEach(currencyChoices, id: \.self) { code in
                                Text(code).tag(code)
                            }
                        }
                    }

                case .codeBlock:
                    Section {
                        Picker("Default Language", selection: Binding(
                            get: { CodeBlockLanguage.fromAlias(field.configuration.codeLanguage) ?? .auto },
                            set: { field.configuration.codeLanguage = $0.rawValue }
                        )) {
                            ForEach(CodeBlockLanguage.allCases) { lang in
                                Text(lang.displayName).tag(lang)
                            }
                        }
                        Toggle("Show Line Numbers", isOn: $field.configuration.showCodeLineNumbers)
                    } header: {
                        CurioMobileSectionHeader("Code Block")
                    }
                    .textCase(nil)

                case .barcode:
                    Section {
                        Picker(selection: $field.configuration.barcodeSymbology) {
                            ForEach(BarcodeSymbologyKind.allCases) { sym in
                                Text(CurioBarcodeFriendlyCopy.friendlyTitle(for: sym)).tag(sym)
                            }
                        } label: {
                            HStack(spacing: 6) {
                                Text("Format")
                                MobileInlineInfoButton(
                                    title: CurioBarcodeFriendlyCopy.friendlyTitle(for: field.configuration.barcodeSymbology),
                                    summary: CurioBarcodeFriendlyCopy.plainSubtitle(for: field.configuration.barcodeSymbology)
                                )
                            }
                        }
                        Picker("Size in Document", selection: $field.configuration.barcodeDisplaySize) {
                            ForEach(BarcodeDisplaySize.allCases) { sz in
                                Text(sz.displayName).tag(sz)
                            }
                        }
                    } header: {
                        CurioMobileSectionHeader("Barcode & QR Code")
                    }
                    .textCase(nil)

                case .address:
                    Section {
                        Picker("Map in Document", selection: $field.configuration.documentMapDisplay) {
                            ForEach(AddressMapDisplaySize.allCases) { sz in
                                Text(sz.displayName).tag(sz)
                            }
                        }
                        Picker("Map in Collection", selection: $field.configuration.collectionMapDisplay) {
                            ForEach(AddressMapDisplaySize.allCases) { sz in
                                Text(sz.displayName).tag(sz)
                            }
                        }
                    } header: {
                        CurioMobileSectionHeader("Address & Map")
                    }
                    .textCase(nil)

                case .select, .multiSelect:
                    Section {
                        Picker("Selection Mode", selection: Binding<Bool>(
                            get: { field.kind == .multiSelect },
                            set: { isMulti in
                                field.kind = isMulti ? .multiSelect : .select
                            }
                        )) {
                            Text("Single").tag(false)
                            Text("Multiple").tag(true)
                        }

                        Picker("List Source", selection: Binding<UUID?>(
                            get: { field.configuration.sharedPicklistID },
                            set: { field.configuration.sharedPicklistID = $0 }
                        )) {
                            Text("Custom Options").tag(UUID?.none)
                            ForEach(store.picklists) { list in
                                Text(list.name).tag(UUID?.some(list.id))
                            }
                        }

                        if field.configuration.sharedPicklistID == nil {
                            ForEach(field.configuration.inlineOptions) { opt in
                                HStack {
                                    Circle()
                                        .fill(Color(hex: opt.colorHex))
                                        .frame(width: 10, height: 10)
                                    Text(opt.name)
                                    Spacer()
                                    Button(role: .destructive) {
                                        field.configuration.inlineOptions.removeAll { $0.id == opt.id }
                                    } label: {
                                        Image(systemName: "minus.circle")
                                    }
                                    .buttonStyle(.borderless)
                                }
                            }
                            HStack {
                                TextField("New option", text: $newOptionText)
                                Button("Add") {
                                    let trimmed = newOptionText.trimmingCharacters(in: .whitespacesAndNewlines)
                                    guard !trimmed.isEmpty else { return }
                                    field.configuration.inlineOptions.append(
                                        PicklistOption(name: trimmed, sortOrder: field.configuration.inlineOptions.count)
                                    )
                                    newOptionText = ""
                                }
                                .disabled(newOptionText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                            }
                        }
                    } header: {
                        CurioMobileSectionHeader("Options")
                    }
                    .textCase(nil)

                case .documentReference, .documents:
                    Section {
                        Picker("Target Collection", selection: Binding<UUID?>(
                            get: { field.configuration.targetCollectionID ?? field.collectionID },
                            set: { field.configuration.targetCollectionID = $0 }
                        )) {
                            ForEach(store.unlockedCollections) { target in
                                Text(target.name).tag(UUID?.some(target.id))
                            }
                        }
                    Toggle("Add Inverse Relationship", isOn: $addInverseRelationship)
                    } header: {
                        CurioMobileSectionHeader("Relationship")
                    }
                    .textCase(nil)
                    .onAppear {
                        if !CurioPrivacyPolicy.shared.isOfflineModeEnabled {
                            _ = try? store.coreStore.ensureWebClipsCollection(scheduleSync: false)
                        }
                    }

                case .inverseRelationship:
                    let candidates = store.incomingReferenceCandidates(for: field.collectionID)
                    Section {
                        if candidates.isEmpty {
                            Text("Add a Document or Documents field targeting this collection first.")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        } else {
                            Picker("Relationship", selection: Binding<UUID?>(
                                get: { field.configuration.inverseSourceFieldID },
                                set: { fid in
                                    field.configuration.inverseSourceFieldID = fid
                                    field.configuration.inverseSourceCollectionID = candidates.first(where: { $0.field.id == fid })?.collection.id
                                }
                            )) {
                                Text("Select…").tag(UUID?.none)
                                ForEach(candidates, id: \.field.id) { pair in
                                    Text("\(pair.collection.name) → \(pair.field.name)").tag(UUID?.some(pair.field.id))
                                }
                            }
                        }
                    } header: {
                        CurioMobileSectionHeader("Backlink Source")
                    }
                    .textCase(nil)

                case .image:
                    Section {
                        Toggle("Use as Preferred Card Image", isOn: $field.isCoverImage)
                        Toggle("Allow Web Image & Logo Search", isOn: $field.configuration.allowWebImageSearch)
                    } header: {
                        CurioMobileSectionHeader("Image Options")
                    }
                    .textCase(nil)

                case .group:
                    groupConfigurationSections

                case .formula:
                    let allCollectionFields = store.fields(for: field.collectionID)
                    let expr = field.configuration.formulaExpression ?? ""
                    let trimmedExpr = expr.trimmingCharacters(in: .whitespacesAndNewlines)
                    let validationError = trimmedExpr.isEmpty ? nil : FormulaAndSummaryEngine.validateExpression(
                        expr,
                        collectionFields: allCollectionFields,
                        fieldsByCollection: store.fieldsByCollection
                    )
                    let sampleDoc = store.documents(in: field.collectionID).first

                    Section {
                        ZStack(alignment: .topLeading) {
                            if expr.isEmpty {
                                Text("MONTHLY_COST({Amount}, {Duration})")
                                    .font(.system(.subheadline, design: .monospaced))
                                    .foregroundStyle(.tertiary)
                                    .padding(.top, 8)
                                    .padding(.leading, 4)
                                    .allowsHitTesting(false)
                            }
                            MobileCursorFormulaTextView(
                                text: Binding(
                                    get: { field.configuration.formulaExpression ?? "" },
                                    set: { field.configuration.formulaExpression = $0 }
                                ),
                                selectedRange: $formulaSelectedRange,
                                focusTrigger: $formulaFocusTrigger
                            )
                            .frame(minHeight: 74)
                        }

                        if !trimmedExpr.isEmpty {
                            if let validationError {
                                Label(validationError, systemImage: "exclamationmark.triangle.fill")
                                    .font(.caption)
                                    .foregroundStyle(.orange)
                            } else {
                                HStack {
                                    Label("Valid formula", systemImage: "checkmark.circle.fill")
                                        .font(.caption.weight(.medium))
                                        .foregroundStyle(.green)
                                    Spacer()
                                    if let sampleDoc {
                                        let preview = FormulaAndSummaryEngine.evaluateField(
                                            field,
                                            for: sampleDoc,
                                            in: store.formulaContext
                                        ).formatted(for: field)
                                        if !preview.isEmpty {
                                            Text("Preview: \(preview)")
                                                .font(.system(.caption, design: .monospaced))
                                                .foregroundStyle(.secondary)
                                                .lineLimit(1)
                                        }
                                    }
                                }
                            }
                        }

                        if !formulaVariableTokens.isEmpty {
                            VStack(alignment: .leading, spacing: 6) {
                                Text("Fields")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 6) {
                                        ForEach(formulaVariableTokens, id: \.self) { token in
                                            Button("{\(token)}") {
                                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                                insertFormulaToken("{\(token)}")
                                            }
                                            .font(.caption.monospaced())
                                            .buttonStyle(.bordered)
                                        }
                                    }
                                }
                                .curioMobileFluidScroll(axes: .horizontal, edgeFadeLength: 16)
                            }
                            .padding(.vertical, 2)
                        }

                        NavigationLink {
                            MobileFormulaGuidePage(
                                collectionFields: allCollectionFields,
                                fieldsByCollection: store.fieldsByCollection,
                                currentExpression: field.configuration.formulaExpression ?? "",
                                onInsertSnippet: { spec in
                                    insertFormulaToken(
                                        spec.insertSnippet,
                                        cursorOffsetInSnippet: spec.cursorOffsetInSnippet
                                    )
                                },
                                onUseExample: { example in
                                    applyFullFormulaExample(example)
                                }
                            )
                        } label: {
                            HStack(spacing: 10) {
                                CurioMobileBadgeIcon(systemName: "function", colorHex: "#5856D6", size: 26)
                                Text("Functions & Examples")
                            }
                        }

                        Picker("Number Format", selection: Binding(
                            get: { field.configuration.formulaFormat ?? "" },
                            set: { field.configuration.formulaFormat = $0.isEmpty ? nil : $0 }
                        )) {
                            Text("Automatic").tag("")
                            Text("Whole Number").tag("integer")
                            Text("Percent").tag("percent")
                        }
                    } header: {
                        CurioMobileSectionHeader("Formula")
                    }
                    .textCase(nil)

                case .summary:
                    let linkFields = siblingFields.filter {
                        $0.kind == .documentReference || $0.kind == .documents || $0.kind == .inverseRelationship
                    }
                    Section {
                        Picker("Relationship", selection: Binding<UUID?>(
                            get: { field.configuration.rollupLinkFieldID ?? linkFields.first?.id },
                            set: { field.configuration.rollupLinkFieldID = $0 }
                        )) {
                            Text("Select…").tag(UUID?.none)
                            ForEach(linkFields) { lf in
                                Text(lf.name).tag(UUID?.some(lf.id))
                            }
                        }

                        Picker("Function", selection: Binding(
                            get: { field.configuration.rollupFunction ?? .count },
                            set: { field.configuration.rollupFunction = $0 }
                        )) {
                            ForEach(SummaryFunction.allCases) { fn in
                                Text(fn.displayName).tag(fn)
                            }
                        }

                        if let lfid = field.configuration.rollupLinkFieldID ?? linkFields.first?.id,
                           let lf = linkFields.first(where: { $0.id == lfid }) {
                            let tFields = store.targetFieldsForRelationshipField(lf)
                            if !tFields.isEmpty {
                                Picker("Target Field", selection: Binding(
                                    get: { field.configuration.rollupTargetFieldName ?? "" },
                                    set: { field.configuration.rollupTargetFieldName = $0.isEmpty ? nil : $0 }
                                )) {
                                    Text("Document Count").tag("")
                                    ForEach(tFields) { tf in
                                        Text(tf.name).tag(tf.name)
                                    }
                                }
                            }
                        }
                    } header: {
                        CurioMobileSectionHeader("Summary Rollup")
                    }
                    .textCase(nil)

                default:
                    EmptyView()
                }

                // Presentation, Visibility & List Settings (1:1 across iPhone, iPad & Mac)
                Section {
                    Picker("Style", selection: $field.listStyle) {
                        ForEach(FieldListStyle.allCases) { style in
                            Text(style.displayName).tag(style)
                        }
                    }

                    if field.showInList && field.listStyle == .detail {
                        Toggle("Show caption", isOn: $field.configuration.showCaptionInList)
                        Toggle("Multiple lines", isOn: $field.configuration.multipleLinesInList)
                    }
                } header: {
                    CurioMobileSectionHeader("Style & List")
                } footer: {
                    if field.listStyle == .title,
                       let currentTitle = siblingFields.first(where: \.isPrimaryTitle) {
                        Text("Selecting Title replaces \"\(currentTitle.name)\" as this collection's title field.")
                    } else if field.showInList && field.listStyle == .detail {
                        Text("Fields shown in the list appear on individual lines beneath the document title.")
                    }
                }
                .textCase(nil)

                Section {
                    Toggle("Show in list", isOn: $field.showInList)
                        .disabled(field.isPrimaryTitle)
                    Toggle("Show in document", isOn: $field.showInDocument)
                    if !field.isPrimaryTitle {
                        Toggle("Hide if empty", isOn: $field.configuration.hideIfEmpty)
                    }
                } header: {
                    CurioMobileSectionHeader("Visibility")
                } footer: {
                    if !field.isPrimaryTitle {
                        Text("When Hide if empty is enabled, empty values are hidden on both the collection page and the document detail page.")
                    }
                }
                .textCase(nil)

                if !field.isPrimaryTitle && !siblingFields.isEmpty {
                    conditionalVisibilitySection(siblingFields: siblingFields)
                }

                Section {
                    Toggle("Add divider", isOn: $field.configuration.addDividerAfter)

                    if col?.groupingMode == .sections {
                        TextField("Section title", text: Binding(
                            get: { field.configuration.sectionTitle ?? "" },
                            set: { field.configuration.sectionTitle = $0.isEmpty ? nil : $0 }
                        ))
                    }
                } header: {
                    CurioMobileSectionHeader("Layout")
                }
                .textCase(nil)

                if !isNew && canDelete {
                    Section {
                        Button(role: .destructive) {
                            fieldDeletionPrompt = CurioDestructiveImpact.fieldDeletionPrompt(
                                field: field,
                                collectionID: field.collectionID,
                                in: store.coreStore
                            ) {
                                store.deleteField(field.id)
                                dismiss()
                            }
                        } label: {
                            Label("Delete Field…", systemImage: "trash")
                        }
                    }
                }
            }
            .curioMobileListEdgeBlur()
            .navigationTitle(isNew ? "New field" : "Edit field")
            .navigationBarTitleDisplayMode(.inline)
            .scrollDismissesKeyboard(.interactively)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        dismiss()
                    } label: {
                        CurioAppleToolbarIcon("xmark")
                    }
                    .accessibilityLabel("Cancel")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    if field.kind.needsFieldsCatalogInfoButton {
                        MobileInfoGuideButton(
                            title: field.kind.displayName,
                            summary: field.kind.tooltipExplanation
                                .replacingOccurrences(of: "Touch ID", with: "Face ID")
                                .replacingOccurrences(of: "macOS Keychain", with: "Keychain")
                                .replacingOccurrences(of: "records", with: "documents")
                                .replacingOccurrences(of: "record", with: "document"),
                            example: field.kind.tooltipExample
                        )
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    let highlightSave = store.isTutorialStepActive(.configureFieldsAndSummary) || store.isTutorialStepActive(.addBarcodeField)
                    Button {
                        store.saveField(field)
                        if (field.kind == .documentReference || field.kind == .documents) && addInverseRelationship {
                            store.createReciprocalInverseFieldIfNeeded(
                                sourceCollectionID: field.collectionID,
                                sourceField: field
                            )
                        }
                        dismiss()
                    } label: {
                        CurioAppleToolbarIcon("checkmark")
                            .curioTutorialTarget(
                                highlightSave,
                                step: store.isTutorialStepActive(.addBarcodeField) ? .addBarcodeField : .configureFieldsAndSummary,
                                id: "mobileEditFieldCheckBtn",
                                shape: .circle,
                                priority: 52,
                                insetPadding: 5.5
                            )
                    }
                    .accessibilityLabel("Save")
                }
            }
            .onAppear {
                let len = ((field.configuration.formulaExpression ?? "") as NSString).length
                formulaSelectedRange = NSRange(location: len, length: 0)
                let visLen = ((field.configuration.conditionalVisibility?.formulaCondition ?? "") as NSString).length
                visibilityFormulaRange = NSRange(location: visLen, length: 0)
            }
            .alert(
                fieldDeletionPrompt?.title ?? "Delete Field?",
                isPresented: Binding(
                    get: { fieldDeletionPrompt != nil },
                    set: { if !$0 { fieldDeletionPrompt = nil } }
                )
            ) {
                Button("Cancel", role: .cancel) { fieldDeletionPrompt = nil }
                if let prompt = fieldDeletionPrompt {
                    Button(prompt.confirmButtonTitle, role: .destructive) {
                        let action = prompt.onConfirm
                        fieldDeletionPrompt = nil
                        action()
                    }
                }
            } message: {
                if let prompt = fieldDeletionPrompt {
                    Text(prompt.message)
                }
            }
        }
        .curioMobileTutorialModalGuide(
            store: store,
            step: store.isTutorialStepActive(.addBarcodeField) ? .addBarcodeField : .configureFieldsAndSummary,
            title: "Save Field",
            instruction: "Tap the glowing ✓ check button in the top-right.",
            checklistItems: store.tutorialStep2ChecklistPills
        )
    }

    @ViewBuilder
    private var groupConfigurationSections: some View {
        let activeItemKind = field.configuration.groupItemKind ?? .text

        Section {
            Picker("Item Type", selection: Binding<FieldKind>(
                get: { field.configuration.groupItemKind ?? .text },
                set: { newKind in
                    field.configuration.groupItemKind = newKind
                    if newKind == .currency && field.configuration.currencyCode == nil {
                        field.configuration.currencyCode = "USD"
                    }
                    if newKind == .documentReference && field.configuration.targetCollectionID == nil {
                        field.configuration.targetCollectionID = store.collections.first(where: { $0.id != field.collectionID })?.id ?? field.collectionID
                    }
                }
            )) {
                ForEach(FieldKind.allowedGroupItemKinds) { kind in
                    Label(kind.displayName, systemImage: kind.symbolName).tag(kind)
                }
            }

            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text("Item Label")
                    .frame(minWidth: 86, alignment: .leading)
                TextField(field.groupSingularItemLabel, text: Binding(
                    get: { field.configuration.groupItemLabel ?? "" },
                    set: { field.configuration.groupItemLabel = $0.trimmingCharacters(in: .whitespaces).isEmpty ? nil : $0 }
                ))
                .multilineTextAlignment(.trailing)
            }

            Picker("Repeat Mode", selection: $field.configuration.groupRepeatMode) {
                ForEach(GroupRepeatMode.allCases) { mode in
                    Text(mode.displayName).tag(mode)
                }
            }

            if field.configuration.groupRepeatMode == .fixedCount {
                Stepper(
                    "Number of Fields: \(field.configuration.groupFixedCount)",
                    value: $field.configuration.groupFixedCount,
                    in: 1...50
                )
            } else {
                LabeledContent("Add Button", value: "+ Add \(field.groupSingularItemLabel)")
            }
        } header: {
            CurioMobileSectionHeader("Group")
        }
        .textCase(nil)

        switch activeItemKind {
        case .currency:
            Section {
                Picker("Currency", selection: Binding(
                    get: { field.configuration.currencyCode ?? "USD" },
                    set: { field.configuration.currencyCode = $0 }
                )) {
                    ForEach(currencyChoices, id: \.self) { code in
                        Text(code).tag(code)
                    }
                }
            } header: {
                CurioMobileSectionHeader("Currency")
            }
            .textCase(nil)

        case .select, .multiSelect:
            Section {
                Picker("List Source", selection: Binding<UUID?>(
                    get: { field.configuration.sharedPicklistID },
                    set: { field.configuration.sharedPicklistID = $0 }
                )) {
                    Text("Custom Options").tag(UUID?.none)
                    ForEach(store.picklists) { list in
                        Text(list.name).tag(UUID?.some(list.id))
                    }
                }

                if field.configuration.sharedPicklistID == nil {
                    ForEach(field.configuration.inlineOptions) { opt in
                        HStack {
                            Circle()
                                .fill(Color(hex: opt.colorHex))
                                .frame(width: 10, height: 10)
                            Text(opt.name)
                            Spacer()
                            Button(role: .destructive) {
                                field.configuration.inlineOptions.removeAll { $0.id == opt.id }
                            } label: {
                                Image(systemName: "minus.circle")
                            }
                            .buttonStyle(.borderless)
                        }
                    }
                    HStack {
                        TextField("New option", text: $newOptionText)
                        Button("Add") {
                            let trimmed = newOptionText.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !trimmed.isEmpty else { return }
                            field.configuration.inlineOptions.append(
                                PicklistOption(name: trimmed, sortOrder: field.configuration.inlineOptions.count)
                            )
                            newOptionText = ""
                        }
                        .disabled(newOptionText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
            } header: {
                CurioMobileSectionHeader("Group Item Options")
            }
            .textCase(nil)

        case .documentReference:
            Section {
                Picker("Target Collection", selection: Binding<UUID?>(
                    get: { field.configuration.targetCollectionID ?? field.collectionID },
                    set: { field.configuration.targetCollectionID = $0 }
                )) {
                    ForEach(store.unlockedCollections) { target in
                        Text(target.name).tag(UUID?.some(target.id))
                    }
                }
            } header: {
                CurioMobileSectionHeader("Target Collection")
            }
            .textCase(nil)

        case .image:
            Section {
                Toggle("Allow Web Image & Logo Search", isOn: $field.configuration.allowWebImageSearch)
            } header: {
                CurioMobileSectionHeader("Web Image Discovery")
            }
            .textCase(nil)

        default:
            EmptyView()
        }
    }

    @ViewBuilder
    private func conditionalVisibilitySection(siblingFields: [FieldDefinition]) -> some View {
        let isEnabled = field.configuration.conditionalVisibility?.isEnabled ?? false
        let currentRule = field.configuration.conditionalVisibility ?? ConditionalVisibilityRule()

        Section {
            Toggle("Show Only When Conditions Match", isOn: Binding(
                get: { isEnabled },
                set: { enabled in
                    var next = field.configuration.conditionalVisibility ?? ConditionalVisibilityRule()
                    next.isEnabled = enabled
                    if enabled && next.clauses.isEmpty,
                       let defaultClause = makeDefaultVisibilityClause(from: siblingFields) {
                        next.clauses = [defaultClause]
                    }
                    field.configuration.conditionalVisibility = next
                }
            ))

            if isEnabled {
                Picker("Condition Mode", selection: Binding(
                    get: { currentRule.mode },
                    set: { mode in
                        var next = currentRule
                        next.mode = mode
                        field.configuration.conditionalVisibility = next
                    }
                )) {
                    ForEach(ConditionalVisibilityMode.allCases) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }
                .pickerStyle(.segmented)

                if currentRule.mode == .rules {
                    if currentRule.clauses.count > 1 {
                        Picker("Match", selection: Binding(
                            get: { currentRule.matchLogic },
                            set: { logic in
                                var next = currentRule
                                next.matchLogic = logic
                                field.configuration.conditionalVisibility = next
                            }
                        )) {
                            ForEach(VisibilityMatchLogic.allCases) { logic in
                                Text(logic.displayName).tag(logic)
                            }
                        }
                    }

                    ForEach(Array(currentRule.clauses.enumerated()), id: \.element.id) { idx, clause in
                        let sourceField = siblingFields.first(where: { $0.id == clause.sourceFieldID }) ?? siblingFields[0]
                        let ops = VisibilityConditionOperator.supportedOperators(for: sourceField.kind)

                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text("Condition #\(idx + 1)")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.secondary)
                                Spacer()
                                Button(role: .destructive) {
                                    var next = currentRule
                                    next.clauses.removeAll { $0.id == clause.id }
                                    field.configuration.conditionalVisibility = next
                                } label: {
                                    Image(systemName: "minus.circle.fill")
                                        .foregroundStyle(.red)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Remove condition #\(idx + 1)")
                            }

                            Picker("Field", selection: Binding<UUID>(
                                get: { sourceField.id },
                                set: { newSourceID in
                                    guard let chosen = siblingFields.first(where: { $0.id == newSourceID }) else { return }
                                    var next = currentRule
                                    guard next.clauses.indices.contains(idx) else { return }
                                    next.clauses[idx].sourceFieldID = chosen.id
                                    let validOps = VisibilityConditionOperator.supportedOperators(for: chosen.kind)
                                    if !validOps.contains(next.clauses[idx].op) {
                                        next.clauses[idx].op = validOps.first ?? .equals
                                    }
                                    if chosen.kind == .select || chosen.kind == .multiSelect {
                                        let opts = store.resolvedOptions(for: chosen)
                                        if !opts.contains(where: { $0.name == next.clauses[idx].comparisonValue }) {
                                            next.clauses[idx].comparisonValue = opts.first?.name ?? ""
                                        }
                                    } else {
                                        next.clauses[idx].comparisonValue = ""
                                    }
                                    field.configuration.conditionalVisibility = next
                                }
                            )) {
                                ForEach(siblingFields) { sib in
                                    Text(sib.name).tag(sib.id)
                                }
                            }

                            Picker("Operator", selection: Binding<VisibilityConditionOperator>(
                                get: { ops.contains(clause.op) ? clause.op : (ops.first ?? .equals) },
                                set: { newOp in
                                    var next = currentRule
                                    guard next.clauses.indices.contains(idx) else { return }
                                    next.clauses[idx].op = newOp
                                    field.configuration.conditionalVisibility = next
                                }
                            )) {
                                ForEach(ops) { op in
                                    Text(op.displayName).tag(op)
                                }
                            }

                            if clause.op.requiresComparisonValue {
                                let isOptionBackedField = sourceField.kind == .select
                                    || sourceField.kind == .multiSelect
                                    || (sourceField.kind == .group && (sourceField.configuration.groupItemKind == .select || sourceField.configuration.groupItemKind == .multiSelect))
                                let sourceOptions = isOptionBackedField ? store.resolvedOptions(for: sourceField) : []

                                if !sourceOptions.isEmpty {
                                    Picker("Option", selection: Binding<String>(
                                        get: {
                                            if sourceOptions.contains(where: { $0.name == clause.comparisonValue }) {
                                                return clause.comparisonValue
                                            }
                                            return sourceOptions.first?.name ?? ""
                                        },
                                        set: { chosenOpt in
                                            var next = currentRule
                                            guard next.clauses.indices.contains(idx) else { return }
                                            next.clauses[idx].comparisonValue = chosenOpt
                                            field.configuration.conditionalVisibility = next
                                        }
                                    )) {
                                        ForEach(sourceOptions) { opt in
                                            Text(opt.name).tag(opt.name)
                                        }
                                    }
                                } else {
                                    let isNumericSource = sourceField.kind == .integer
                                        || sourceField.kind == .decimal
                                        || sourceField.kind == .currency
                                        || sourceField.kind == .rating
                                    TextField("Value", text: Binding<String>(
                                        get: { clause.comparisonValue },
                                        set: { newVal in
                                            var next = currentRule
                                            guard next.clauses.indices.contains(idx) else { return }
                                            next.clauses[idx].comparisonValue = newVal
                                            field.configuration.conditionalVisibility = next
                                        }
                                    ))
                                    .keyboardType(isNumericSource ? .decimalPad : .default)
                                }
                            }
                        }
                        .padding(10)
                        .background(
                            Color(.tertiarySystemGroupedBackground),
                            in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                        )
                    }

                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        var next = currentRule
                        if let newClause = makeDefaultVisibilityClause(from: siblingFields) {
                            next.clauses.append(newClause)
                        }
                        field.configuration.conditionalVisibility = next
                    } label: {
                        Label("Add Condition", systemImage: "plus.circle.fill")
                            .font(.subheadline.weight(.medium))
                    }
                } else {
                    let allCollectionFields = store.fields(for: field.collectionID)
                    let trimmedCond = currentRule.formulaCondition.trimmingCharacters(in: .whitespacesAndNewlines)
                    let condDiag = trimmedCond.isEmpty ? nil : FormulaAndSummaryEngine.validateExpression(
                        currentRule.formulaCondition,
                        collectionFields: allCollectionFields,
                        fieldsByCollection: store.fieldsByCollection
                    )

                    ZStack(alignment: .topLeading) {
                        if currentRule.formulaCondition.isEmpty {
                            Text("{Amount} > 50 AND {Status} == \"Active\"")
                                .font(.system(.subheadline, design: .monospaced))
                                .foregroundStyle(.tertiary)
                                .padding(.top, 8)
                                .padding(.leading, 4)
                                .allowsHitTesting(false)
                        }
                        MobileCursorFormulaTextView(
                            text: Binding(
                                get: { currentRule.formulaCondition },
                                set: { updated in
                                    var next = currentRule
                                    next.formulaCondition = updated
                                    field.configuration.conditionalVisibility = next
                                }
                            ),
                            selectedRange: $visibilityFormulaRange,
                            focusTrigger: $visibilityFormulaFocusTrigger
                        )
                        .frame(minHeight: 64)
                    }

                    if !trimmedCond.isEmpty {
                        if let condDiag {
                            Label(condDiag, systemImage: "exclamationmark.triangle.fill")
                                .font(.caption)
                                .foregroundStyle(.orange)
                        } else {
                            Label("Valid visibility condition", systemImage: "checkmark.circle.fill")
                                .font(.caption.weight(.medium))
                                .foregroundStyle(.green)
                        }
                    }

                    if !formulaVariableTokens.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                ForEach(formulaVariableTokens, id: \.self) { token in
                                    Button("{\(token)}") {
                                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                        insertVisibilityFormulaToken("{\(token)}")
                                    }
                                    .font(.caption.monospaced())
                                    .buttonStyle(.bordered)
                                }
                            }
                        }
                        .curioMobileFluidScroll(axes: .horizontal, edgeFadeLength: 16)
                    }
                }
            }
        } header: {
            CurioMobileSectionHeader("Conditional Visibility")
        }
        .textCase(nil)
    }
}

// MARK: - 4. Shared `Lists` Manager View (Used by both Collection `⋯ → Lists` and `Settings → Lists`)

public struct MobileListsManagerView: View {
    @Bindable var store: MobileWorkspaceStore
    public var showsDoneButton: Bool = false

    @Environment(\.dismiss) private var dismiss
    @State private var editingList: PicklistDefinition?
    @State private var listDeletionPrompt: CurioConfirmationAlertPrompt?

    public init(store: MobileWorkspaceStore, showsDoneButton: Bool = false) {
        self.store = store
        self.showsDoneButton = showsDoneButton
    }

    public var body: some View {
        List {
            if store.picklists.isEmpty {
                Section {
                    Text("No shared lists yet.")
                        .foregroundStyle(.secondary)
                }
            } else {
                Section {
                    ForEach(store.picklists) { list in
                        NavigationLink {
                            MobileEditPicklistPage(store: store, picklist: list, isNew: false)
                        } label: {
                            HStack {
                                Text(list.name)
                                Spacer()
                                Text("\(list.options.count)")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            Button(role: .destructive) {
                                listDeletionPrompt = CurioDestructiveImpact.picklistDeletionPrompt(
                                    picklist: list,
                                    in: store.coreStore
                                ) {
                                    store.deletePicklist(list.id)
                                }
                            } label: {
                                Label("Delete", systemImage: "trash")
                            }
                        }
                    }
                }
            }

            Section {
                Button {
                    editingList = PicklistDefinition(name: "New List", options: [])
                } label: {
                    Label("New List", systemImage: "plus")
                }
            }
        }
        .listStyle(.insetGrouped)
        .curioMobileListEdgeBlur()
        .navigationTitle("Lists")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                MobileInfoGuideButton(
                    title: "Lists",
                    summary: "Create reusable option lists that can be shared across Single-Select and Multi-Select fields in multiple collections."
                )
            }
            if showsDoneButton {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        dismiss()
                    } label: {
                        CurioAppleToolbarIcon("xmark")
                    }
                    .accessibilityLabel("Close")
                }
            }
        }
        .sheet(item: $editingList) { draft in
            NavigationStack {
                MobileEditPicklistPage(store: store, picklist: draft, isNew: true)
            }
        }
        .alert(
            listDeletionPrompt?.title ?? "Delete Shared List?",
            isPresented: Binding(
                get: { listDeletionPrompt != nil },
                set: { if !$0 { listDeletionPrompt = nil } }
            )
        ) {
            Button("Cancel", role: .cancel) { listDeletionPrompt = nil }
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

struct MobileEditPicklistPage: View {
    @Bindable var store: MobileWorkspaceStore
    @State var picklist: PicklistDefinition
    let isNew: Bool
    @Environment(\.dismiss) private var dismiss

    @State private var newOptionName: String = ""
    @State private var selectedColorHex: String = "#007AFF"
    @State private var listDeletionPrompt: CurioConfirmationAlertPrompt?

    private let colorChoices = [
        "#007AFF", "#5856D6", "#AF52DE", "#FF2D55",
        "#FF9500", "#34C759", "#00C7BE", "#8E8E93"
    ]

    var body: some View {
        Form {
            Section {
                TextField("List Name", text: $picklist.name)
            }

            Section {
                ForEach(picklist.options.sorted(by: { $0.sortOrder < $1.sortOrder })) { opt in
                    HStack(spacing: 10) {
                        Circle()
                            .fill(Color(hex: opt.colorHex))
                            .frame(width: 12, height: 12)
                        Text(opt.name)
                        Spacer()
                        Button(role: .destructive) {
                            picklist.options.removeAll { $0.id == opt.id }
                        } label: {
                            Image(systemName: "minus.circle")
                        }
                        .buttonStyle(.borderless)
                    }
                }

                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        TextField("Add item", text: $newOptionName)
                        Button("Add") {
                            let trimmed = newOptionName.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !trimmed.isEmpty else { return }
                            picklist.options.append(
                                PicklistOption(
                                    name: trimmed,
                                    colorHex: selectedColorHex,
                                    sortOrder: picklist.options.count
                                )
                            )
                            newOptionName = ""
                        }
                        .disabled(newOptionName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            ForEach(colorChoices, id: \.self) { hex in
                                Button {
                                    selectedColorHex = hex
                                } label: {
                                    Circle()
                                        .fill(Color(hex: hex))
                                        .frame(width: 24, height: 24)
                                        .overlay(
                                            Circle().strokeBorder(
                                                selectedColorHex == hex ? Color.primary : .clear,
                                                lineWidth: 2
                                            )
                                        )
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Color \(CurioColorAccessibility.colorName(forHex: hex))")
                                .accessibilityAddTraits(selectedColorHex.caseInsensitiveCompare(hex) == .orderedSame ? .isSelected : [])
                            }
                        }
                    }
                    .curioMobileFluidScroll(axes: .horizontal, edgeFadeLength: 16)
                }
            } header: {
                CurioMobileSectionHeader("Items")
            }
            .textCase(nil)

            if !isNew {
                Section {
                    Button(role: .destructive) {
                        listDeletionPrompt = CurioDestructiveImpact.picklistDeletionPrompt(
                            picklist: picklist,
                            in: store.coreStore
                        ) {
                            store.deletePicklist(picklist.id)
                            dismiss()
                        }
                    } label: {
                        Label("Delete List…", systemImage: "trash")
                    }
                }
            }
        }
        .curioMobileListEdgeBlur()
        .alert(
            listDeletionPrompt?.title ?? "Delete Shared List?",
            isPresented: Binding(
                get: { listDeletionPrompt != nil },
                set: { if !$0 { listDeletionPrompt = nil } }
            )
        ) {
            Button("Cancel", role: .cancel) { listDeletionPrompt = nil }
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
        .navigationTitle(isNew ? "New List" : picklist.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if isNew {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        dismiss()
                    } label: {
                        CurioAppleToolbarIcon("xmark")
                    }
                    .accessibilityLabel("Cancel")
                }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button {
                    store.savePicklist(picklist)
                    dismiss()
                } label: {
                    CurioAppleToolbarIcon("checkmark")
                }
                .accessibilityLabel("Save")
            }
        }
    }
}

// MARK: - 5. Collection `Summary` Configuration Sheet (1:1 Mac Verbiage)

public struct MobileSummaryConfigSheet: View {
    @Bindable var store: MobileWorkspaceStore
    public let collectionID: UUID
    @Environment(\.dismiss) private var dismiss

    @State private var draftCollection: CollectionSchema?
    @State private var newFieldID: UUID?
    @State private var newFunction: SummaryFunction = .sum
    @State private var newCustomLabel: String = ""

    public init(store: MobileWorkspaceStore, collectionID: UUID) {
        self.store = store
        self.collectionID = collectionID
    }

    public var body: some View {
        let fields = store.fields(for: collectionID).filter { $0.kind != .image && $0.kind != .secret }

        return NavigationStack {
            Group {
                if var col = draftCollection {
                    Form {
                        Section {
                            Toggle("Show Summary", isOn: Binding(
                                get: { col.showSummaryRibbon },
                                set: { col.showSummaryRibbon = $0; draftCollection = col }
                            ))
                            Toggle("Include Document Count", isOn: Binding(
                                get: { col.showItemCountInSummary },
                                set: { col.showItemCountInSummary = $0; draftCollection = col }
                            ))
                            Toggle("Pin to Bottom", isOn: Binding(
                                get: { col.summaryPinnedToBottom },
                                set: { col.summaryPinnedToBottom = $0; draftCollection = col }
                            ))
                        }

                        if !col.summaryEntries.isEmpty {
                            Section {
                                ForEach(col.summaryEntries) { entry in
                                    let fName = fields.first(where: { $0.id == entry.fieldID })?.name ?? "Documents"
                                    HStack {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(entry.title.isEmpty ? fName : entry.title)
                                                .font(.body)
                                            Text("\(fName) • \(entry.function.displayName)")
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                        }
                                        Spacer()
                                        Button(role: .destructive) {
                                            col.summaryEntries.removeAll { $0.id == entry.id }
                                            draftCollection = col
                                        } label: {
                                            Image(systemName: "minus.circle")
                                        }
                                        .buttonStyle(.borderless)
                                    }
                                }
                            } header: {
                                CurioMobileSectionHeader("Summary Metrics")
                            }
                            .textCase(nil)
                        }

                        if !fields.isEmpty {
                            Section {
                                Picker("Field", selection: Binding<UUID?>(
                                    get: { newFieldID ?? fields.first?.id },
                                    set: { newFieldID = $0 }
                                )) {
                                    ForEach(fields) { f in
                                        Text(f.name).tag(UUID?.some(f.id))
                                    }
                                }

                                Picker("Function", selection: $newFunction) {
                                    ForEach(SummaryFunction.allCases) { fn in
                                        Text(fn.displayName).tag(fn)
                                    }
                                }

                                TextField("Custom label (optional)", text: $newCustomLabel)

                                Button("Add Metric") {
                                    guard let fid = newFieldID ?? fields.first?.id else { return }
                                    let entry = CollectionSummaryEntry(
                                        title: newCustomLabel.trimmingCharacters(in: .whitespacesAndNewlines),
                                        fieldID: fid,
                                        function: newFunction
                                    )
                                    col.summaryEntries.append(entry)
                                    col.showSummaryRibbon = true
                                    draftCollection = col
                                    newCustomLabel = ""
                                    if store.isTutorialStepActive(.configureFieldsAndSummary) {
                                        store.updateCollection(col)
                                        dismiss()
                                    }
                                }
                                .curioTutorialTarget(
                                    store.isTutorialStepActive(.configureFieldsAndSummary),
                                    step: .configureFieldsAndSummary,
                                    id: "mobileAddSummaryMetricBtn",
                                    shape: .roundedRect(10),
                                    priority: 52,
                                    insetPadding: 4
                                )
                            } header: {
                                CurioMobileSectionHeader("Add Summary Metric")
                            }
                            .textCase(nil)
                        }
                    }
                } else {
                    ContentUnavailableView("Collection Unavailable", systemImage: "folder")
                }
            }
            .curioMobileListEdgeBlur()
            .navigationTitle("Summary")
            .navigationBarTitleDisplayMode(.inline)
            .scrollDismissesKeyboard(.interactively)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        dismiss()
                    } label: {
                        CurioAppleToolbarIcon("xmark")
                    }
                    .accessibilityLabel("Cancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        if let col = draftCollection {
                            store.updateCollection(col)
                        }
                        dismiss()
                    } label: {
                        CurioAppleToolbarIcon("checkmark")
                    }
                    .accessibilityLabel("Save")
                }
            }
            .onAppear {
                draftCollection = store.collections.first(where: { $0.id == collectionID })
                if store.isTutorialStepActive(.configureFieldsAndSummary) {
                    newFieldID = fields.first(where: { $0.kind == .currency || $0.kind == .decimal })?.id ?? fields.first?.id
                    newFunction = .sum
                    if newCustomLabel.isEmpty {
                        newCustomLabel = SneakerTutorialSpec.summaryTotalTitle
                    }
                } else {
                    newFieldID = fields.first?.id
                }
            }
        }
        .curioMobileTutorialModalGuide(
            store: store,
            step: .configureFieldsAndSummary,
            title: "Add Total Value Summary",
            instruction: "Tap the glowing Add Metric button.",
            checklistItems: store.tutorialStep2ChecklistPills
        )
    }
}

// MARK: - Mobile Collection Map Section, Menu & Sheet Host Helpers

struct MobileCollectionMapMenuContent: View {
    @Bindable var store: MobileWorkspaceStore
    let collection: CollectionSchema
    @Binding var showFullMapSheet: Bool

    var body: some View {
        let colFields = store.fields(for: collection.id)
        let addrFields = colFields.filter { $0.kind == .address }
        if !addrFields.isEmpty {
            let currentSize = CurioCollectionMapResolver.primaryCollectionMapField(in: colFields)?.configuration.collectionMapDisplay ?? .none
            Menu {
                Section("Map Size") {
                    Picker(
                        "Map Size",
                        selection: Binding<AddressMapDisplaySize>(
                            get: { currentSize },
                            set: { sz in
                                MobileCollectionMapActions.setCollectionMapDisplay(sz, for: collection, in: store)
                            }
                        )
                    ) {
                        ForEach(AddressMapDisplaySize.allCases) { sz in
                            Label(sz.displayName, systemImage: sz.symbolName).tag(sz)
                        }
                    }
                }
                Section {
                    Button {
                        showFullMapSheet = true
                    } label: {
                        Label("Show Full Map…", systemImage: "arrow.up.left.and.arrow.down.right")
                    }
                }
            } label: {
                Label("Collection Map", systemImage: "map")
            }
        }
    }
}

struct MobileCollectionMapCardHostView: View {
    @Bindable var store: MobileWorkspaceStore
    let collection: CollectionSchema
    let documents: [DocumentRecord]
    let isSplitViewContentColumn: Bool
    @Binding var showFullMapSheet: Bool

    var body: some View {
        let colFields = store.fields(for: collection.id)
        if let mapField = CurioCollectionMapResolver.primaryCollectionMapField(in: colFields) {
            let entries = CurioCollectionMapResolver.collectPinEntries(documents: documents, fields: colFields)
            CurioCollectionMultiPinMapCardView(
                collectionName: collection.name,
                accentHex: collection.accentHex,
                entries: entries,
                mapDisplaySize: mapField.configuration.collectionMapDisplay,
                selectedDocumentID: store.selectedDocumentID,
                onSelectDocument: { docID in
                    MobileCollectionMapActions.openDocument(docID, isSplitView: isSplitViewContentColumn, in: store)
                },
                onChangeMapDisplaySize: { nextSize in
                    MobileCollectionMapActions.setCollectionMapDisplay(nextSize, for: collection, in: store)
                },
                onOpenFullMap: {
                    showFullMapSheet = true
                },
                onPersistResolvedCoordinates: { docID, fieldID, lat, lon in
                    MobileCollectionMapActions.persistCoordinates(docID: docID, fieldID: fieldID, lat: lat, lon: lon, in: store)
                }
            )
        }
    }
}

struct MobileCollectionFullMapSheetHost: View {
    @Bindable var store: MobileWorkspaceStore
    let collection: CollectionSchema
    let isSplitViewContentColumn: Bool

    var body: some View {
        let colFields = store.fields(for: collection.id)
        let entries = CurioCollectionMapResolver.collectPinEntries(
            documents: store.documents(in: collection.id),
            fields: colFields
        )
        CurioCollectionFullMapSheet(
            collectionName: collection.name,
            accentHex: collection.accentHex,
            entries: entries,
            onSelectDocument: { docID in
                MobileCollectionMapActions.openDocument(docID, isSplitView: isSplitViewContentColumn, in: store)
            },
            onPersistResolvedCoordinates: { docID, fieldID, lat, lon in
                MobileCollectionMapActions.persistCoordinates(docID: docID, fieldID: fieldID, lat: lat, lon: lon, in: store)
            }
        )
    }
}

@MainActor
enum MobileCollectionMapActions {
    static func setCollectionMapDisplay(
        _ size: AddressMapDisplaySize,
        for collection: CollectionSchema,
        in store: MobileWorkspaceStore
    ) {
        let colFields = store.fields(for: collection.id)
        let addrFields = colFields.filter { $0.kind == .address }
        guard !addrFields.isEmpty else { return }
        if size == .none {
            for var f in addrFields where f.configuration.collectionMapDisplay != .none {
                f.configuration.collectionMapDisplay = .none
                store.saveField(f)
            }
        } else {
            var target = CurioCollectionMapResolver.primaryCollectionMapField(in: colFields) ?? addrFields[0]
            target.configuration.collectionMapDisplay = size
            store.saveField(target)
        }
    }

    static func openDocument(_ docID: UUID, isSplitView: Bool, in store: MobileWorkspaceStore) {
        if isSplitView {
            store.selectedDocumentID = docID
        } else {
            store.collectionsNavPath.append(.document(docID))
        }
    }

    static func persistCoordinates(
        docID: UUID,
        fieldID: UUID,
        lat: Double,
        lon: Double,
        in store: MobileWorkspaceStore
    ) {
        guard let doc = store.documentsByID[docID] else { return }
        var addr = AddressFieldValue.from(doc.values[fieldID])
        guard !addr.hasValidCoordinates, !addr.isEmpty else { return }
        addr.latitude = lat
        addr.longitude = lon
        store.updateDocumentField(docID, fieldID: fieldID, value: .address(addr))
    }
}

