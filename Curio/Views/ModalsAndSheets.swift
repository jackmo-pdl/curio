import AppIntents
import AppKit
import CoreImage.CIFilterBuiltins
import CryptoKit
import CurioCore
import SwiftUI
import UniformTypeIdentifiers

// MARK: - 1. `New collection` / `Edit collection` Sheet (`media_...9b09bdaf.jpg`)

public struct NewCollectionSheet: View {
    @Bindable var store: WorkspaceStore
    public var editingCollection: CollectionSchema?

    @Environment(\.dismiss) private var dismiss
    @State private var step: Step
    @State private var selectedBlueprint: CollectionTemplateBlueprint?
    @State private var name: String
    @State private var iconName: String
    @State private var showsIcon: Bool
    @State private var accentHex: String
    @State private var parentID: UUID?
    @State private var isLocked: Bool
    @State private var localOnly: Bool
    @State private var autoFillEnabled: Bool
    @State private var catalogCategory: CatalogCategory
    @State private var customEndpoint: String
    @State private var groupingMode: CollectionGroupingMode
    @State private var shortcutsPolicy: CollectionShortcutsPolicy
    @State private var itemSingularName: String
    @State private var itemPluralName: String

    private enum Step {
        case templateGrid
        case form
    }

    public init(store: WorkspaceStore, editingCollection: CollectionSchema? = nil) {
        self.store = store
        self.editingCollection = editingCollection
        if let col = editingCollection {
            _step = State(initialValue: .form)
            _selectedBlueprint = State(initialValue: nil)
            _name = State(initialValue: col.name)
            _iconName = State(initialValue: col.iconName)
            _showsIcon = State(initialValue: col.showsIcon)
            _accentHex = State(initialValue: col.accentHex)
            _parentID = State(initialValue: col.parentID)
            _isLocked = State(initialValue: col.isLocked)
            _localOnly = State(initialValue: col.localOnly)
            _autoFillEnabled = State(initialValue: col.autoFillEnabled)
            _catalogCategory = State(initialValue: col.catalogCategory)
            _customEndpoint = State(initialValue: col.customCatalogConfig?.endpointTemplate ?? "")
            _groupingMode = State(initialValue: col.groupingMode)
            _shortcutsPolicy = State(initialValue: col.shortcutsPolicy)
            _itemSingularName = State(initialValue: col.itemSingularName ?? "")
            _itemPluralName = State(initialValue: col.itemPluralName ?? "")
        } else {
            _step = State(initialValue: .templateGrid)
            _selectedBlueprint = State(initialValue: nil)
            _name = State(initialValue: "")
            _iconName = State(initialValue: "folder")
            _showsIcon = State(initialValue: true)
            _accentHex = State(initialValue: "#007AFF")
            _parentID = State(initialValue: store.newCollectionDefaultParentID)
            _isLocked = State(initialValue: false)
            _localOnly = State(initialValue: false)
            _autoFillEnabled = State(initialValue: false)
            _catalogCategory = State(initialValue: .books)
            _customEndpoint = State(initialValue: "")
            _groupingMode = State(initialValue: .dividers)
            _shortcutsPolicy = State(initialValue: .allowed)
            _itemSingularName = State(initialValue: "")
            _itemPluralName = State(initialValue: "")
        }
    }

    public var body: some View {
        Group {
            switch step {
            case .templateGrid:
                templatePickerStep
            case .form:
                collectionFormStep
            }
        }
        .frame(width: 472, height: step == .templateGrid ? 570 : 550)
    }

    // MARK: Step 1 — Template Picker Grid

    private var templatePickerStep: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                // Custom + Import CSV top cards
                    HStack(spacing: 12) {
                        Button {
                            selectedBlueprint = nil
                            name = ""
                            iconName = "folder"
                            accentHex = "#007AFF"
                            autoFillEnabled = false
                            itemSingularName = ""
                            itemPluralName = ""
                            withAnimation(CurioMotion.fluidSpring) {
                                step = .form
                            }
                        } label: {
                            VStack(alignment: .leading, spacing: 8) {
                                Image(systemName: "plus.rectangle.on.folder")
                                    .font(.system(size: 20, weight: .medium))
                                    .foregroundStyle(Color.accentColor)
                                Text("Custom")
                                    .font(.system(size: 14, weight: .semibold))
                                Text("Start from scratch and customize your own fields.")
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(2)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(14)
                            .curioGroupedCard(cornerRadius: 12)
                        }
                        .buttonStyle(.plain)

                        Button {
                            dismiss()
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                                store.requestCSVImportDialog = true
                            }
                        } label: {
                            VStack(alignment: .leading, spacing: 8) {
                                Image(systemName: "square.and.arrow.down")
                                    .font(.system(size: 20, weight: .medium))
                                    .foregroundStyle(Color.green)
                                Text("Import CSV")
                                    .font(.system(size: 14, weight: .semibold))
                                Text("Create a collection automatically from a CSV spreadsheet.")
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(2)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(14)
                            .curioGroupedCard(cornerRadius: 12)
                        }
                        .buttonStyle(.plain)
                    }

                    CurioSectionHeader("Templates")
                        .padding(.top, 4)

                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                        ForEach(BuiltInTemplates.all) { tpl in
                            Button {
                                selectedBlueprint = tpl
                                name = tpl.name
                                iconName = tpl.iconName
                                accentHex = tpl.accentHex
                                autoFillEnabled = tpl.autoFillEnabled
                                catalogCategory = tpl.catalogCategory
                                itemSingularName = ""
                                itemPluralName = ""
                                withAnimation(CurioMotion.fluidSpring) {
                                    step = .form
                                }
                            } label: {
                                VStack(alignment: .leading, spacing: 7) {
                                    Image(systemName: tpl.iconName)
                                        .font(.system(size: 19, weight: .medium))
                                        .foregroundStyle(Color(hex: tpl.accentHex))
                                    Text(tpl.name)
                                        .font(.system(size: 13.5, weight: .semibold))
                                        .foregroundStyle(.primary)
                                    Text(tpl.subtitle)
                                        .font(.system(size: 11.5))
                                        .foregroundStyle(.secondary)
                                        .lineLimit(2)
                                        .multilineTextAlignment(.leading)
                                }
                                .frame(maxWidth: .infinity, minHeight: 88, alignment: .topLeading)
                                .padding(13)
                                .curioGroupedCard(cornerRadius: 12)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(.horizontal, 18)
                .padding(.top, 4)
                .padding(.bottom, 22)
        }
        .curioFluidScroll {
            ZStack {
                HStack {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 12, weight: .semibold))
                            .frame(width: 22, height: 22)
                    }
                    .curioGlassButton(shape: .circle)
                    .accessibilityLabel("Close")
                    Spacer()
                }
                Text("New collection")
                    .font(.system(size: 14, weight: .semibold))
            }
            .padding(.horizontal, 20)
            .frame(height: 54)
        }
    }

    // MARK: Step 2 — `New collection` / `Edit collection` Form (`media_...9b09bdaf.jpg`)

    private var collectionFormStep: some View {
        let isEditing = editingCollection != nil
        let isCustomNew = !isEditing && selectedBlueprint == nil

        return ScrollView {
            VStack(alignment: .leading, spacing: CurioFormMetrics.cardSpacing) {
                    // Name & Smart Item Unit Card
                    let previewName = name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        ? (selectedBlueprint?.name ?? "Untitled Collection")
                        : name
                    let inferredUnit = CollectionUnitInflector.inferUnit(
                        collectionName: previewName,
                        catalogCategory: autoFillEnabled ? catalogCategory : nil
                    )

                    CurioFormCard {
                        CurioFormTextInputRow("Name", text: $name)
                        CurioFormDivider()
                        CurioFormTextInputRow(
                            inferredUnit.singular,
                            text: $itemSingularName,
                            trailingCaption: "Singular unit (auto)"
                        )
                        CurioFormDivider()
                        CurioFormTextInputRow(
                            inferredUnit.plural,
                            text: $itemPluralName,
                            trailingCaption: "Plural unit (auto)"
                        )
                    }

                    // Icon & Circular Color Swatches Card (`media_...9b09bdaf.jpg`)
                    CurioFormCard {
                        CurioFormControlRow("Icon", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                            Menu {
                                Button {
                                    showsIcon = false
                                } label: {
                                    HStack {
                                        Label("None (No Icon)", systemImage: "eye.slash")
                                        if !showsIcon {
                                            Image(systemName: "checkmark")
                                        }
                                    }
                                }
                                Divider()
                                ForEach(CurioColorPalette.collectionIcons, id: \.self) { sym in
                                    Button {
                                        iconName = sym
                                        showsIcon = true
                                    } label: {
                                        HStack {
                                            Label(CurioColorPalette.iconLabel(for: sym), systemImage: sym)
                                            if showsIcon && iconName == sym {
                                                Image(systemName: "checkmark")
                                            }
                                        }
                                    }
                                }
                            } label: {
                                if showsIcon {
                                    Image(systemName: iconName)
                                        .font(.system(size: 17, weight: .medium))
                                        .foregroundStyle(Color(hex: accentHex))
                                        .frame(width: 28, height: 24, alignment: .trailing)
                                } else {
                                    Text("None")
                                        .font(.system(size: 13, weight: .regular))
                                        .foregroundStyle(.secondary)
                                        .frame(height: 24, alignment: .trailing)
                                }
                            }
                            .menuStyle(.borderlessButton)
                            .menuIndicator(.hidden)
                            .fixedSize()
                        }

                        CurioFormDivider()

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 12) {
                                ForEach(CurioColorPalette.collectionSwatches, id: \.hex) { swatch in
                                    let selected = accentHex.caseInsensitiveCompare(swatch.hex) == .orderedSame
                                    Button {
                                        accentHex = swatch.hex
                                    } label: {
                                        ZStack {
                                            Circle()
                                                .fill(Color(hex: swatch.hex))
                                                .frame(width: 28, height: 28)
                                            if selected {
                                                Image(systemName: "checkmark")
                                                    .font(.system(size: 12, weight: .bold))
                                                    .foregroundStyle(.white)
                                            }
                                        }
                                    }
                                    .buttonStyle(.plain)
                                    .help(swatch.name)
                                }
                            }
                            .padding(.vertical, 2)
                        }
                        .curioFluidScroll(axes: .horizontal, edgeBlurLength: 16)
                        .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                        .padding(.vertical, 11)
                    }

                    // Location (`Root >` or Parent Sub-collection)
                    CurioFormCard {
                        CurioFormControlRow("Location") {
                            Picker("", selection: $parentID) {
                                Text("Root").tag(UUID?.none)
                                ForEach(store.userCollections.filter { cand in
                                    guard cand.id != editingCollection?.id else { return false }
                                    if let eid = editingCollection?.id {
                                        return !store.isDescendantContainer(cand.id, of: eid)
                                    }
                                    return true
                                }) { candidate in
                                    Text(candidate.name).tag(UUID?.some(candidate.id))
                                }
                            }
                            .labelsHidden()
                            .pickerStyle(.menu)
                            .fixedSize()
                        }
                    }

                    // Protect with Touch ID / Password, Device-Only Isolation & Shortcuts Privacy
                    CurioFormCard {
                        CurioFormToggleRow("Protect with password / Touch ID", isOn: $isLocked)
                        CurioFormDivider()
                        CurioFormToggleRow("Keep on this device only", isOn: $localOnly)
                        CurioFormDivider()
                        CurioFormControlRow("Shortcuts Access") {
                            Picker("", selection: $shortcutsPolicy) {
                                Text("Allowed").tag(CollectionShortcutsPolicy.allowed)
                                Text("Require Touch ID").tag(CollectionShortcutsPolicy.requireBiometrics)
                                Text("Hidden from Shortcuts").tag(CollectionShortcutsPolicy.disabled)
                            }
                            .labelsHidden()
                            .pickerStyle(.menu)
                            .fixedSize()
                        }
                        if let col = editingCollection {
                            CurioFormDivider()
                            CurioFormControlRow("Shortcuts Blind Alias", secondaryLabelStyle: true, trailingInset: CurioFormMetrics.rowTrailingPadding) {
                                Button {
                                    NSPasteboard.general.clearContents()
                                    NSPasteboard.general.setString(col.shortcutsAliasCode, forType: .string)
                                    store.alertBannerMessage = "Copied Shortcuts alias \(col.shortcutsAliasCode)."
                                } label: {
                                    HStack(spacing: 5) {
                                        Text(col.shortcutsAliasCode)
                                            .font(.system(size: 12, weight: .medium, design: .monospaced))
                                        Image(systemName: "doc.on.doc")
                                            .font(.system(size: 10.5))
                                    }
                                    .foregroundStyle(.secondary)
                                }
                                .buttonStyle(.plain)
                                .help("Copy opaque iCloud Shortcuts alias")
                            }
                        }
                    }

                    // Auto Fill Online Catalog
                    CurioFormCard {
                        CurioFormToggleRow("Auto fill from online catalog", isOn: $autoFillEnabled)

                        if autoFillEnabled {
                            CurioFormDivider()
                            CurioFormControlRow("Catalog source", secondaryLabelStyle: true) {
                                Picker("", selection: $catalogCategory) {
                                    ForEach(CatalogCategory.allCases) { cat in
                                        Text(cat.displayName).tag(cat)
                                    }
                                }
                                .labelsHidden()
                                .fixedSize()
                            }

                            if catalogCategory == .customREST {
                                CurioFormDivider()
                                CurioFormTextInputRow(
                                    "https://api.example.com/search?q={{query}}",
                                    text: $customEndpoint,
                                    monospaced: true
                                )
                            }
                        }
                    }

                    // Grouping (`Sections` vs `Dividers` — `media_...9b09bdaf.jpg`)
                    VStack(alignment: .leading, spacing: 6) {
                        CurioSectionHeader("Grouping")

                        CurioFormCard {
                            ForEach([CollectionGroupingMode.sections, CollectionGroupingMode.dividers]) { mode in
                                CurioFormCheckmarkRow(
                                    mode.displayName,
                                    subtitle: mode.subtitle,
                                    iconName: mode == .sections ? "rectangle.grid.1x2" : "arrow.up.and.down.and.sparkles",
                                    isSelected: groupingMode == mode
                                ) {
                                    groupingMode = mode
                                }

                                if mode == .sections {
                                    CurioFormDivider(leadingInset: 48)
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, CurioFormMetrics.sheetHorizontalPadding)
                .padding(.top, 4)
                .padding(.bottom, 22)
        }
        .curioFluidScroll {
            ZStack {
                HStack {
                    if isEditing {
                        Button("Cancel") {
                            dismiss()
                        }
                        .curioGlassButton()
                    } else {
                        Button {
                            withAnimation(CurioMotion.fluidSpring) {
                                step = .templateGrid
                            }
                        } label: {
                            Image(systemName: "chevron.left")
                                .font(.system(size: 13, weight: .semibold))
                                .frame(width: 22, height: 22)
                        }
                        .curioGlassButton(shape: .circle)
                        .accessibilityLabel("Back to Templates")
                    }

                    Spacer()

                    Button(isCustomNew ? "Next" : "Save") {
                        commitCollectionForm(openFieldsAfter: isCustomNew)
                    }
                    .curioGlassButton(prominent: true)
                }

                Text(isEditing ? "Edit collection" : "New collection")
                    .font(.system(size: 14, weight: .semibold))
            }
            .padding(.horizontal, 20)
            .frame(height: 54)
        }
    }

    private func commitCollectionForm(openFieldsAfter: Bool) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalName = trimmed.isEmpty ? (selectedBlueprint?.name ?? "Untitled Collection") : trimmed

        let cleanedSingular = itemSingularName.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanedPlural = itemPluralName.trimmingCharacters(in: .whitespacesAndNewlines)

        if var existing = editingCollection {
            existing.name = finalName
            existing.iconName = iconName
            existing.showsIcon = showsIcon
            existing.accentHex = accentHex
            existing.parentID = parentID
            existing.isLocked = isLocked
            existing.localOnly = localOnly
            existing.autoFillEnabled = autoFillEnabled
            existing.catalogCategory = catalogCategory
            existing.groupingMode = groupingMode
            existing.shortcutsPolicy = shortcutsPolicy
            existing.itemSingularName = cleanedSingular.isEmpty ? nil : cleanedSingular
            existing.itemPluralName = cleanedPlural.isEmpty ? nil : cleanedPlural
            if catalogCategory == .customREST {
                var cfg = existing.customCatalogConfig ?? CustomRESTCatalogConfig()
                cfg.endpointTemplate = customEndpoint
                existing.customCatalogConfig = cfg
            }
            store.updateCollection(existing)
            dismiss()
            return
        }

        if let blueprint = selectedBlueprint {
            _ = store.createCollectionFromTemplate(
                blueprint,
                customName: finalName,
                iconName: iconName,
                showsIcon: showsIcon,
                accentHex: accentHex,
                parentID: parentID,
                isLocked: isLocked,
                localOnly: localOnly,
                groupingMode: groupingMode,
                shortcutsPolicy: shortcutsPolicy,
                itemSingularName: cleanedSingular.isEmpty ? nil : cleanedSingular,
                itemPluralName: cleanedPlural.isEmpty ? nil : cleanedPlural
            )
            dismiss()
        } else {
            _ = store.createBlankCollection(
                name: finalName,
                iconName: iconName,
                showsIcon: showsIcon,
                accentHex: accentHex,
                parentID: parentID,
                isLocked: isLocked,
                localOnly: localOnly,
                autoFillEnabled: autoFillEnabled,
                catalogCategory: catalogCategory,
                groupingMode: groupingMode,
                shortcutsPolicy: shortcutsPolicy,
                itemSingularName: cleanedSingular.isEmpty ? nil : cleanedSingular,
                itemPluralName: cleanedPlural.isEmpty ? nil : cleanedPlural
            )
            dismiss()
            if openFieldsAfter {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                    store.openFieldsInEditMode = true
                    store.showSchemaDesignerSheet = true
                }
            }
        }
    }
}

// MARK: - 1B. `Customize Sidebar` Sheet

public struct SidebarCustomizeSheet: View {
    @Bindable var store: WorkspaceStore
    @Environment(\.dismiss) private var dismiss

    public init(store: WorkspaceStore) {
        self.store = store
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: CurioFormMetrics.cardSpacing) {
                // 1. Visual Style (`Cards` vs `Classic`)
                VStack(alignment: .leading, spacing: 6) {
                    CurioSectionHeader("Sidebar Layout")

                    CurioFormCard {
                        ForEach(Array(SidebarVisualStyle.allCases.enumerated()), id: \.element.id) { idx, style in
                            CurioFormCheckmarkRow(
                                style.displayName,
                                subtitle: style.subtitle,
                                iconName: style == .cards ? "rectangle.grid.1x2.fill" : "sidebar.left",
                                isSelected: store.sidebarSettings.visualStyle == style
                            ) {
                                store.sidebarSettings.visualStyle = style
                            }
                            if idx < SidebarVisualStyle.allCases.count - 1 {
                                CurioFormDivider(leadingInset: 48)
                            }
                        }
                    }
                }

                // 2. Icon Display Mode
                VStack(alignment: .leading, spacing: 6) {
                    CurioSectionHeader(
                        "Sidebar Icons",
                        subtitle: "Individual Collections can also hide their icon via Edit or right-click."
                    )

                    CurioFormCard {
                        ForEach(Array(SidebarIconMode.allCases.enumerated()), id: \.element.id) { idx, mode in
                            let sym: String = {
                                switch mode {
                                case .containersOnly: return "folder.badge.gearshape"
                                case .allIcons: return "sparkles.square.filled.on.square"
                                case .minimalDots: return "circle.fill"
                                case .none: return "text.alignleft"
                                }
                            }()
                            CurioFormCheckmarkRow(
                                mode.displayName,
                                subtitle: mode.subtitle,
                                iconName: sym,
                                isSelected: store.sidebarSettings.iconMode == mode
                            ) {
                                store.sidebarSettings.iconMode = mode
                            }
                            if idx < SidebarIconMode.allCases.count - 1 {
                                CurioFormDivider(leadingInset: 48)
                            }
                        }
                    }
                }

                // 3. Sections Visibility & Order (`Pinned`, `Collections`)
                VStack(alignment: .leading, spacing: 6) {
                    CurioSectionHeader("Sections & Order")

                    CurioFormCard {
                        let sections = store.sidebarSettings.sections
                        let visibleCount = sections.filter(\.isVisible).count
                        ForEach(Array(sections.enumerated()), id: \.element.id) { idx, pref in
                            HStack(spacing: 10) {
                                Image(systemName: pref.kind.symbolName)
                                    .font(.system(size: 13.5, weight: .medium))
                                    .foregroundStyle(Color.accentColor)
                                    .frame(width: 20)

                                Text(pref.kind.displayName)
                                    .font(.system(size: 13.5, weight: .medium))

                                Spacer()

                                HStack(spacing: 2) {
                                    Button {
                                        store.moveSidebarSection(pref.kind, delta: -1)
                                    } label: {
                                        Image(systemName: "chevron.up")
                                            .font(.system(size: 11, weight: .semibold))
                                            .frame(width: 22, height: 22)
                                    }
                                    .buttonStyle(.plain)
                                    .disabled(idx == 0)
                                    .opacity(idx == 0 ? 0.3 : 0.85)
                                    .help("Move Section Up")

                                    Button {
                                        store.moveSidebarSection(pref.kind, delta: 1)
                                    } label: {
                                        Image(systemName: "chevron.down")
                                            .font(.system(size: 11, weight: .semibold))
                                            .frame(width: 22, height: 22)
                                    }
                                    .buttonStyle(.plain)
                                    .disabled(idx == sections.count - 1)
                                    .opacity(idx == sections.count - 1 ? 0.3 : 0.85)
                                    .help("Move Section Down")
                                }

                                Toggle("", isOn: Binding(
                                    get: { pref.isVisible },
                                    set: { newVal in
                                        guard newVal || visibleCount > 1 else { return }
                                        if let targetIdx = store.sidebarSettings.sections.firstIndex(where: { $0.kind == pref.kind }) {
                                            store.sidebarSettings.sections[targetIdx].isVisible = newVal
                                        }
                                    }
                                ))
                                .labelsHidden()
                                .toggleStyle(.switch)
                                .controlSize(.small)
                            }
                            .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                            .padding(.vertical, 9)

                            if idx < sections.count - 1 {
                                CurioFormDivider(leadingInset: 44)
                            }
                        }
                    }
                }

                // 4. Pinned Preview & Item Counts
                VStack(alignment: .leading, spacing: 6) {
                    CurioSectionHeader("Previews & Badges")

                    CurioFormCard {
                        CurioFormControlRow("Pinned Preview Items") {
                            Picker("", selection: $store.sidebarSettings.pinnedPreviewLimit) {
                                Text("Hidden").tag(0)
                                Text("3 Items").tag(3)
                                Text("5 Items").tag(5)
                                Text("8 Items").tag(8)
                            }
                            .labelsHidden()
                            .pickerStyle(.menu)
                            .fixedSize()
                        }

                        CurioFormDivider()

                        CurioFormToggleRow("Show item counts", isOn: $store.sidebarSettings.showItemCounts)
                    }
                }

                HStack {
                    Button("Reset to Defaults") {
                        store.sidebarSettings = SidebarCustomizationSettings()
                    }
                    .curioPillButton(compact: true)
                    Spacer()
                }
                .padding(.top, 2)
            }
            .padding(.horizontal, CurioFormMetrics.sheetHorizontalPadding)
            .padding(.top, 4)
            .padding(.bottom, 22)
        }
        .curioFluidScroll {
            ZStack {
                HStack {
                    Spacer()
                    Button("Done") {
                        dismiss()
                    }
                    .curioGlassButton(prominent: true)
                }
                Text("Customize Sidebar")
                    .font(.system(size: 14, weight: .semibold))
            }
            .padding(.horizontal, 20)
            .frame(height: 54)
        }
        .frame(width: 460, height: 548)
    }
}

// MARK: - 2. `Fields` & `Edit field` Navigation Sheet

public struct FieldsManagerSheet: View {
    @Bindable var store: WorkspaceStore
    @Environment(\.dismiss) private var dismiss
    @State private var editingFieldDraft: FieldDefinition?
    @State private var isEditMode: Bool
    @State private var draggedFieldID: UUID?

    public init(store: WorkspaceStore, initialEditMode: Bool = false, initialEditingField: FieldDefinition? = nil) {
        self.store = store
        self._isEditMode = State(initialValue: initialEditMode)
        self._editingFieldDraft = State(initialValue: initialEditingField)
    }

    public var body: some View {
        Group {
            if let draft = editingFieldDraft {
                EditFieldView(
                    store: store,
                    initialField: draft,
                    onBack: {
                        withAnimation(CurioMotion.fluidSpring) {
                            editingFieldDraft = nil
                        }
                    },
                    onSave: { updated in
                        store.saveField(updated)
                        withAnimation(CurioMotion.fluidSpring) {
                            editingFieldDraft = nil
                        }
                    },
                    onDelete: { idToDelete in
                        store.deleteField(idToDelete)
                        withAnimation(CurioMotion.fluidSpring) {
                            editingFieldDraft = nil
                        }
                    }
                )
            } else {
                fieldsRootList
            }
        }
        .frame(width: 452, height: 590)
    }

    private var fieldsRootList: some View {
        let fields = store.activeFields
        let allKinds = FieldKind.allFieldsCatalogOrder
        let dividerInset: CGFloat = isEditMode ? 80 : 50

        return ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                // 1. Existing Collection Fields Card
                if !fields.isEmpty {
                    CurioFormCard {
                        ForEach(Array(fields.enumerated()), id: \.element.id) { idx, field in
                            existingFieldRow(field: field, index: idx, allFields: fields)

                            if idx < fields.count - 1 {
                                CurioFormDivider(leadingInset: dividerInset)
                            }
                        }
                    }
                    .clipped()
                }

                // 2. Unified `All Fields` Catalog Card
                VStack(alignment: .leading, spacing: 6) {
                    CurioSectionHeader("All Fields")

                    CurioFormCard {
                        ForEach(Array(allKinds.enumerated()), id: \.element.id) { idx, kind in
                            catalogFieldKindRow(kind: kind)

                            if idx < allKinds.count - 1 {
                                CurioFormDivider(leadingInset: dividerInset)
                            }
                        }
                    }
                    .clipped()
                }
            }
            .padding(.horizontal, CurioFormMetrics.sheetHorizontalPadding)
            .padding(.top, 4)
            .padding(.bottom, 24)
        }
        .curioFluidScroll {
            // Header: `✕` | `Fields` | `Edit` / `Done`
            ZStack {
                HStack {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 11.5, weight: .semibold))
                            .frame(width: 22, height: 22)
                    }
                    .curioGlassButton(shape: .circle)
                    .accessibilityLabel("Close Fields")

                    Spacer()

                    Button(isEditMode ? "Done" : "Edit") {
                        withAnimation(CurioMotion.fluidSpring) {
                            isEditMode.toggle()
                        }
                    }
                    .curioPillButton(prominent: isEditMode)
                }

                Text("Fields")
                    .font(.system(size: 14, weight: .semibold))
            }
            .padding(.horizontal, 20)
            .frame(height: 54)
        }
    }

    @ViewBuilder
    private func existingFieldRow(field: FieldDefinition, index: Int, allFields: [FieldDefinition]) -> some View {
        let rowBody = HStack(spacing: 12) {
            if isEditMode {
                Button {
                    withAnimation(CurioMotion.fluidSpring) {
                        store.deleteField(field.id)
                    }
                } label: {
                    Image(systemName: "minus.circle.fill")
                        .font(.system(size: 17, weight: .regular))
                        .foregroundStyle(Color(hex: "#FF3B30"))
                        .frame(width: 18, height: 18)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Delete \(field.name) field")
                .transition(
                    .asymmetric(
                        insertion: .move(edge: .leading).combined(with: .opacity),
                        removal: .move(edge: .leading).combined(with: .opacity)
                    )
                )
            }

            Image(systemName: field.kind.symbolName)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(Color.accentColor)
                .frame(width: 24)

            VStack(alignment: .leading, spacing: 2) {
                Text(field.name)
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(.primary)
                Text(existingFieldTypeSubtitle(for: field))
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 8)

            if isEditMode {
                Image(systemName: "line.3.horizontal")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.tertiary)
                    .frame(width: 22, height: 22, alignment: .trailing)
                    .help("Drag to reorder")
                    .transition(.opacity)
            } else {
                if field.configuration.addDividerAfter {
                    Text("Divider")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.primary.opacity(0.06), in: Capsule())
                }
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.tertiary)
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, minHeight: CurioFormMetrics.rowMinHeight, alignment: .leading)
        .padding(.leading, CurioFormMetrics.rowLeadingPadding)
        .padding(.trailing, CurioFormMetrics.rowTrailingPadding)
        .padding(.vertical, 9)
        .contentShape(Rectangle())
        .onTapGesture {
            guard !isEditMode else { return }
            withAnimation(CurioMotion.fluidSpring) {
                editingFieldDraft = field
            }
        }
        .contextMenu {
            Button("Edit Field…") {
                withAnimation(CurioMotion.fluidSpring) {
                    editingFieldDraft = field
                }
            }
            if index > 0 {
                Button("Move Up") {
                    moveField(at: index, offset: -1, in: allFields)
                }
            }
            if index < allFields.count - 1 {
                Button("Move Down") {
                    moveField(at: index, offset: 1, in: allFields)
                }
            }
            Divider()
            Button("Delete Field", role: .destructive) {
                withAnimation(CurioMotion.fluidSpring) {
                    store.deleteField(field.id)
                }
            }
        }

        if isEditMode {
            rowBody
                .onDrag {
                    draggedFieldID = field.id
                    return NSItemProvider(object: field.id.uuidString as NSString)
                }
                .onDrop(
                    of: [UTType.text],
                    delegate: FieldReorderDropDelegate(
                        targetField: field,
                        allFields: allFields,
                        draggedFieldID: $draggedFieldID,
                        onReorder: { reordered in
                            if let colID = store.selectedCollectionID {
                                store.reorderFields(in: colID, orderedFields: reordered)
                            }
                        }
                    )
                )
        } else {
            rowBody
        }
    }

    private func catalogFieldKindRow(kind: FieldKind) -> some View {
        HStack(spacing: 12) {
            if isEditMode {
                Button {
                    addNewField(of: kind)
                } label: {
                    Image(systemName: "plus.circle.fill")
                        .font(.system(size: 17, weight: .regular))
                        .foregroundStyle(Color(hex: "#34C759"))
                        .frame(width: 18, height: 18)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Add \(kind.displayName) field")
                .transition(
                    .asymmetric(
                        insertion: .move(edge: .leading).combined(with: .opacity),
                        removal: .move(edge: .leading).combined(with: .opacity)
                    )
                )
            }

            Button {
                addNewField(of: kind)
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: kind.symbolName)
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(Color.accentColor)
                        .frame(width: 24)

                    Text(kind.displayName)
                        .font(.system(size: 13.5, weight: .regular))
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    Spacer(minLength: 4)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if kind.needsFieldsCatalogInfoButton {
                CurioInfoTooltipButton(
                    title: kind.displayName,
                    message: kind.tooltipExplanation,
                    example: kind.tooltipExample
                )
            }
        }
        .frame(maxWidth: .infinity, minHeight: CurioFormMetrics.rowMinHeight, alignment: .leading)
        .padding(.leading, CurioFormMetrics.rowLeadingPadding)
        .padding(.trailing, CurioFormMetrics.rowTrailingPadding)
        .padding(.vertical, 8.5)
    }

    private func existingFieldTypeSubtitle(for field: FieldDefinition) -> String {
        let base: String = {
            switch field.kind {
            case .formula:
                if let curr = field.configuration.currencyCode, !curr.isEmpty {
                    return "Formula (\(curr))"
                }
                if field.configuration.formulaFormat == "percent" {
                    return "Formula (Percent)"
                }
                if field.configuration.formulaFormat == "integer" {
                    return "Formula (Integer)"
                }
                return "Formula"
            case .documentReference, .documents:
                if let targetID = field.configuration.targetCollectionID,
                   let targetCol = store.collections.first(where: { $0.id == targetID }) {
                    return "\(field.kind.displayName) → \(targetCol.name)"
                }
                return field.kind.displayName
            case .inverseRelationship:
                if let srcID = field.configuration.inverseSourceCollectionID,
                   let srcCol = store.collections.first(where: { $0.id == srcID }) {
                    return "Inverse Relationship ← \(srcCol.name)"
                }
                return field.kind.displayName
            case .group:
                let itemKind = field.configuration.groupItemKind ?? .text
                if field.configuration.groupRepeatMode == .fixedCount {
                    return "Group · \(itemKind.displayName) × \(field.configuration.groupFixedCount)"
                }
                return "Group · \(itemKind.displayName)"
            case .summary:
                let fn = field.configuration.rollupFunction ?? .count
                return "Summary (\(fn.displayName))"
            case .select, .multiSelect:
                if let listID = field.configuration.sharedPicklistID,
                   let list = store.picklists.first(where: { $0.id == listID }) {
                    return "\(field.kind.displayName) · \(list.name)"
                }
                return field.kind.displayName
            default:
                return field.kind.displayName
            }
        }()
        if !field.isPrimaryTitle && field.configuration.conditionalVisibility?.isEnabled == true {
            return "\(base) · Conditional"
        }
        return base
    }

    private func moveField(at index: Int, offset: Int, in current: [FieldDefinition]) {
        guard let colID = store.selectedCollectionID else { return }
        let target = index + offset
        guard target >= 0 && target < current.count else { return }
        var reordered = current
        let item = reordered.remove(at: index)
        reordered.insert(item, at: target)
        store.reorderFields(in: colID, orderedFields: reordered)
    }

    private func uniqueFieldName(preferred: String, existing: [FieldDefinition]) -> String {
        let names = Set(existing.map { $0.name.lowercased() })
        if !names.contains(preferred.lowercased()) {
            return preferred
        }
        var suffix = 2
        while names.contains("\(preferred) \(suffix)".lowercased()) {
            suffix += 1
        }
        return "\(preferred) \(suffix)"
    }

    private func addNewField(of kind: FieldKind) {
        guard let colID = store.selectedCollectionID else { return }
        let existingFields = store.activeFields
        let existingCount = existingFields.count
        var cfg = FieldConfiguration()
        var initialName = kind.displayName

        switch kind {
        case .currency:
            cfg.currencyCode = "USD"
        case .select:
            initialName = "Category"
            cfg.inlineOptions = [
                PicklistOption(name: "Option 1", colorHex: "#007AFF", sortOrder: 0),
                PicklistOption(name: "Option 2", colorHex: "#34C759", sortOrder: 1)
            ]
        case .multiSelect:
            initialName = "Tags"
            cfg.inlineOptions = [
                PicklistOption(name: "Tag 1", colorHex: "#007AFF", sortOrder: 0),
                PicklistOption(name: "Tag 2", colorHex: "#AF52DE", sortOrder: 1),
                PicklistOption(name: "Tag 3", colorHex: "#FF9500", sortOrder: 2)
            ]
        case .documentReference, .documents:
            let otherCol = store.collections.first(where: { $0.id != colID && store.isCollectionUnlocked($0) })
                ?? store.collections.first(where: { $0.id == colID })
            cfg.targetCollectionID = otherCol?.id ?? colID
            if let otherCol {
                initialName = otherCol.id == colID
                    ? (kind == .documentReference ? "Related Item" : "Related Items")
                    : otherCol.name
            }
        case .inverseRelationship:
            if let firstIncoming = store.incomingReferenceCandidates(for: colID).first {
                cfg.inverseSourceCollectionID = firstIncoming.collection.id
                cfg.inverseSourceFieldID = firstIncoming.field.id
                initialName = firstIncoming.collection.id == colID
                    ? "Referenced By (\(firstIncoming.field.name))"
                    : firstIncoming.collection.name
            } else {
                initialName = "Linked From"
            }
        case .summary:
            let relFields = existingFields.filter {
                $0.kind == .documents || $0.kind == .inverseRelationship || $0.kind == .documentReference
            }
            if let firstRel = relFields.first {
                cfg.rollupLinkFieldID = firstRel.id
                let targetFields = store.targetFieldsForRelationshipField(firstRel)
                let numericField = targetFields.first {
                    $0.kind == .currency || $0.kind == .decimal || $0.kind == .integer || $0.kind == .rating
                }
                if let numericField {
                    cfg.rollupFunction = .sum
                    cfg.rollupTargetFieldName = numericField.name
                    initialName = "Total \(numericField.name)"
                } else {
                    cfg.rollupFunction = .count
                    initialName = "\(firstRel.name) Count"
                }
            } else {
                cfg.rollupFunction = .count
                initialName = "Linked Count"
            }
        case .group:
            cfg.groupItemKind = .text
            cfg.groupRepeatMode = .dynamic
            cfg.groupFixedCount = 3
            initialName = "Items"
        case .formula:
            cfg.formulaExpression = ""
            initialName = "Calculated"
        case .codeBlock:
            cfg.codeLanguage = "auto"
            cfg.showCodeLineNumbers = true
            initialName = "Code Block"
        default:
            break
        }

        let newField = FieldDefinition(
            collectionID: colID,
            name: uniqueFieldName(preferred: initialName, existing: existingFields),
            kind: kind,
            sortOrder: existingCount,
            isPrimaryTitle: existingCount == 0 && kind != .group && kind != .image && kind != .secret && kind != .codeBlock && !kind.isComputed,
            isCoverImage: kind == .image && !existingFields.contains(where: \.isCoverImage),
            showInTable: kind != .image && kind != .secret && kind != .multilineText && kind != .codeBlock,
            configuration: cfg
        )
        withAnimation(CurioMotion.fluidSpring) {
            editingFieldDraft = newField
        }
    }
}

private struct FieldReorderDropDelegate: DropDelegate {
    let targetField: FieldDefinition
    let allFields: [FieldDefinition]
    @Binding var draggedFieldID: UUID?
    let onReorder: ([FieldDefinition]) -> Void

    func dropEntered(info: DropInfo) {
        guard let draggedID = draggedFieldID,
              draggedID != targetField.id,
              let fromIndex = allFields.firstIndex(where: { $0.id == draggedID }),
              let toIndex = allFields.firstIndex(where: { $0.id == targetField.id }) else {
            return
        }
        var updated = allFields
        let moved = updated.remove(at: fromIndex)
        updated.insert(moved, at: toIndex)
        withAnimation(CurioMotion.fluidSpring) {
            onReorder(updated)
        }
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: .move)
    }

    func performDrop(info: DropInfo) -> Bool {
        draggedFieldID = nil
        return true
    }
}

// MARK: - `Edit field` Screen (`media_...feb469b7.jpg`)

private struct EditFieldView: View {
    @Bindable var store: WorkspaceStore
    @State private var field: FieldDefinition
    var onBack: () -> Void
    var onSave: (FieldDefinition) -> Void
    var onDelete: (UUID) -> Void

    @State private var newOptionText: String = ""
    @State private var showCreateSharedListInput: Bool = false
    @State private var newSharedListName: String = ""
    @State private var createInverseOnSave: Bool
    @State private var customInverseName: String = ""
    @State private var formulaInsertRequest: FormulaInsertRequest?
    @State private var conditionalFormulaInsertRequest: FormulaInsertRequest?
    @State private var selectedFormulaCategory: FormulaCategory = .mathAndFinance
    @State private var formulaSearchText: String = ""
    @State private var showFormulaGuideSheet: Bool = false

    init(
        store: WorkspaceStore,
        initialField: FieldDefinition,
        onBack: @escaping () -> Void,
        onSave: @escaping (FieldDefinition) -> Void,
        onDelete: @escaping (UUID) -> Void
    ) {
        self.store = store
        self._field = State(initialValue: initialField)
        self.onBack = onBack
        self.onSave = onSave
        self.onDelete = onDelete
        let isNew = !store.activeFields.contains(where: { $0.id == initialField.id })
        self._createInverseOnSave = State(initialValue: isNew && (initialField.kind == .documentReference || initialField.kind == .documents))
    }

    var body: some View {
        let isExisting = store.activeFields.contains(where: { $0.id == field.id })
        let groupingMode = store.activeCollection?.groupingMode ?? .dividers

        return ScrollView {
            VStack(alignment: .leading, spacing: CurioFormMetrics.cardSpacing) {
                // 0. Field Type Summary & `?` Explanation Banner
                    CurioFormCard {
                        HStack(spacing: 10) {
                            Image(systemName: field.kind.symbolName)
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(Color.accentColor)
                                .frame(width: 26, height: 26)
                                .background(Color.accentColor.opacity(0.11), in: RoundedRectangle(cornerRadius: 7, style: .continuous))

                            VStack(alignment: .leading, spacing: 1.5) {
                                Text(field.kind.displayName)
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(.primary)
                                Text(field.kind.shortSubtitle)
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(.secondary)
                            }

                            Spacer(minLength: 12)

                            CurioInfoTooltipButton(
                                title: field.kind.displayName,
                                message: field.kind.tooltipExplanation,
                                example: field.kind.tooltipExample
                            )
                        }
                        .frame(maxWidth: .infinity, minHeight: CurioFormMetrics.rowMinHeight, alignment: .leading)
                        .padding(.leading, CurioFormMetrics.rowLeadingPadding)
                        .padding(.trailing, CurioFormMetrics.rowTrailingPadding)
                        .padding(.vertical, 10)
                    }

                    // 1. Field Name Card
                    CurioFormCard {
                        CurioFormTextInputRow("Field name", text: $field.name)
                    }

                    // 2. Type-Specific Configuration Card
                    typeSpecificCard

                    // 3. `Show in list` Toggle (Left-aligned label, right-aligned switch)
                    CurioFormCard {
                        CurioFormToggleRow(
                            "Show in list",
                            isOn: $field.showInList
                        )
                    }

                    // 4. `Style`: `Title` vs `Detail`
                    VStack(alignment: .leading, spacing: 6) {
                        CurioSectionHeader("Style")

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

                    // 5. `Add divider` (+ optional Section Title)
                    CurioFormCard {
                        CurioFormToggleRow(
                            "Add divider",
                            isOn: $field.configuration.addDividerAfter
                        )

                        if groupingMode == .sections {
                            CurioFormDivider()
                            CurioFormTextInputRow(
                                "Section header above this card (optional)",
                                text: Binding(
                                    get: { field.configuration.sectionTitle ?? "" },
                                    set: { field.configuration.sectionTitle = $0.isEmpty ? nil : $0 }
                                )
                            )
                        }
                    }

                    // 6. `Visibility`: `Visible` vs `Hidden` + Conditional Field Visibility (`Show Only When…`)
                    VStack(alignment: .leading, spacing: 6) {
                        CurioSectionHeader("Visibility")

                        CurioFormCard {
                            CurioFormCheckmarkRow(
                                "Visible",
                                isSelected: !field.configuration.isHiddenInDetail
                            ) {
                                field.configuration.isHiddenInDetail = false
                            }

                            CurioFormDivider()

                            CurioFormCheckmarkRow(
                                "Hidden",
                                isSelected: field.configuration.isHiddenInDetail
                            ) {
                                field.configuration.isHiddenInDetail = true
                            }

                            if !field.isPrimaryTitle {
                                CurioFormDivider()
                                conditionalVisibilityControls
                            }
                        }
                    }

                    // 7. `List`: `Hide if empty`, `Show caption`, `Number of lines`
                    VStack(alignment: .leading, spacing: 6) {
                        CurioSectionHeader("List")

                        CurioFormCard {
                            CurioFormToggleRow(
                                "Hide if empty",
                                isOn: $field.configuration.hideIfEmptyInList
                            )

                            CurioFormDivider()

                            CurioFormToggleRow(
                                "Show caption",
                                isOn: $field.configuration.showCaptionInList
                            )

                            CurioFormDivider()

                            CurioFormControlRow("Number of lines") {
                                Picker("", selection: $field.configuration.multipleLinesInList) {
                                    Text("Single line").tag(false)
                                    Text("Multiple lines").tag(true)
                                }
                                .labelsHidden()
                                .fixedSize()
                            }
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
                                        .font(.system(size: 13.5, weight: .medium))
                                        .foregroundStyle(.red)
                                    Spacer()
                                }
                                .frame(maxWidth: .infinity, minHeight: CurioFormMetrics.rowMinHeight)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(.horizontal, CurioFormMetrics.sheetHorizontalPadding)
                .padding(.top, 4)
                .padding(.bottom, 24)
        }
        .curioFluidScroll {
            // Header: `<` | `Edit field` | `Save`
            ZStack {
                HStack {
                    Button(action: onBack) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 13, weight: .semibold))
                            .frame(width: 22, height: 22)
                    }
                    .curioGlassButton(shape: .circle)
                    .accessibilityLabel("Back to Fields")

                    Spacer()

                    Button("Save") {
                        onSave(field)
                        if (field.kind == .documentReference || field.kind == .documents) && createInverseOnSave {
                            store.createReciprocalInverseFieldIfNeeded(
                                sourceCollectionID: field.collectionID,
                                sourceField: field,
                                customInverseName: customInverseName
                            )
                        }
                    }
                    .curioGlassButton(prominent: true)
                }

                Text(isExisting ? "Edit field" : "New field")
                    .font(.system(size: 14, weight: .semibold))
            }
            .padding(.horizontal, 20)
            .frame(height: 54)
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

        case .image:
            VStack(alignment: .leading, spacing: 6) {
                CurioSectionHeader("Image Options")

                CurioFormCard {
                    CurioFormToggleRow(
                        "Allow Web Image & Logo Search",
                        isOn: $field.configuration.allowWebImageSearch,
                        iconName: "globe",
                        subtitle: "Requires Offline Mode to be turned off"
                    )
                }
            }

        default:
            EmptyView()
        }
    }

    // MARK: `List Item` & `Set` Configuration Card

    private var listItemAndSetConfigCard: some View {
        let activeSharedList = field.configuration.sharedPicklistID.flatMap { id in
            store.picklists.first(where: { $0.id == id })
        }

        return VStack(alignment: .leading, spacing: 6) {
            CurioSectionHeader(
                "List Item & Set Options",
                helpTitle: "List Item vs Set & Shared Lists",
                helpMessage: "• List Item: picks ONE option per document (ideal for Status or Kanban columns).\n• Set: toggles MULTIPLE color-coded options per document (ideal for Tags/Genres).\n• Shared List: reuses the same option set across multiple collections.",
                helpExample: "CONTAINS({Genres}, \"Sci-Fi\")  •  COUNT_ITEMS({Genres})"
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
                    Picker("", selection: $field.configuration.sharedPicklistID) {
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
                        .font(.system(size: 13))
                        .onSubmit { createSharedListInline() }
                        Button("Create") { createSharedListInline() }
                            .disabled(newSharedListName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                            .controlSize(.small)
                        Button("Cancel") {
                            showCreateSharedListInput = false
                            newSharedListName = ""
                        }
                        .controlSize(.small)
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
                                .font(.system(size: 12.5, weight: .medium))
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
                                        store.savePicklist(copy)
                                    }
                                ),
                                prompt: Text("Option").foregroundStyle(.secondary.opacity(0.55))
                            )
                            .textFieldStyle(.plain)
                            .font(.system(size: 13))

                            Spacer()

                            Button {
                                var copy = shared
                                copy.options.remove(at: idx)
                                store.savePicklist(copy)
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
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
                        .font(.system(size: 13))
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
                            .font(.system(size: 13))

                            Spacer()

                            Button {
                                field.configuration.inlineOptions.remove(at: idx)
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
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
                        .font(.system(size: 13))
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
                    Picker("", selection: $field.configuration.targetCollectionID) {
                        Text("Select…").tag(UUID?.none)
                        ForEach(store.collections.filter { store.isCollectionUnlocked($0) }) { col in
                            Text(col.id == field.collectionID ? "\(col.name) (Self)" : col.name)
                                .tag(UUID?.some(col.id))
                        }
                    }
                    .labelsHidden()
                    .fixedSize()
                }

                CurioFormDivider()

                CurioFormControlRow("Link Type") {
                    Picker(
                        "",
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
                                .font(.system(size: 13))
                            Text("Two-way backlink active in \(targetCol.name) (\"\(existingInverse.name)\")")
                                .font(.system(size: 12))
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
                                .font(.system(size: 13))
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
                            .font(.system(size: 11.5, weight: .semibold))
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
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(Color(hex: pair.collection.accentHex))
                                        .frame(width: 18)
                                    Text("\(pair.collection.name) → \(pair.field.name)")
                                        .font(.system(size: 13, weight: isSelected ? .semibold : .regular))
                                        .foregroundStyle(.primary)
                                    Spacer()
                                    if isSelected {
                                        Image(systemName: "checkmark")
                                            .font(.system(size: 12.5, weight: .semibold))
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
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(CurioFormMetrics.rowLeadingPadding)

                    CurioFormDivider()
                } else {
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "info.circle")
                            .foregroundStyle(.orange)
                            .font(.system(size: 13))
                            .padding(.top, 1)
                        Text("No Document or Documents field currently targets \"\(currentColName)\". First add a Document/Documents field in another collection pointing to \"\(currentColName)\", or choose manually below.")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(CurioFormMetrics.rowLeadingPadding)

                    CurioFormDivider()
                }

                CurioFormControlRow("Source Collection") {
                    Picker("", selection: $field.configuration.inverseSourceCollectionID) {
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
                        Picker("", selection: $field.configuration.inverseSourceFieldID) {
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

        let filteredSpecs: [FormulaFunctionSpec] = {
            let q = formulaSearchText.trimmingCharacters(in: .whitespacesAndNewlines)
            if !q.isEmpty {
                return FormulaAndSummaryEngine.searchFunctions(q)
            }
            return FormulaAndSummaryEngine.functions(in: selectedFormulaCategory)
        }()

        let selectedFormatTag: String = {
            if let c = field.configuration.currencyCode, !c.isEmpty { return "CURR:\(c)" }
            if let f = field.configuration.formulaFormat, !f.isEmpty { return "FMT:\(f)" }
            return "AUTO"
        }()

        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                CurioSectionHeader(
                    "Formula",
                    helpTitle: "Formulas 2.0 & Cursor Insertion",
                    helpMessage: "Click any {Field} variable or Function below to insert directly at your live cursor position (or replace selected text) — never blindly appended at the end!",
                    helpExample: "MONTHLY_COST({Amount}, {Duration})"
                )
                Spacer()
                Button {
                    showFormulaGuideSheet = true
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "book.pages")
                            .font(.system(size: 11, weight: .semibold))
                        Text("Formula Guide…")
                            .font(.system(size: 12, weight: .medium))
                    }
                }
                .curioPillButton(compact: true)
            }

            CurioFormCard {
                VStack(alignment: .leading, spacing: 10) {
                    // Cursor-Aware Native Monospaced Editor (`NSTextView` tracking live `selectedRange: NSRange`)
                    ZStack(alignment: .topLeading) {
                        if currentExpr.isEmpty {
                            Text("e.g. MONTHLY_COST({Amount}, {Duration}) or ROUND({Price} * 1.0825, 2)")
                                .font(.system(size: 12, design: .monospaced))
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
                            placeholder: "e.g. MONTHLY_COST({Amount}, {Duration})",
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

                    // Live Syntax Validation OR Live Sample Evaluation Preview
                    if let validationError {
                        HStack(spacing: 6) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.system(size: 11.5))
                                .foregroundStyle(.orange)
                            Text(validationError)
                                .font(.system(size: 11.5))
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
                                .font(.system(size: 11))
                                .foregroundStyle(Color.accentColor)
                            Text("Preview on \"\(sampleTitle)\":")
                                .font(.system(size: 11.5))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                            Spacer()
                            Text(previewText.isEmpty ? "—" : previewText)
                                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Color.accentColor.opacity(0.08), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                    }

                    // 1-Click Cursor-Aware `{Field}` & `{Link.Field}` Variable Chips
                    if !siblingFields.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Insert Variable at Cursor")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(.secondary)
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 5) {
                                    ForEach(siblingFields) { sf in
                                        Button {
                                            insertAtFormulaCursor("{\(sf.name)}")
                                        } label: {
                                            Text("{\(sf.name)}")
                                                .font(.system(size: 11, design: .monospaced))
                                        }
                                        .curioPillButton(compact: true)
                                    }
                                    ForEach(crossCollectionTokens, id: \.self) { token in
                                        Button {
                                            insertAtFormulaCursor(token)
                                        } label: {
                                            Text(token)
                                                .font(.system(size: 11, design: .monospaced))
                                        }
                                        .curioPillButton(compact: true)
                                        .help("Cross-collection dot reference")
                                    }
                                }
                            }
                            .curioFluidScroll(axes: .horizontal, edgeBlurLength: 14)
                        }
                    }

                    // Categorized Functions & Examples Browser
                    VStack(alignment: .leading, spacing: 7) {
                        HStack(spacing: 8) {
                            Image(systemName: "magnifyingglass")
                                .font(.system(size: 11))
                                .foregroundStyle(.tertiary)
                            TextField(
                                "",
                                text: $formulaSearchText,
                                prompt: Text("Filter 59 built-in functions (e.g. MONTHLY_COST, NEXT_RENEWAL, SWITCH)…")
                                    .foregroundStyle(.secondary.opacity(0.55))
                            )
                            .textFieldStyle(.plain)
                            .font(.system(size: 12))
                            if !formulaSearchText.isEmpty {
                                Button {
                                    formulaSearchText = ""
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .font(.system(size: 11.5))
                                        .foregroundStyle(.secondary)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5.5)
                        .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 7, style: .continuous))

                        if formulaSearchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 5) {
                                    ForEach(FormulaCategory.allCases) { cat in
                                        let active = (selectedFormulaCategory == cat)
                                        Button {
                                            selectedFormulaCategory = cat
                                        } label: {
                                            HStack(spacing: 4) {
                                                Image(systemName: cat.symbolName)
                                                    .font(.system(size: 10, weight: .semibold))
                                                Text(cat.rawValue)
                                                    .font(.system(size: 11, weight: active ? .semibold : .medium))
                                            }
                                            .foregroundStyle(active ? Color.white : Color.primary)
                                            .padding(.horizontal, 9)
                                            .padding(.vertical, 4)
                                            .background(
                                                Capsule().fill(active ? Color.accentColor : Color.primary.opacity(0.06))
                                            )
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }
                            .curioFluidScroll(axes: .horizontal, edgeBlurLength: 14)
                        }

                        ScrollView {
                            VStack(alignment: .leading, spacing: 6) {
                                ForEach(filteredSpecs) { spec in
                                    VStack(alignment: .leading, spacing: 4) {
                                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                                            Text(spec.signature)
                                                .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                                                .foregroundStyle(.primary)
                                                .lineLimit(1)
                                            Spacer(minLength: 4)
                                            Button("Insert") {
                                                formulaInsertRequest = FormulaInsertRequest(
                                                    snippet: spec.insertSnippet,
                                                    cursorOffset: spec.cursorOffsetInSnippet
                                                )
                                            }
                                            .curioPillButton(prominent: true, compact: true)

                                            Button("Example") {
                                                formulaInsertRequest = FormulaInsertRequest(
                                                    snippet: spec.example,
                                                    replaceEntireExpression: true
                                                )
                                            }
                                            .curioPillButton(compact: true)
                                        }

                                        Text(spec.summary)
                                            .font(.system(size: 11))
                                            .foregroundStyle(.secondary)
                                            .fixedSize(horizontal: false, vertical: true)

                                        Text("\(spec.example)  →  \(spec.exampleOutput)")
                                            .font(.system(size: 10.5, design: .monospaced))
                                            .foregroundStyle(.tertiary)
                                            .lineLimit(1)
                                    }
                                    .padding(8)
                                    .background(
                                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                                            .fill(Color.primary.opacity(0.035))
                                    )
                                }
                            }
                        }
                        .curioFluidScroll(edgeBlurLength: 16)
                        .frame(maxHeight: 168)
                    }
                }
                .padding(CurioFormMetrics.rowLeadingPadding)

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
                            .font(.system(size: 13))
                            .padding(.top, 1)
                        Text("Add a Document, Documents, or Inverse Relationship field to this collection first so Summary has linked records to aggregate.")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(CurioFormMetrics.rowLeadingPadding)
                } else {
                    CurioFormControlRow("Relationship Field") {
                        Picker("", selection: $field.configuration.rollupLinkFieldID) {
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
                            "",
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
                                    "",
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
                                .font(.system(size: 13))
                                .frame(width: 150)
                            }
                        }
                    }

                    CurioFormDivider()

                    CurioFormControlRow("Format") {
                        Picker(
                            "",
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
                                .font(.system(size: 12.5, weight: .semibold, design: .monospaced))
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
           var shared = store.picklists.first(where: { $0.id == sharedID }) {
            let idx = shared.options.count
            let paletteHex = CurioColorPalette.dropdownPresets[idx % CurioColorPalette.dropdownPresets.count].hex
            shared.options.append(PicklistOption(name: trimmed, colorHex: paletteHex, sortOrder: idx))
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
                    helpExample: "COUNT_ITEMS({\(field.name)})  •  ITEM_AT({\(field.name)}, 1)"
                )

                CurioFormCard {
                    CurioFormControlRow("Item Type") {
                        Picker(
                            "",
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
                        Picker("", selection: $field.configuration.groupRepeatMode) {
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
                                    .font(.system(size: 13.5, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(.primary)
                                Stepper(
                                    "",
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

            case .documentReference:
                VStack(alignment: .leading, spacing: 6) {
                    CurioSectionHeader("Target Collection")
                    CurioFormCard {
                        CurioFormControlRow("Collection") {
                            Picker("", selection: $field.configuration.targetCollectionID) {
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
                            subtitle: "Requires Offline Mode to be turned off"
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
                        var next = field.configuration.conditionalVisibility ?? ConditionalVisibilityRule()
                        next.isEnabled = enabled
                        if enabled && next.clauses.isEmpty, let firstSibling = siblingFields.first {
                            next.clauses = [makeDefaultVisibilityClause(for: firstSibling)]
                        }
                        field.configuration.conditionalVisibility = next
                    }
                ),
                iconName: "eye.trianglebadge.exclamationmark"
            )

            if rule.isEnabled {
                CurioFormDivider()

                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("Condition Mode")
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Picker(
                            "",
                            selection: Binding(
                                get: { field.configuration.conditionalVisibility?.mode ?? .rules },
                                set: { newMode in
                                    var next = field.configuration.conditionalVisibility ?? ConditionalVisibilityRule(isEnabled: true)
                                    next.mode = newMode
                                    field.configuration.conditionalVisibility = next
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
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        } else {
            VStack(alignment: .leading, spacing: 8) {
                if rule.clauses.count > 1 {
                    HStack {
                        Text("Match")
                            .font(.system(size: 12, weight: .medium))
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
                                var next = field.configuration.conditionalVisibility ?? rule
                                next.clauses.removeAll { $0.id == clause.id }
                                field.configuration.conditionalVisibility = next
                            } label: {
                                Image(systemName: "minus.circle.fill")
                                    .font(.system(size: 13))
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
                        var next = field.configuration.conditionalVisibility ?? rule
                        next.clauses.append(makeDefaultVisibilityClause(for: firstSibling))
                        field.configuration.conditionalVisibility = next
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "plus")
                                .font(.system(size: 10.5, weight: .bold))
                            Text("Add Condition")
                                .font(.system(size: 12, weight: .medium))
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
                    .font(.system(size: 11.5))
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
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(clause.comparisonValue.isEmpty ? .secondary : .primary)
                        Image(systemName: "chevron.up.chevron.down")
                            .font(.system(size: 9.5, weight: .semibold))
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
            .font(.system(size: 12.5))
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
                        .font(.system(size: 12, design: .monospaced))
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
                        .font(.system(size: 11))
                        .foregroundStyle(.orange)
                    Text(validationError)
                        .font(.system(size: 11))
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
                                    .font(.system(size: 11, design: .monospaced))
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

// MARK: - 3. `Edit document` / `New document` Sheet (`media_...0d205698.jpg`)

public struct EditDocumentSheet: View {
    @Bindable var store: WorkspaceStore
    @State private var session: DocumentEditorSession
    @State private var secretDrafts: [UUID: String] = [:]
    @State private var groupSecretDrafts: [String: String] = [:]
    @State private var numericDrafts: [UUID: String] = [:]
    @State private var groupNumericDrafts: [String: String] = [:]
    @State private var activeImagePickerFieldID: UUID?
    @State private var activeGroupImageSlotIndex: Int?
    @State private var showImageImporter: Bool = false
    @State private var showInlineAutoFillSearch: Bool = false
    @State private var autoFillQuery: String = ""
    @State private var autoFillCategoryOverride: CatalogCategory?
    @State private var autoFillResults: [CatalogSearchItem] = []
    @State private var isSearchingCatalog: Bool = false
    @State private var isDownloadingAutoFillCover: Bool = false
    @State private var showLocalAutoFillConsent: Bool = false
    @State private var activeLinkPopoverFieldID: UUID?
    @State private var activeGroupLinkPopoverKey: String?
    @State private var quickOptionDrafts: [UUID: String] = [:]
    @State private var showingQuickOptionFieldID: UUID?
    @State private var webImageDiscoveryFieldID: UUID?
    @State private var webImageDiscoverySlotIndex: Int?
    @State private var webImageDiscoveryScope: WebImageSearchScope?
    @State private var pendingWebImageFieldID: UUID?
    @State private var pendingWebImageSlotIndex: Int?
    @State private var pendingWebImageScope: WebImageSearchScope?
    @State private var showWebImageOfflinePrompt: Bool = false
    @Environment(\.dismiss) private var dismiss

    public init(store: WorkspaceStore, initialSession: DocumentEditorSession) {
        self.store = store
        self._session = State(initialValue: initialSession)
    }

    public var body: some View {
        let col = store.collections.first(where: { $0.id == session.collectionID })
        let allColFields = store.fieldsByCollection[session.collectionID] ?? []
        let hasVisibilityRules = allColFields.contains { $0.configuration.conditionalVisibility?.isEnabled == true }
        let hasComputedFields = allColFields.contains {
            $0.kind == .formula || $0.kind == .summary || $0.kind == .inverseRelationship
        }
        let liveCtx: FormulaEvaluationContext? = (hasVisibilityRules || hasComputedFields) ? {
            var liveDocs = store.documentsByID
            liveDocs[session.draftDocument.id] = session.draftDocument
            return FormulaEvaluationContext(
                fieldsByCollection: store.fieldsByCollection,
                documentsByID: liveDocs,
                inverseLinksIndex: store.inverseLinksIndex
            )
        }() : nil
        let editableGroups = store.groupedFieldCards(
            for: session.collectionID,
            includeHidden: true,
            editableOnly: true,
            evaluatingVisibilityFor: hasVisibilityRules ? session.draftDocument : nil,
            context: liveCtx
        )
        let computedFields: [FieldDefinition] = {
            guard hasComputedFields, let liveCtx else { return [] }
            return allColFields.filter {
                ($0.kind == .formula || $0.kind == .summary || $0.kind == .inverseRelationship)
                    && FormulaAndSummaryEngine.isFieldConditionallyVisible(
                        $0,
                        on: session.draftDocument,
                        collectionFields: allColFields,
                        context: liveCtx
                    )
            }
        }()
        let subgroups: [[FieldDefinition]] = editableGroups.flatMap { splitImageAndStandardSubgroups($0) }
        let visibleStructureIDs: [UUID] = subgroups.flatMap { $0.map(\.id) } + computedFields.map(\.id)

        return ScrollView {
            VStack(alignment: .leading, spacing: CurioFormMetrics.cardSpacing) {
                ForEach(subgroups, id: \.first?.id) { subgroup in
                    if subgroup.count == 1, let imgField = subgroup.first, imgField.kind == .image {
                        imageEditorCard(field: imgField)
                    } else if subgroup.count == 1, let grpField = subgroup.first, grpField.kind == .group {
                        groupEditorCard(field: grpField)
                    } else {
                        CurioFormCard {
                            ForEach(Array(subgroup.enumerated()), id: \.element.id) { idx, field in
                                editableFieldRow(field: field)
                                if idx < subgroup.count - 1 {
                                    CurioFormDivider()
                                }
                            }
                        }
                    }
                }

                // Live Read-Only Computed & Backlinks Preview Card while editing!
                if !computedFields.isEmpty, let liveCtx {
                    liveComputedPreviewCard(fields: computedFields, context: liveCtx)
                }
            }
            .animation(hasVisibilityRules ? .snappy(duration: 0.24, extraBounce: 0) : nil, value: visibleStructureIDs)
            .padding(.horizontal, CurioFormMetrics.sheetHorizontalPadding)
            .padding(.top, 4)
            .padding(.bottom, 24)
        }
        .curioFluidScroll(initialHeaderHeight: 54) {
            VStack(spacing: 0) {
                // Header: `Cancel` | `Edit document` / `New document` | `Save`
                ZStack {
                    HStack {
                        Button("Cancel") {
                            dismiss()
                        }
                        .curioGlassButton()

                        Spacer()

                        CurioGlassCluster(spacing: 8) {
                            if let col, !col.containerKind.isNoteContainer {
                                Button {
                                    withAnimation(CurioMotion.fluidSpring) {
                                        showInlineAutoFillSearch.toggle()
                                    }
                                } label: {
                                    Label("Auto-Fill", systemImage: "sparkles")
                                        .font(.system(size: 12.5, weight: .medium))
                                }
                                .curioGlassButton()
                            }

                            Button("Save") {
                                commitAndSave()
                            }
                            .curioGlassButton(prominent: true)
                            .disabled(isDownloadingAutoFillCover)
                        }
                    }

                    Text(session.isNewDocument ? "New document" : "Edit document")
                        .font(.system(size: 14, weight: .semibold))
                }
                .padding(.horizontal, 20)
                .frame(height: 54)

                // Optional inline Auto-Fill Catalog Search bar (Books, IMDb Movies & TV, Music, Games, Wikipedia)
                if showInlineAutoFillSearch, let col {
                    let activeCategory = resolvedAutoFillCategory(for: col)
                    VStack(alignment: .leading, spacing: 8) {
                        CurioFormCard {
                            HStack(spacing: 8) {
                                Menu {
                                    Section("Catalog Source") {
                                        ForEach(CatalogCategory.allCases.filter { $0 != .customREST || col.customCatalogConfig != nil }) { cat in
                                            Button {
                                                autoFillCategoryOverride = cat
                                                if !autoFillQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                                    performCatalogLookup(for: col)
                                                }
                                            } label: {
                                                HStack {
                                                    Label(cat.displayName, systemImage: cat.symbolName)
                                                    if activeCategory == cat {
                                                        Image(systemName: "checkmark")
                                                    }
                                                }
                                            }
                                        }
                                    }
                                } label: {
                                    HStack(spacing: 4) {
                                        Image(systemName: activeCategory.symbolName)
                                            .font(.system(size: 11.5, weight: .semibold))
                                        Text(activeCategory.shortName)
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

                                TextField(
                                    "",
                                    text: $autoFillQuery,
                                    prompt: Text("Search \(activeCategory.shortName) (title, ISBN, or IMDb ID)…")
                                        .foregroundStyle(.secondary.opacity(0.55))
                                )
                                    .textFieldStyle(.plain)
                                    .font(.system(size: 13.5))
                                    .onSubmit { performCatalogLookup(for: col) }
                                if isSearchingCatalog {
                                    ProgressView().controlSize(.small)
                                } else {
                                    Button("Search") { performCatalogLookup(for: col) }
                                        .controlSize(.small)
                                }
                            }
                            .frame(maxWidth: .infinity, minHeight: CurioFormMetrics.rowMinHeight)
                            .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                            .padding(.vertical, 8)
                        }

                        if !autoFillResults.isEmpty {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    ForEach(Array(autoFillResults.prefix(10))) { item in
                                        Button {
                                            applyAutoFillResult(item, in: col)
                                        } label: {
                                            HStack(spacing: 9) {
                                                if let artURL = item.artworkURL {
                                                    GuardedRemoteImageThumb(
                                                        url: artURL,
                                                        cornerRadius: 7,
                                                        insetPadding: 5,
                                                        fillFrame: false
                                                    )
                                                    .frame(width: 44, height: 50)
                                                } else {
                                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                                        .fill(Color.primary.opacity(0.05))
                                                        .frame(width: 44, height: 50)
                                                        .overlay {
                                                            Image(systemName: activeCategory.symbolName)
                                                                .font(.system(size: 13))
                                                                .foregroundStyle(.tertiary)
                                                        }
                                                }

                                                VStack(alignment: .leading, spacing: 2) {
                                                    Text(item.title)
                                                        .font(.system(size: 12, weight: .semibold))
                                                        .foregroundStyle(.primary)
                                                        .lineLimit(1)
                                                    Text([item.creator, item.year.map(String.init) ?? ""].filter { !$0.isEmpty }.joined(separator: " • "))
                                                        .font(.system(size: 11))
                                                        .foregroundStyle(.secondary)
                                                        .lineLimit(1)
                                                    Text(item.providerName)
                                                        .font(.system(size: 10, weight: .medium))
                                                        .foregroundStyle(.tertiary)
                                                        .lineLimit(1)
                                                }
                                            }
                                            .frame(width: 214, alignment: .leading)
                                            .padding(8)
                                            .curioGroupedCard(cornerRadius: 10)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }
                            .curioFluidScroll(axes: .horizontal, edgeBlurLength: 16)
                        }
                    }
                    .padding(.horizontal, CurioFormMetrics.sheetHorizontalPadding)
                    .padding(.bottom, 12)
                }
            }
        }
        .background(CurioColumnBackground())
        .frame(width: 484, height: 590)
        .fileImporter(
            isPresented: $showImageImporter,
            allowedContentTypes: [.image],
            allowsMultipleSelection: false
        ) { result in
            let slotIdx = activeGroupImageSlotIndex
            activeGroupImageSlotIndex = nil
            guard let fieldID = activeImagePickerFieldID,
                  case .success(let urls) = result,
                  let url = urls.first else { return }
            let accessed = url.startAccessingSecurityScopedResource()
            defer { if accessed { url.stopAccessingSecurityScopedResource() } }
            let encKey = (col?.isLocked == true) ? (try? store.vaultKeyManager.resolveOrCreateActiveKey()) : nil
            if let data = try? Data(contentsOf: url),
               let mediaRef = try? store.mediaVault.ingestImageData(
                   data,
                   originalFilename: url.lastPathComponent,
                   encryptionKeyForLockedCollection: encKey
               ) {
                if let slotIdx,
                   let grpField = (store.fieldsByCollection[session.collectionID] ?? []).first(where: { $0.id == fieldID }) {
                    setGroupSlotValue(field: grpField, slotIndex: slotIdx, value: .media(mediaRef))
                } else {
                    session.draftDocument.values[fieldID] = .media(mediaRef)
                }
            }
        }
        .sheet(isPresented: $showLocalAutoFillConsent) {
            OfflineAutoFillConsentSheet(
                onKeepOffline: { showLocalAutoFillConsent = false },
                onAllowAutoFill: {
                    CurioPrivacyPolicy.shared.isOfflineModeEnabled = false
                    CurioPrivacyPolicy.shared.hasSeenAutoFillConsentPrompt = true
                    store.privacyRefreshRevision &+= 1
                    showLocalAutoFillConsent = false
                    if let col {
                        executeCatalogLookup(for: col)
                    }
                }
            )
        }
        .sheet(isPresented: $showWebImageOfflinePrompt) {
            WebImageOfflineConsentSheet(
                onKeepOffline: {
                    pendingWebImageFieldID = nil
                    pendingWebImageSlotIndex = nil
                    pendingWebImageScope = nil
                    showWebImageOfflinePrompt = false
                },
                onTurnOffOfflineAndSearch: {
                    CurioPrivacyPolicy.shared.isOfflineModeEnabled = false
                    store.privacyRefreshRevision &+= 1
                    let targetFID = pendingWebImageFieldID
                    let targetSlot = pendingWebImageSlotIndex
                    let targetScope = pendingWebImageScope
                    pendingWebImageFieldID = nil
                    pendingWebImageSlotIndex = nil
                    pendingWebImageScope = nil
                    showWebImageOfflinePrompt = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) {
                        webImageDiscoverySlotIndex = targetSlot
                        webImageDiscoveryScope = targetScope
                        webImageDiscoveryFieldID = targetFID
                    }
                }
            )
        }
        .sheet(
            isPresented: Binding(
                get: { webImageDiscoveryFieldID != nil },
                set: {
                    if !$0 {
                        webImageDiscoveryFieldID = nil
                        webImageDiscoverySlotIndex = nil
                        webImageDiscoveryScope = nil
                    }
                }
            )
        ) {
            if let fieldID = webImageDiscoveryFieldID {
                let colFields = store.fieldsByCollection[session.collectionID] ?? []
                let rawTitle = session.draftDocument.primaryTitle(fields: colFields)
                let fallbackSeed = autoFillQuery.trimmingCharacters(in: .whitespacesAndNewlines)
                let seedQuery: String = {
                    if !rawTitle.hasPrefix("Untitled (") && rawTitle != "New Document" && !rawTitle.isEmpty {
                        return rawTitle
                    }
                    return fallbackSeed
                }()
                let capturedSlot = webImageDiscoverySlotIndex
                WebImageDiscoverySheet(
                    store: store,
                    initialQuery: seedQuery,
                    initialScope: webImageDiscoveryScope,
                    collectionIsLocked: col?.isLocked == true,
                    onSelectMedia: { mediaRef in
                        if let capturedSlot,
                           let grpField = colFields.first(where: { $0.id == fieldID }) {
                            setGroupSlotValue(field: grpField, slotIndex: capturedSlot, value: .media(mediaRef))
                        } else {
                            session.draftDocument.values[fieldID] = .media(mediaRef)
                        }
                        webImageDiscoverySlotIndex = nil
                        webImageDiscoveryScope = nil
                        webImageDiscoveryFieldID = nil
                    }
                )
            }
        }
    }

    private func liveComputedPreviewCard(
        fields: [FieldDefinition],
        context liveCtx: FormulaEvaluationContext
    ) -> some View {
        return VStack(alignment: .leading, spacing: 6) {
            CurioSectionHeader("Computed & Backlinks Preview")

            CurioFormCard {
                ForEach(Array(fields.enumerated()), id: \.element.id) { idx, cf in
                    let formatted: String = {
                        switch cf.kind {
                        case .formula, .summary:
                            return FormulaAndSummaryEngine.evaluateField(cf, for: session.draftDocument, in: liveCtx).formatted(for: cf)
                        case .inverseRelationship:
                            let linked = FormulaAndSummaryEngine.resolveLinkedDocuments(for: cf, on: session.draftDocument, in: liveCtx)
                            return linked.map { d in
                                d.primaryTitle(fields: store.fieldsByCollection[d.collectionID] ?? [])
                            }.joined(separator: ", ")
                        default:
                            return ""
                        }
                    }()

                    HStack(spacing: 10) {
                        Image(systemName: cf.kind.symbolName)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(Color.accentColor)
                            .frame(width: 18)
                        Text(cf.name)
                            .font(.system(size: 13))
                            .foregroundStyle(.secondary)
                        Spacer(minLength: 10)
                        Text(formatted.isEmpty ? "—" : formatted)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(formatted.isEmpty ? .tertiary : .primary)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, minHeight: CurioFormMetrics.rowMinHeight)
                    .padding(.leading, CurioFormMetrics.rowLeadingPadding)
                    .padding(.trailing, CurioFormMetrics.rowTrailingPadding)
                    .padding(.vertical, 8.5)

                    if idx < fields.count - 1 {
                        CurioFormDivider(leadingInset: 42)
                    }
                }
            }
        }
    }

    private func splitImageAndStandardSubgroups(_ group: [FieldDefinition]) -> [[FieldDefinition]] {
        var result: [[FieldDefinition]] = []
        var current: [FieldDefinition] = []
        for f in group {
            if f.kind == .image || f.kind == .group {
                if !current.isEmpty {
                    result.append(current)
                    current = []
                }
                result.append([f])
            } else {
                current.append(f)
            }
        }
        if !current.isEmpty {
            result.append(current)
        }
        return result
    }

    // MARK: Picture / Icon Card (`ICON` header + centered preview + `✕` button — `media_...0d205698.jpg`)

    private func openEditorWebImageSearch(
        for field: FieldDefinition,
        slotIndex: Int? = nil,
        scope: WebImageSearchScope? = nil
    ) {
        if CurioPrivacyPolicy.shared.isOfflineModeEnabled {
            pendingWebImageFieldID = field.id
            pendingWebImageSlotIndex = slotIndex
            pendingWebImageScope = scope
            showWebImageOfflinePrompt = true
        } else {
            webImageDiscoverySlotIndex = slotIndex
            webImageDiscoveryScope = scope
            webImageDiscoveryFieldID = field.id
        }
    }

    private func imageSearchMenuButton(
        for field: FieldDefinition,
        slotIndex: Int? = nil,
        prominentRowStyle: Bool = false
    ) -> some View {
        Menu {
            Section("Search Image Source") {
                ForEach(WebImageSearchScope.allCases) { scope in
                    Button {
                        openEditorWebImageSearch(for: field, slotIndex: slotIndex, scope: scope)
                    } label: {
                        Label(scope.displayName, systemImage: scope.symbolName)
                    }
                }
            }
        } label: {
            if prominentRowStyle {
                HStack(spacing: 6) {
                    Image(systemName: "sparkle.magnifyingglass")
                        .font(.system(size: 14))
                    Text("Search Web…")
                        .font(.system(size: 13.5, weight: .medium))
                }
                .foregroundStyle(Color.accentColor)
                .padding(.vertical, 18)
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle())
            } else {
                HStack(spacing: 4) {
                    Image(systemName: "sparkle.magnifyingglass")
                        .font(.system(size: 11, weight: .semibold))
                    Text("Search Web…")
                        .font(.system(size: 12, weight: .medium))
                }
            }
        }
    }

    private func imageEditorCard(field: FieldDefinition) -> some View {
        let currentVal = session.draftDocument.values[field.id] ?? .empty
        let colFields = store.fieldsByCollection[session.collectionID] ?? []
        let primaryCoverID = (colFields.first(where: \.isCoverImage) ?? colFields.first(where: { $0.kind == .image }))?.id
        let isCoverLoading = isDownloadingAutoFillCover && field.id == primaryCoverID

        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                CurioSectionHeader(field.name)
                if isCoverLoading {
                    HStack(spacing: 5) {
                        ProgressView()
                            .controlSize(.mini)
                        Text("Fetching cover…")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
                if field.configuration.allowWebImageSearch {
                    Menu {
                        Section("Which search would you like to use?") {
                            ForEach(WebImageSearchScope.allCases) { scope in
                                Button {
                                    openEditorWebImageSearch(for: field, scope: scope)
                                } label: {
                                    Label(scope.displayName, systemImage: scope.symbolName)
                                }
                            }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "sparkle.magnifyingglass")
                                .font(.system(size: 11, weight: .semibold))
                            Text("Find Image…")
                                .font(.system(size: 12, weight: .medium))
                        }
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                }
            }

            CurioFormCard {
                if case .media(let mediaRef) = currentVal {
                    VStack(spacing: 10) {
                        ZStack(alignment: .bottomTrailing) {
                            VaultFittedImagePreview(
                                mediaRef: mediaRef,
                                vault: store.mediaVault,
                                preferOriginal: false,
                                maxWidth: 168,
                                maxHeight: 156,
                                cornerRadius: 10
                            )

                            Button {
                                session.draftDocument.values.removeValue(forKey: field.id)
                            } label: {
                                Image(systemName: "xmark")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(.white)
                                    .frame(width: 22, height: 22)
                                    .background(Color.black.opacity(0.68), in: Circle())
                            }
                            .buttonStyle(.plain)
                            .padding(6)
                            .accessibilityLabel("Remove \(field.name)")
                        }

                        HStack(spacing: 8) {
                            Button("Choose File…") {
                                activeImagePickerFieldID = field.id
                                showImageImporter = true
                            }
                            .curioPillButton(compact: true)

                            if field.configuration.allowWebImageSearch {
                                Button("Find Image…") {
                                    openEditorWebImageSearch(for: field, scope: nil)
                                }
                                .curioPillButton(compact: true)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                } else {
                    HStack(spacing: 12) {
                        Button {
                            activeImagePickerFieldID = field.id
                            showImageImporter = true
                        } label: {
                            HStack(spacing: 7) {
                                Image(systemName: "photo.badge.plus")
                                    .font(.system(size: 14))
                                Text("Choose \(field.name)…")
                                    .font(.system(size: 13.5, weight: .medium))
                            }
                            .foregroundStyle(Color.accentColor)
                            .padding(.vertical, 18)
                            .frame(maxWidth: .infinity)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        if field.configuration.allowWebImageSearch {
                            Divider()
                                .frame(height: 28)

                            Button {
                                openEditorWebImageSearch(for: field, scope: nil)
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: "sparkle.magnifyingglass")
                                        .font(.system(size: 14))
                                    Text("Find Image…")
                                        .font(.system(size: 13.5, weight: .medium))
                                }
                                .foregroundStyle(Color.accentColor)
                                .padding(.vertical, 18)
                                .frame(maxWidth: .infinity)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 8)
                }
            }
        }
    }

    // MARK: Value-Left / Caption-Right & Standardized Form Rows (`Netflix       Service`, `10       Amount`, `Duration       Month >`)

    @ViewBuilder
    private func editableFieldRow(field: FieldDefinition) -> some View {
        let currentVal = session.draftDocument.values[field.id] ?? .empty

        switch field.kind {
        case .text, .url, .email, .phone:
            CurioFormTextInputRow(
                field.name,
                text: Binding(
                    get: { currentVal.stringValue },
                    set: { session.draftDocument.values[field.id] = $0.isEmpty ? .empty : .text($0) }
                ),
                trailingCaption: field.name
            )

        case .multilineText:
            VStack(alignment: .leading, spacing: 6) {
                Text(field.name)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
                TextField(
                    "",
                    text: Binding(
                        get: { currentVal.stringValue },
                        set: { session.draftDocument.values[field.id] = $0.isEmpty ? .empty : .text($0) }
                    ),
                    prompt: Text("Enter \(field.name.lowercased())…").foregroundStyle(.secondary.opacity(0.55)),
                    axis: .vertical
                )
                .lineLimit(3...7)
                .textFieldStyle(.plain)
                .font(.system(size: 13.5))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, CurioFormMetrics.rowLeadingPadding)
            .padding(.trailing, CurioFormMetrics.rowTrailingPadding)
            .padding(.vertical, 11)

        case .codeBlock:
            CurioCodeBlockEditorCard(
                title: field.name,
                configuredLanguage: field.configuration.codeLanguage,
                showLineNumbers: field.configuration.showCodeLineNumbers,
                rawText: Binding(
                    get: { currentVal.stringValue },
                    set: { session.draftDocument.values[field.id] = $0.isEmpty ? .empty : .text($0) }
                )
            )
            .padding(.horizontal, 12)
            .padding(.vertical, 10)

        case .integer:
            CurioFormTextInputRow(
                "0",
                text: Binding(
                    get: {
                        if let raw = numericDrafts[field.id] { return raw }
                        if case .integer(let i) = currentVal { return String(i) }
                        return ""
                    },
                    set: { str in
                        numericDrafts[field.id] = str
                        let t = str.trimmingCharacters(in: .whitespaces)
                        if let i = Int64(t) {
                            session.draftDocument.values[field.id] = .integer(i)
                        } else if t.isEmpty {
                            session.draftDocument.values.removeValue(forKey: field.id)
                        }
                    }
                ),
                trailingCaption: field.name
            )

        case .decimal, .currency, .timeInterval:
            CurioFormTextInputRow(
                "0",
                text: Binding(
                    get: {
                        if let raw = numericDrafts[field.id] { return raw }
                        if let n = currentVal.numericValue {
                            return n.truncatingRemainder(dividingBy: 1) == 0
                                ? String(Int64(n))
                                : String(n)
                        }
                        return ""
                    },
                    set: { str in
                        numericDrafts[field.id] = str
                        let cleaned = str.replacingOccurrences(of: "[^0-9.-]", with: "", options: .regularExpression)
                        if let d = Double(cleaned) {
                            session.draftDocument.values[field.id] = field.kind == .timeInterval ? .timeInterval(d) : .decimal(d)
                        } else if cleaned.isEmpty {
                            session.draftDocument.values.removeValue(forKey: field.id)
                        }
                    }
                ),
                trailingCaption: field.name
            )

        case .checkbox:
            CurioFormToggleRow(
                field.name,
                isOn: Binding(
                    get: {
                        if case .boolean(let b) = currentVal { return b }
                        return false
                    },
                    set: { session.draftDocument.values[field.id] = .boolean($0) }
                )
            )

        case .rating:
            let stars: Int = {
                if case .integer(let i) = currentVal { return max(0, min(5, Int(i))) }
                return 0
            }()
            CurioFormControlRow(field.name, trailingInset: CurioFormMetrics.rowTrailingPadding) {
                HStack(spacing: 4) {
                    ForEach(1...5, id: \.self) { idx in
                        Button {
                            let next = (stars == idx) ? 0 : idx
                            session.draftDocument.values[field.id] = next == 0 ? .empty : .integer(Int64(next))
                        } label: {
                            Image(systemName: idx <= stars ? "star.fill" : "star")
                                .foregroundStyle(idx <= stars ? Color.orange : .secondary.opacity(0.4))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

        case .date:
            let hasDate: Bool = {
                if case .date = currentVal { return true }
                return false
            }()
            CurioFormControlRow(field.name, trailingInset: CurioFormMetrics.rowTrailingPadding) {
                HStack(spacing: 6) {
                    if hasDate {
                        DatePicker(
                            "",
                            selection: Binding(
                                get: {
                                    if case .date(let d) = currentVal { return d }
                                    return Date()
                                },
                                set: { session.draftDocument.values[field.id] = .date($0) }
                            ),
                            displayedComponents: .date
                        )
                        .labelsHidden()
                        Button {
                            session.draftDocument.values.removeValue(forKey: field.id)
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    } else {
                        Button("Set Date") {
                            session.draftDocument.values[field.id] = .date(Date())
                        }
                        .font(.system(size: 13))
                        .foregroundStyle(Color.accentColor)
                        .buttonStyle(.plain)
                    }
                }
            }

        case .select:
            let options = store.resolvedOptions(for: field)
            let selected = currentVal.stringValue
            let selectedColorHex = options.first(where: { $0.name == selected })?.colorHex
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(field.name)
                        .font(.system(size: 13.5))
                    Spacer(minLength: 12)
                    Menu {
                        Button("None") {
                            session.draftDocument.values.removeValue(forKey: field.id)
                        }
                        Divider()
                        ForEach(options) { opt in
                            Button {
                                session.draftDocument.values[field.id] = .select(opt.name)
                            } label: {
                                HStack {
                                    Text(opt.name)
                                    if opt.name == selected {
                                        Image(systemName: "checkmark")
                                    }
                                }
                            }
                        }
                        Divider()
                        Button("+ New Option…") {
                            showingQuickOptionFieldID = field.id
                        }
                    } label: {
                        HStack(spacing: 6) {
                            if let selectedColorHex, !selected.isEmpty {
                                Circle()
                                    .fill(Color(hex: selectedColorHex))
                                    .frame(width: 7.5, height: 7.5)
                            }
                            Text(selected.isEmpty ? "Select" : selected)
                                .font(.system(size: 13.5, weight: selected.isEmpty ? .regular : .medium))
                                .foregroundStyle(selected.isEmpty ? .secondary : .primary)
                            Image(systemName: "chevron.right")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(.tertiary)
                        }
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .fixedSize()
                }

                if showingQuickOptionFieldID == field.id {
                    HStack(spacing: 6) {
                        TextField(
                            "",
                            text: Binding(
                                get: { quickOptionDrafts[field.id] ?? "" },
                                set: { quickOptionDrafts[field.id] = $0 }
                            ),
                            prompt: Text("New list item name…").foregroundStyle(.secondary.opacity(0.55))
                        )
                        .textFieldStyle(.plain)
                        .font(.system(size: 12.5))
                        .onSubmit {
                            addQuickOptionAndSelect(for: field, selectAsMulti: false)
                        }
                        Button("Add") {
                            addQuickOptionAndSelect(for: field, selectAsMulti: false)
                        }
                        .controlSize(.mini)
                        Button("Cancel") {
                            showingQuickOptionFieldID = nil
                        }
                        .controlSize(.mini)
                    }
                    .padding(.top, 2)
                }
            }
            .frame(maxWidth: .infinity, minHeight: CurioFormMetrics.rowMinHeight, alignment: .leading)
            .padding(.leading, CurioFormMetrics.rowLeadingPadding)
            .padding(.trailing, CurioFormMetrics.rowTrailingPadding)
            .padding(.vertical, CurioFormMetrics.rowVerticalPadding)

        case .multiSelect:
            let options = store.resolvedOptions(for: field)
            let currentTags: [String] = {
                if case .multiSelect(let arr) = currentVal { return arr }
                return []
            }()
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(field.name)
                        .font(.system(size: 13.5))
                    Spacer(minLength: 12)
                    Button {
                        showingQuickOptionFieldID = (showingQuickOptionFieldID == field.id) ? nil : field.id
                    } label: {
                        Label("Add Item", systemImage: "plus")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(Color.accentColor)
                    }
                    .buttonStyle(.plain)
                }

                CurioWrappingFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                    ForEach(options) { opt in
                        let active = currentTags.contains(opt.name)
                        Button {
                            var next = currentTags
                            if let i = next.firstIndex(of: opt.name) {
                                next.remove(at: i)
                            } else {
                                next.append(opt.name)
                            }
                            session.draftDocument.values[field.id] = next.isEmpty ? .empty : .multiSelect(next)
                        } label: {
                            HStack(spacing: 5) {
                                if active {
                                    Image(systemName: "checkmark")
                                        .font(.system(size: 9.5, weight: .bold))
                                } else {
                                    Circle()
                                        .fill(Color(hex: opt.colorHex))
                                        .frame(width: 5.5, height: 5.5)
                                }
                                Text(opt.name)
                                    .font(.system(size: 12, weight: .medium))
                            }
                            .foregroundStyle(active ? .white : Color(hex: opt.colorHex))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(
                                Capsule().fill(active ? Color(hex: opt.colorHex) : Color(hex: opt.colorHex).opacity(0.14))
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }

                if showingQuickOptionFieldID == field.id {
                    HStack(spacing: 6) {
                        TextField(
                            "",
                            text: Binding(
                                get: { quickOptionDrafts[field.id] ?? "" },
                                set: { quickOptionDrafts[field.id] = $0 }
                            ),
                            prompt: Text("New tag / set item…").foregroundStyle(.secondary.opacity(0.55))
                        )
                        .textFieldStyle(.plain)
                        .font(.system(size: 12.5))
                        .onSubmit {
                            addQuickOptionAndSelect(for: field, selectAsMulti: true)
                        }
                        Button("Add") {
                            addQuickOptionAndSelect(for: field, selectAsMulti: true)
                        }
                        .controlSize(.mini)
                    }
                    .padding(.top, 2)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, CurioFormMetrics.rowLeadingPadding)
            .padding(.trailing, CurioFormMetrics.rowTrailingPadding)
            .padding(.vertical, 10)

        case .color:
            CurioFormControlRow(field.name, trailingInset: CurioFormMetrics.rowTrailingPadding) {
                ColorPicker(
                    "",
                    selection: Binding(
                        get: { Color(hex: currentVal.stringValue.isEmpty ? "#007AFF" : currentVal.stringValue) },
                        set: { session.draftDocument.values[field.id] = .color($0.toHexString()) }
                    ),
                    supportsOpacity: false
                )
                .labelsHidden()
            }

        case .secret:
            HStack(spacing: 12) {
                SecureField(
                    "",
                    text: Binding(
                        get: { secretDrafts[field.id] ?? "" },
                        set: { secretDrafts[field.id] = $0 }
                    ),
                    prompt: Text(currentVal.isEmpty ? "Enter secret…" : "•••••••• (enter to replace)")
                        .foregroundStyle(.secondary.opacity(0.55))
                )
                .textFieldStyle(.plain)
                .font(.system(size: 13.5))

                Text(field.name)
                    .font(.system(size: 12.5))
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, minHeight: CurioFormMetrics.rowMinHeight, alignment: .leading)
            .padding(.leading, CurioFormMetrics.rowLeadingPadding)
            .padding(.trailing, CurioFormMetrics.rowTrailingPadding)
            .padding(.vertical, CurioFormMetrics.rowVerticalPadding)

        case .documentReference:
            let targetColID = field.configuration.targetCollectionID ?? session.collectionID
            let targetCol = store.collections.first(where: { $0.id == targetColID })
            let targetFields = store.fieldsByCollection[targetColID] ?? []
            let selectedID: UUID? = {
                if case .documentRef(let id) = currentVal { return id }
                return nil
            }()
            let selectedDoc = selectedID.flatMap { store.documentsByID[$0] }

            CurioFormControlRow(field.name, trailingInset: CurioFormMetrics.rowTrailingPadding) {
                HStack(spacing: 8) {
                    if selectedDoc != nil {
                        Button {
                            session.draftDocument.values.removeValue(forKey: field.id)
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 12.5))
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                        .help("Clear linked document")
                    }

                    Button {
                        activeLinkPopoverFieldID = field.id
                    } label: {
                        HStack(spacing: 5) {
                            if let targetCol, selectedDoc != nil {
                                Image(systemName: targetCol.iconName)
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(Color(hex: targetCol.accentHex))
                            }
                            Text(selectedDoc?.primaryTitle(fields: targetFields) ?? "Choose \(targetCol?.name ?? "Document")…")
                                .font(.system(size: 13, weight: selectedDoc != nil ? .medium : .regular))
                                .foregroundStyle(selectedDoc != nil ? Color.primary : Color.accentColor)
                                .lineLimit(1)
                            Image(systemName: "chevron.up.chevron.down")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(.tertiary)
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4.5)
                        .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .popover(
                        isPresented: Binding(
                            get: { activeLinkPopoverFieldID == field.id },
                            set: { if !$0 && activeLinkPopoverFieldID == field.id { activeLinkPopoverFieldID = nil } }
                        ),
                        arrowEdge: .bottom
                    ) {
                        CurioDocumentLinkPickerPopover(
                            store: store,
                            targetCollectionID: targetColID,
                            excludingDocumentID: session.draftDocument.id,
                            allowsMultiple: false,
                            selectedIDs: selectedID.map { [$0] } ?? [],
                            onUpdateIDs: { ids in
                                if let first = ids.first {
                                    session.draftDocument.values[field.id] = .documentRef(first)
                                } else {
                                    session.draftDocument.values.removeValue(forKey: field.id)
                                }
                                activeLinkPopoverFieldID = nil
                            }
                        )
                    }
                }
            }

        case .documents:
            let targetColID = field.configuration.targetCollectionID ?? session.collectionID
            let targetCol = store.collections.first(where: { $0.id == targetColID })
            let targetFields = store.fieldsByCollection[targetColID] ?? []
            let linkedIDs: [UUID] = {
                if case .documentRefs(let ids) = currentVal { return ids }
                return []
            }()
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(field.name)
                        .font(.system(size: 13.5))
                    Spacer(minLength: 12)
                    Button {
                        activeLinkPopoverFieldID = field.id
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "plus.circle.fill")
                                .font(.system(size: 12))
                            Text("Link \(targetCol?.name ?? "Documents")…")
                                .font(.system(size: 12.5, weight: .medium))
                        }
                        .foregroundStyle(Color.accentColor)
                    }
                    .buttonStyle(.plain)
                    .popover(
                        isPresented: Binding(
                            get: { activeLinkPopoverFieldID == field.id },
                            set: { if !$0 && activeLinkPopoverFieldID == field.id { activeLinkPopoverFieldID = nil } }
                        ),
                        arrowEdge: .bottom
                    ) {
                        CurioDocumentLinkPickerPopover(
                            store: store,
                            targetCollectionID: targetColID,
                            excludingDocumentID: session.draftDocument.id,
                            allowsMultiple: true,
                            selectedIDs: linkedIDs,
                            onUpdateIDs: { ids in
                                session.draftDocument.values[field.id] = ids.isEmpty ? .empty : .documentRefs(ids)
                            }
                        )
                    }
                }

                let resolvedLinkedDocs = linkedIDs.compactMap { store.documentsByID[$0] }
                if !resolvedLinkedDocs.isEmpty {
                    VStack(spacing: 5) {
                        ForEach(resolvedLinkedDocs) { doc in
                            HStack(spacing: 7) {
                                if let targetCol {
                                    Image(systemName: targetCol.iconName)
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundStyle(Color(hex: targetCol.accentHex))
                                }
                                Text(doc.primaryTitle(fields: targetFields))
                                    .font(.system(size: 12.5, weight: .medium))
                                    .lineLimit(1)
                                Spacer()
                                Text(doc.shortID)
                                    .font(.system(size: 10.5, design: .monospaced))
                                    .foregroundStyle(.tertiary)
                                Button {
                                    let next = linkedIDs.filter { $0 != doc.id }
                                    session.draftDocument.values[field.id] = next.isEmpty ? .empty : .documentRefs(next)
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .foregroundStyle(.secondary)
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5.5)
                            .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, minHeight: CurioFormMetrics.rowMinHeight, alignment: .leading)
            .padding(.leading, CurioFormMetrics.rowLeadingPadding)
            .padding(.trailing, CurioFormMetrics.rowTrailingPadding)
            .padding(.vertical, 10)

        default:
            EmptyView()
        }
    }

    private func addQuickOptionAndSelect(for field: FieldDefinition, selectAsMulti: Bool) {
        let trimmed = (quickOptionDrafts[field.id] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        let existingOpts = store.resolvedOptions(for: field)
        if !existingOpts.contains(where: { $0.name.caseInsensitiveCompare(trimmed) == .orderedSame }) {
            let paletteHex = CurioColorPalette.dropdownPresets[existingOpts.count % CurioColorPalette.dropdownPresets.count].hex
            if let sharedID = field.configuration.sharedPicklistID,
               var shared = store.picklists.first(where: { $0.id == sharedID }) {
                shared.options.append(PicklistOption(name: trimmed, colorHex: paletteHex, sortOrder: shared.options.count))
                store.savePicklist(shared)
            } else if var updatedField = (store.fieldsByCollection[field.collectionID] ?? []).first(where: { $0.id == field.id }) {
                updatedField.configuration.inlineOptions.append(
                    PicklistOption(name: trimmed, colorHex: paletteHex, sortOrder: updatedField.configuration.inlineOptions.count)
                )
                store.saveField(updatedField)
            }
        }

        if selectAsMulti {
            var current: [String] = {
                if case .multiSelect(let arr) = session.draftDocument.values[field.id] { return arr }
                return []
            }()
            if !current.contains(trimmed) {
                current.append(trimmed)
            }
            session.draftDocument.values[field.id] = .multiSelect(current)
        } else {
            session.draftDocument.values[field.id] = .select(trimmed)
        }

        quickOptionDrafts[field.id] = ""
        showingQuickOptionFieldID = nil
    }

    private func resolvedAutoFillCategory(for col: CollectionSchema) -> CatalogCategory {
        if let override = autoFillCategoryOverride {
            return override
        }
        if col.autoFillEnabled {
            return col.catalogCategory
        }
        let lower = col.name.lowercased()
        if lower.contains("movie") || lower.contains("film") || lower.contains("imdb") || lower.contains("tv") || lower.contains("show") || lower.contains("cinema") {
            return .moviesAndTV
        }
        if lower.contains("book") || lower.contains("read") || lower.contains("library") {
            return .books
        }
        if lower.contains("vinyl") || lower.contains("music") || lower.contains("album") || lower.contains("record") {
            return .musicAndVinyl
        }
        if lower.contains("game") {
            return .videoGames
        }
        return col.catalogCategory
    }

    private func performCatalogLookup(for col: CollectionSchema) {
        let q = autoFillQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        if CurioPrivacyPolicy.shared.isOfflineModeEnabled {
            showLocalAutoFillConsent = true
            return
        }
        executeCatalogLookup(for: col)
    }

    private func executeCatalogLookup(for col: CollectionSchema) {
        let q = autoFillQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        let activeCategory = resolvedAutoFillCategory(for: col)
        isSearchingCatalog = true
        Task {
            do {
                let items = try await store.catalogService.search(
                    query: q,
                    category: activeCategory,
                    customConfig: col.customCatalogConfig
                )
                autoFillResults = items
            } catch {
                store.alertBannerMessage = error.localizedDescription
                autoFillResults = []
            }
            isSearchingCatalog = false
        }
    }

    private func applyAutoFillResult(_ item: CatalogSearchItem, in col: CollectionSchema) {
        var fields = store.fieldsByCollection[col.id] ?? []
        let activeCategory = resolvedAutoFillCategory(for: col)

        // Ensure collection has a Cover `.image` field if this catalog item includes artwork
        if item.artworkURL != nil, !fields.contains(where: { $0.isCoverImage || $0.kind == .image }) {
            let newCover = FieldDefinition(
                collectionID: col.id,
                name: "Cover",
                kind: .image,
                sortOrder: fields.count,
                isCoverImage: true,
                showInTable: false
            )
            store.saveField(newCover)
            fields = store.fieldsByCollection[col.id] ?? []
        }

        // Populate text/numeric/URL fields immediately for instant feedback
        numericDrafts.removeAll()
        groupNumericDrafts.removeAll()
        session.draftDocument.values = CatalogService.applyCatalogItem(
            item,
            coverMedia: nil,
            to: fields,
            existingValues: session.draftDocument.values
        )
        showInlineAutoFillSearch = false

        // Download & ingest cover/poster artwork (with automatic fallback to WebImageDiscoveryService)
        isDownloadingAutoFillCover = true
        Task { @MainActor in
            defer { isDownloadingAutoFillCover = false }
            let encKey = col.isLocked ? (try? store.vaultKeyManager.resolveOrCreateActiveKey()) : nil
            if let downloadedCover = await store.catalogService.resolveAndIngestArtwork(
                for: item,
                category: activeCategory,
                into: store.mediaVault,
                encryptionKey: encKey
            ) {
                let currentFields = store.fieldsByCollection[col.id] ?? fields
                if let targetCover = currentFields.first(where: \.isCoverImage) ?? currentFields.first(where: { $0.kind == .image }) {
                    session.draftDocument.values[targetCover.id] = .media(downloadedCover)
                }
            }
        }
    }

    private func commitAndSave() {
        // Encrypt any newly typed scalar secret drafts with AES-256-GCM + AAD
        for (fieldID, plain) in secretDrafts where !plain.isEmpty {
            if let env = try? store.cipher.encrypt(
                plaintext: plain,
                collectionID: session.collectionID,
                fieldID: fieldID
            ) {
                session.draftDocument.values[fieldID] = .secret(env)
            }
        }

        // Encrypt any newly typed group-slot secret drafts & normalize group values
        let colFields = store.fieldsByCollection[session.collectionID] ?? []
        for grpField in colFields where grpField.kind == .group {
            var items = grpField.normalizedGroupItems(from: session.draftDocument.values[grpField.id])
            if (grpField.configuration.groupItemKind ?? .text) == .secret {
                for idx in items.indices {
                    let key = "\(grpField.id.uuidString):\(idx)"
                    if let plain = groupSecretDrafts[key], !plain.isEmpty,
                       let env = try? store.cipher.encrypt(
                           plaintext: plain,
                           collectionID: session.collectionID,
                           fieldID: grpField.id
                       ) {
                        items[idx] = .secret(env)
                    }
                }
            }
            if items.allSatisfy(\.isEmpty) {
                session.draftDocument.values.removeValue(forKey: grpField.id)
            } else {
                session.draftDocument.values[grpField.id] = .group(items)
            }
        }

        if store.commitDocumentEditorSession(session, clearSessionImmediately: false) {
            dismiss()
        }
    }

    // MARK: `Group` Field Editor Card (Supports Both `.fixedCount` & `.dynamic` Across All 18 Item Kinds!)

    private func groupEditorCard(field: FieldDefinition) -> some View {
        let itemKind = field.configuration.groupItemKind ?? .text
        let isFixed = field.configuration.groupRepeatMode == .fixedCount
        let items = field.normalizedGroupItems(from: session.draftDocument.values[field.id])

        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                CurioSectionHeader(field.name)
                Spacer()
                if isFixed {
                    Text("\(items.count) \(items.count == 1 ? "field" : "fields")")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(.secondary)
                } else {
                    Button {
                        withAnimation(.snappy(duration: 0.2, extraBounce: 0)) {
                            appendDynamicGroupSlot(for: field)
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "plus")
                                .font(.system(size: 10.5, weight: .bold))
                            Text("Add \(field.groupSingularItemLabel)")
                                .font(.system(size: 12, weight: .medium))
                        }
                    }
                    .curioPillButton(compact: true)
                }
            }

            CurioFormCard {
                if items.isEmpty {
                    Button {
                        withAnimation(.snappy(duration: 0.2, extraBounce: 0)) {
                            appendDynamicGroupSlot(for: field)
                        }
                    } label: {
                        HStack(spacing: 7) {
                            Image(systemName: "plus.circle.fill")
                                .font(.system(size: 13.5))
                            Text("Add \(field.groupSingularItemLabel)")
                                .font(.system(size: 13.5, weight: .medium))
                            Spacer()
                        }
                        .foregroundStyle(Color.accentColor)
                        .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                        .frame(maxWidth: .infinity, minHeight: CurioFormMetrics.rowMinHeight)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                } else {
                    ForEach(Array(items.enumerated()), id: \.offset) { slotIndex, slotValue in
                        HStack(alignment: .center, spacing: 8) {
                            Text("#\(slotIndex + 1)")
                                .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color.primary.opacity(0.055), in: Capsule())

                            groupSlotInputControl(
                                field: field,
                                itemKind: itemKind,
                                slotIndex: slotIndex,
                                slotValue: slotValue
                            )

                            if !isFixed {
                                HStack(spacing: 4) {
                                    if items.count > 1 {
                                        Button {
                                            moveDynamicGroupSlot(field: field, from: slotIndex, delta: -1)
                                        } label: {
                                            Image(systemName: "chevron.up")
                                                .font(.system(size: 10, weight: .semibold))
                                                .foregroundStyle(.secondary)
                                                .frame(width: 18, height: 18)
                                        }
                                        .buttonStyle(.plain)
                                        .disabled(slotIndex == 0)

                                        Button {
                                            moveDynamicGroupSlot(field: field, from: slotIndex, delta: 1)
                                        } label: {
                                            Image(systemName: "chevron.down")
                                                .font(.system(size: 10, weight: .semibold))
                                                .foregroundStyle(.secondary)
                                                .frame(width: 18, height: 18)
                                        }
                                        .buttonStyle(.plain)
                                        .disabled(slotIndex == items.count - 1)
                                    }

                                    Button {
                                        withAnimation(.snappy(duration: 0.2, extraBounce: 0)) {
                                            removeDynamicGroupSlot(field: field, at: slotIndex)
                                        }
                                    } label: {
                                        Image(systemName: "minus.circle.fill")
                                            .font(.system(size: 13))
                                            .foregroundStyle(.secondary)
                                    }
                                    .buttonStyle(.plain)
                                    .help("Remove \(field.groupSingularItemLabel) #\(slotIndex + 1)")
                                }
                            }
                        }
                        .padding(.leading, CurioFormMetrics.rowLeadingPadding)
                        .padding(.trailing, CurioFormMetrics.rowTrailingPadding)
                        .padding(.vertical, 8)
                        .frame(maxWidth: .infinity, minHeight: CurioFormMetrics.rowMinHeight)

                        if slotIndex < items.count - 1 {
                            CurioFormDivider()
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func groupSlotInputControl(
        field: FieldDefinition,
        itemKind: FieldKind,
        slotIndex: Int,
        slotValue: FieldValue
    ) -> some View {
        let itemLabel = "\(field.groupSingularItemLabel) #\(slotIndex + 1)"

        switch itemKind {
        case .text, .url, .email, .phone:
            TextField(
                "",
                text: Binding(
                    get: { slotValue.stringValue },
                    set: { setGroupSlotValue(field: field, slotIndex: slotIndex, value: $0.isEmpty ? .empty : .text($0)) }
                ),
                prompt: Text(itemLabel).foregroundStyle(.secondary.opacity(0.55))
            )
            .textFieldStyle(.plain)
            .font(.system(size: 13.5))
            .frame(maxWidth: .infinity)

        case .multilineText, .codeBlock:
            TextField(
                "",
                text: Binding(
                    get: { slotValue.stringValue },
                    set: { setGroupSlotValue(field: field, slotIndex: slotIndex, value: $0.isEmpty ? .empty : .text($0)) }
                ),
                prompt: Text(itemLabel).foregroundStyle(.secondary.opacity(0.55)),
                axis: .vertical
            )
            .lineLimit(2...5)
            .textFieldStyle(.plain)
            .font(itemKind == .codeBlock ? .system(size: 12.5, design: .monospaced) : .system(size: 13.5))
            .frame(maxWidth: .infinity)

        case .integer:
            let numKey = "\(field.id.uuidString):\(slotIndex)"
            TextField(
                "",
                text: Binding(
                    get: {
                        if let raw = groupNumericDrafts[numKey] { return raw }
                        if case .integer(let i) = slotValue { return String(i) }
                        return ""
                    },
                    set: { str in
                        groupNumericDrafts[numKey] = str
                        let t = str.trimmingCharacters(in: .whitespaces)
                        if let i = Int64(t) {
                            setGroupSlotValue(field: field, slotIndex: slotIndex, value: .integer(i))
                        } else if t.isEmpty {
                            setGroupSlotValue(field: field, slotIndex: slotIndex, value: .empty)
                        }
                    }
                ),
                prompt: Text("0").foregroundStyle(.secondary.opacity(0.55))
            )
            .textFieldStyle(.plain)
            .font(.system(size: 13.5))
            .frame(maxWidth: .infinity)

        case .decimal, .currency, .timeInterval:
            let numKey = "\(field.id.uuidString):\(slotIndex)"
            HStack(spacing: 6) {
                TextField(
                    "",
                    text: Binding(
                        get: {
                            if let raw = groupNumericDrafts[numKey] { return raw }
                            if let n = slotValue.numericValue {
                                return n.truncatingRemainder(dividingBy: 1) == 0
                                    ? String(Int64(n))
                                    : String(n)
                            }
                            return ""
                        },
                        set: { str in
                            groupNumericDrafts[numKey] = str
                            let cleaned = str.replacingOccurrences(of: "[^0-9.-]", with: "", options: .regularExpression)
                            if let d = Double(cleaned) {
                                setGroupSlotValue(
                                    field: field,
                                    slotIndex: slotIndex,
                                    value: itemKind == .timeInterval ? .timeInterval(d) : .decimal(d)
                                )
                            } else if cleaned.isEmpty {
                                setGroupSlotValue(field: field, slotIndex: slotIndex, value: .empty)
                            }
                        }
                    ),
                    prompt: Text("0").foregroundStyle(.secondary.opacity(0.55))
                )
                .textFieldStyle(.plain)
                .font(.system(size: 13.5))

                if itemKind == .currency {
                    Text(field.configuration.currencyCode ?? "USD")
                        .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity)

        case .checkbox:
            HStack {
                Text(itemLabel)
                    .font(.system(size: 13))
                    .foregroundStyle(.primary)
                Spacer()
                Toggle(
                    "",
                    isOn: Binding(
                        get: {
                            if case .boolean(let b) = slotValue { return b }
                            return false
                        },
                        set: { setGroupSlotValue(field: field, slotIndex: slotIndex, value: .boolean($0)) }
                    )
                )
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
            }

        case .rating:
            let stars: Int = {
                if case .integer(let i) = slotValue { return max(0, min(5, Int(i))) }
                return 0
            }()
            HStack(spacing: 4) {
                ForEach(1...5, id: \.self) { idx in
                    Button {
                        let next = (stars == idx) ? 0 : idx
                        setGroupSlotValue(field: field, slotIndex: slotIndex, value: next == 0 ? .empty : .integer(Int64(next)))
                    } label: {
                        Image(systemName: idx <= stars ? "star.fill" : "star")
                            .foregroundStyle(idx <= stars ? Color.orange : .secondary.opacity(0.4))
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
            }

        case .date:
            let hasDate: Bool = {
                if case .date = slotValue { return true }
                return false
            }()
            HStack(spacing: 6) {
                if hasDate {
                    DatePicker(
                        "",
                        selection: Binding(
                            get: {
                                if case .date(let d) = slotValue { return d }
                                return Date()
                            },
                            set: { setGroupSlotValue(field: field, slotIndex: slotIndex, value: .date($0)) }
                        ),
                        displayedComponents: .date
                    )
                    .labelsHidden()

                    Button {
                        setGroupSlotValue(field: field, slotIndex: slotIndex, value: .empty)
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                } else {
                    Button("Set Date") {
                        setGroupSlotValue(field: field, slotIndex: slotIndex, value: .date(Date()))
                    }
                    .font(.system(size: 13))
                    .foregroundStyle(Color.accentColor)
                    .buttonStyle(.plain)
                }
                Spacer()
            }

        case .select:
            let options = store.resolvedOptions(for: field)
            let selected = slotValue.stringValue
            let selectedHex = options.first(where: { $0.name == selected })?.colorHex
            HStack {
                Menu {
                    Button("None") {
                        setGroupSlotValue(field: field, slotIndex: slotIndex, value: .empty)
                    }
                    Divider()
                    ForEach(options) { opt in
                        Button {
                            setGroupSlotValue(field: field, slotIndex: slotIndex, value: .select(opt.name))
                        } label: {
                            HStack {
                                Text(opt.name)
                                if opt.name == selected {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 6) {
                        if let selectedHex, !selected.isEmpty {
                            Circle()
                                .fill(Color(hex: selectedHex))
                                .frame(width: 7.5, height: 7.5)
                        }
                        Text(selected.isEmpty ? "Select \(field.groupSingularItemLabel)…" : selected)
                            .font(.system(size: 13, weight: selected.isEmpty ? .regular : .medium))
                            .foregroundStyle(selected.isEmpty ? .secondary : .primary)
                        Image(systemName: "chevron.up.chevron.down")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(.tertiary)
                    }
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                Spacer()
            }

        case .multiSelect:
            let options = store.resolvedOptions(for: field)
            let currentTags: [String] = {
                if case .multiSelect(let arr) = slotValue { return arr }
                return []
            }()
            CurioWrappingFlowLayout(horizontalSpacing: 5, verticalSpacing: 5) {
                ForEach(options) { opt in
                    let active = currentTags.contains(opt.name)
                    Button {
                        var next = currentTags
                        if let i = next.firstIndex(of: opt.name) {
                            next.remove(at: i)
                        } else {
                            next.append(opt.name)
                        }
                        setGroupSlotValue(field: field, slotIndex: slotIndex, value: next.isEmpty ? .empty : .multiSelect(next))
                    } label: {
                        Text(opt.name)
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(active ? .white : Color(hex: opt.colorHex))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(
                                Capsule().fill(active ? Color(hex: opt.colorHex) : Color(hex: opt.colorHex).opacity(0.14))
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

        case .color:
            HStack(spacing: 8) {
                ColorPicker(
                    "",
                    selection: Binding(
                        get: { Color(hex: slotValue.stringValue.isEmpty ? "#007AFF" : slotValue.stringValue) },
                        set: { setGroupSlotValue(field: field, slotIndex: slotIndex, value: .color($0.toHexString())) }
                    ),
                    supportsOpacity: false
                )
                .labelsHidden()
                if !slotValue.stringValue.isEmpty {
                    Text(slotValue.stringValue.uppercased())
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }

        case .image:
            HStack(spacing: 8) {
                if case .media(let mediaRef) = slotValue {
                    VaultFittedImagePreview(
                        mediaRef: mediaRef,
                        vault: store.mediaVault,
                        preferOriginal: false,
                        maxWidth: 52,
                        maxHeight: 56,
                        cornerRadius: 7
                    )

                    Button {
                        setGroupSlotValue(field: field, slotIndex: slotIndex, value: .empty)
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }

                Button("Choose File…") {
                    activeImagePickerFieldID = field.id
                    activeGroupImageSlotIndex = slotIndex
                    showImageImporter = true
                }
                .curioPillButton(compact: true)

                if field.configuration.allowWebImageSearch {
                    Button("Find Image…") {
                        openEditorWebImageSearch(for: field, slotIndex: slotIndex, scope: nil)
                    }
                    .curioPillButton(compact: true)
                }

                Spacer()
            }

        case .secret:
            let secretKey = "\(field.id.uuidString):\(slotIndex)"
            SecureField(
                "",
                text: Binding(
                    get: { groupSecretDrafts[secretKey] ?? "" },
                    set: { groupSecretDrafts[secretKey] = $0 }
                ),
                prompt: Text(slotValue.isEmpty ? "Enter secret…" : "•••••••• (enter to replace)")
                    .foregroundStyle(.secondary.opacity(0.55))
            )
            .textFieldStyle(.plain)
            .font(.system(size: 13.5))
            .frame(maxWidth: .infinity)

        case .documentReference:
            let targetColID = field.configuration.targetCollectionID ?? session.collectionID
            let targetCol = store.collections.first(where: { $0.id == targetColID })
            let targetFields = store.fieldsByCollection[targetColID] ?? []
            let selectedID: UUID? = {
                if case .documentRef(let id) = slotValue { return id }
                return nil
            }()
            let selectedDoc = selectedID.flatMap { store.documentsByID[$0] }
            let popKey = "\(field.id.uuidString):\(slotIndex)"

            HStack(spacing: 6) {
                Button {
                    activeGroupLinkPopoverKey = popKey
                } label: {
                    HStack(spacing: 5) {
                        if let targetCol, selectedDoc != nil {
                            Image(systemName: targetCol.iconName)
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(Color(hex: targetCol.accentHex))
                        }
                        Text(selectedDoc?.primaryTitle(fields: targetFields) ?? "Choose \(targetCol?.name ?? "Document")…")
                            .font(.system(size: 13, weight: selectedDoc != nil ? .medium : .regular))
                            .foregroundStyle(selectedDoc != nil ? Color.primary : Color.accentColor)
                            .lineLimit(1)
                        Image(systemName: "chevron.up.chevron.down")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(.tertiary)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                }
                .buttonStyle(.plain)
                .popover(
                    isPresented: Binding(
                        get: { activeGroupLinkPopoverKey == popKey },
                        set: { if !$0 && activeGroupLinkPopoverKey == popKey { activeGroupLinkPopoverKey = nil } }
                    ),
                    arrowEdge: .bottom
                ) {
                    CurioDocumentLinkPickerPopover(
                        store: store,
                        targetCollectionID: targetColID,
                        excludingDocumentID: session.draftDocument.id,
                        allowsMultiple: false,
                        selectedIDs: selectedID.map { [$0] } ?? [],
                        onUpdateIDs: { ids in
                            setGroupSlotValue(
                                field: field,
                                slotIndex: slotIndex,
                                value: ids.first.map { .documentRef($0) } ?? .empty
                            )
                            activeGroupLinkPopoverKey = nil
                        }
                    )
                }

                if selectedDoc != nil {
                    Button {
                        setGroupSlotValue(field: field, slotIndex: slotIndex, value: .empty)
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }

                Spacer()
            }

        default:
            EmptyView()
        }
    }

    private func setGroupSlotValue(field: FieldDefinition, slotIndex: Int, value: FieldValue) {
        var items = field.normalizedGroupItems(from: session.draftDocument.values[field.id])
        guard items.indices.contains(slotIndex) else { return }
        items[slotIndex] = value
        session.draftDocument.values[field.id] = .group(items)
    }

    private func appendDynamicGroupSlot(for field: FieldDefinition) {
        var items = field.normalizedGroupItems(from: session.draftDocument.values[field.id])
        let seed: FieldValue = (field.configuration.groupItemKind == .checkbox) ? .boolean(false) : .empty
        items.append(seed)
        session.draftDocument.values[field.id] = .group(items)
    }

    private func removeDynamicGroupSlot(field: FieldDefinition, at index: Int) {
        var items = field.normalizedGroupItems(from: session.draftDocument.values[field.id])
        guard items.indices.contains(index) else { return }
        let oldCount = items.count
        items.remove(at: index)
        for idx in index..<oldCount {
            let curKey = "\(field.id.uuidString):\(idx)"
            let nextKey = "\(field.id.uuidString):\(idx + 1)"
            if (field.configuration.groupItemKind ?? .text) == .secret {
                groupSecretDrafts[curKey] = groupSecretDrafts[nextKey]
            }
            groupNumericDrafts[curKey] = groupNumericDrafts[nextKey]
        }
        groupSecretDrafts.removeValue(forKey: "\(field.id.uuidString):\(oldCount - 1)")
        groupNumericDrafts.removeValue(forKey: "\(field.id.uuidString):\(oldCount - 1)")
        if items.isEmpty {
            session.draftDocument.values.removeValue(forKey: field.id)
        } else {
            session.draftDocument.values[field.id] = .group(items)
        }
    }

    private func moveDynamicGroupSlot(field: FieldDefinition, from index: Int, delta: Int) {
        var items = field.normalizedGroupItems(from: session.draftDocument.values[field.id])
        let target = index + delta
        guard items.indices.contains(index), items.indices.contains(target) else { return }
        items.swapAt(index, target)
        let k1 = "\(field.id.uuidString):\(index)"
        let k2 = "\(field.id.uuidString):\(target)"
        if (field.configuration.groupItemKind ?? .text) == .secret {
            let tmp = groupSecretDrafts[k1]
            groupSecretDrafts[k1] = groupSecretDrafts[k2]
            groupSecretDrafts[k2] = tmp
        }
        let tmpNum = groupNumericDrafts[k1]
        groupNumericDrafts[k1] = groupNumericDrafts[k2]
        groupNumericDrafts[k2] = tmpNum
        session.draftDocument.values[field.id] = .group(items)
    }
}

/// Searchable & quick-create popover for linking `Document` (single) or `Documents` (multiple) records.
private struct CurioDocumentLinkPickerPopover: View {
    @Bindable var store: WorkspaceStore
    let targetCollectionID: UUID
    let excludingDocumentID: UUID
    let allowsMultiple: Bool
    let selectedIDs: [UUID]
    var onUpdateIDs: ([UUID]) -> Void

    @State private var searchText: String = ""

    var body: some View {
        let targetCol = store.collections.first(where: { $0.id == targetCollectionID })
        let targetFields = store.fieldsByCollection[targetCollectionID] ?? []
        let trimmed = searchText.trimmingCharacters(in: .whitespacesAndNewlines)

        let allCandidates: [DocumentRecord] = store.orderedDocumentIDs.compactMap { id in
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

        return VStack(alignment: .leading, spacing: 0) {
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
                    if !allowsMultiple && !selectedIDs.isEmpty {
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
                        .buttonStyle(.plain)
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
                            .buttonStyle(.plain)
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
                        .buttonStyle(.plain)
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

// MARK: - 4. `Lists` Manager Sheet (`Settings → Lists` & `⋯ → Lists`)

public struct ListsManagerSheet: View {
    @Bindable var store: WorkspaceStore
    @Environment(\.dismiss) private var dismiss
    @State private var selectedList: PicklistDefinition?
    @State private var newListName: String = ""
    @State private var newOptionName: String = ""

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
                        Image(systemName: "chevron.left")
                            .font(.system(size: 13, weight: .semibold))
                            .frame(width: 22, height: 22)
                    }
                    .curioGlassButton(shape: .circle)
                    .accessibilityLabel("Back to Lists")
                } else {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 11.5, weight: .semibold))
                            .frame(width: 22, height: 22)
                    }
                    .curioGlassButton(shape: .circle)
                    .accessibilityLabel("Close Lists")
                }
                Spacer()
                if let editing = selectedList {
                    Button("Save") {
                        store.savePicklist(editing)
                        selectedList = nil
                    }
                    .curioGlassButton(prominent: true)
                }
            }

            Text(selectedList?.name ?? "Lists")
                .font(.system(size: 14, weight: .semibold))
        }
        .padding(.horizontal, 20)
        .frame(height: 54)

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
                                    Button("Create") {
                                        let t = newListName.trimmingCharacters(in: .whitespaces)
                                        guard !t.isEmpty else { return }
                                        let created = PicklistDefinition(name: t, options: [])
                                        store.savePicklist(created)
                                        newListName = ""
                                        selectedList = created
                                    }
                                    .disabled(newListName.trimmingCharacters(in: .whitespaces).isEmpty)
                                    .controlSize(.small)
                                }
                                .frame(maxWidth: .infinity, minHeight: CurioFormMetrics.rowMinHeight)
                                .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                                .padding(.vertical, 8)
                            }

                            if store.picklists.isEmpty {
                                Text("Reusable Lists can be shared across List Item & Set fields in any collection.")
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
                                                    Text("\(list.options.count) items")
                                                        .font(.system(size: 12))
                                                        .foregroundStyle(.secondary)
                                                    Image(systemName: "chevron.right")
                                                        .font(.system(size: 11))
                                                        .foregroundStyle(.tertiary)
                                                }
                                                .contentShape(Rectangle())
                                            }
                                            .buttonStyle(.plain)

                                            Button {
                                                store.deletePicklist(list.id)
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
        .frame(width: 432, height: 490)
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
                            Image(systemName: "xmark")
                                .font(.system(size: 11.5, weight: .semibold))
                                .frame(width: 22, height: 22)
                        }
                        .curioGlassButton(shape: .circle)
                        .accessibilityLabel("Close Summary Settings")
                        Spacer()
                    }
                    Text("Summary")
                        .font(.system(size: 14, weight: .semibold))
                }
                .padding(.horizontal, 20)
                .frame(height: 54)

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
                                                Text("\(entry.function.displayName) • \(fName)")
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
                                    Picker("", selection: $newFieldID) {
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
                                    Picker("", selection: $newFunction) {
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
        .frame(width: 442, height: 530)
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
                Button("Cancel") { dismiss() }
                    .curioGlassButton()
                Spacer()
                Button("Save") {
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
                }
                .curioGlassButton(prominent: true)
            }
            Text("New view")
                .font(.system(size: 14, weight: .semibold))
        }
        .padding(.horizontal, 20)
        .frame(height: 54)

        return ScrollView {
            VStack(alignment: .leading, spacing: CurioFormMetrics.cardSpacing) {
                CurioFormCard {
                    CurioFormTextInputRow("View name", text: $name)
                        }

                        CurioFormCard {
                            CurioFormControlRow("Sort by") {
                                Picker("", selection: $sortFieldID) {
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
                                Picker("", selection: $matchAll) {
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
                                            Picker("", selection: $rules[idx].fieldID) {
                                                ForEach(fields) { f in
                                                    Text(f.name).tag(f.id)
                                                }
                                            }
                                            .labelsHidden()
                                            .frame(width: 120)

                                            Picker("", selection: $rules[idx].op) {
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
        .frame(width: 462, height: 480)
    }
}

// MARK: - 7. `Explorer` Sheet (`⋯ → Explorer` — Multi-Column Sortable Table, Gallery, Board & Swift Charts)

public struct CollectionExplorerSheet: View {
    @Bindable var store: WorkspaceStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @State private var customColumnWidths: [UUID: CGFloat] = [:]
    @State private var resizeDragStartWidth: CGFloat?
    @State private var hoveringDividerFieldID: UUID?

    public init(store: WorkspaceStore) {
        self.store = store
    }

    public var body: some View {
        let col = store.activeCollection
        let fields = store.activeFields.filter { $0.kind != .secret && !$0.configuration.isHiddenInDetail }
        let docs = store.visibleDocuments

        return VStack(spacing: 0) {
            HStack(spacing: 14) {
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11.5, weight: .semibold))
                        .frame(width: 22, height: 22)
                }
                .curioGlassButton(shape: .circle)
                .accessibilityLabel("Close Explorer")

                Text(col.map { "\($0.name) — Explorer" } ?? "Explorer")
                    .font(.system(size: 15, weight: .semibold))

                Spacer()

                Picker("View Layout", selection: $store.activeLayout) {
                    ForEach(ViewLayoutMode.allCases) { mode in
                        Label(mode.displayName, systemImage: mode.symbolName).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 330)

                Button {
                    store.beginNewDocumentSheet()
                } label: {
                    Label("New", systemImage: "plus")
                }
                .curioGlassButton(prominent: true)
                .accessibilityLabel("New Document")
            }
            .padding(.horizontal, 20)
            .frame(height: 58)

            if store.activeLayout == .table {
                Divider()
            }

            switch store.activeLayout {
            case .table:
                explorerTable(fields: fields.filter { $0.kind != .image }, docs: docs)
            case .grid:
                explorerGallery(fields: fields, docs: docs)
            case .kanban:
                explorerKanban(fields: fields, docs: docs)
            case .charts:
                CollectionChartsView(store: store)
            }
        }
        .frame(minWidth: 960, minHeight: 610)
    }

    private func resolvedColumnWidth(for field: FieldDefinition) -> CGFloat {
        customColumnWidths[field.id] ?? (field.isPrimaryTitle ? 225 : 160)
    }

    // MARK: macOS Multi-Column Table ("Lists and tables" HIG: clickable sort headers, resizable columns, alternating rows)

    private func explorerTable(fields: [FieldDefinition], docs: [DocumentRecord]) -> some View {
        ScrollView([.horizontal, .vertical]) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 0) {
                    ForEach(fields) { f in
                        let isSorted = (store.activeSortFieldID == f.id)
                        let width = resolvedColumnWidth(for: f)

                        HStack(spacing: 0) {
                            Button {
                                if store.activeSortFieldID == f.id {
                                    store.sortAscending.toggle()
                                } else {
                                    store.activeSortFieldID = f.id
                                    store.sortAscending = true
                                }
                            } label: {
                                HStack(spacing: 5) {
                                    Text(f.name)
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(isSorted ? .primary : .secondary)
                                        .lineLimit(1)
                                    Spacer(minLength: 4)
                                    if isSorted {
                                        Image(systemName: store.sortAscending ? "chevron.up" : "chevron.down")
                                            .font(.system(size: 10, weight: .bold))
                                            .foregroundStyle(Color.accentColor)
                                    }
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 9)
                                .frame(width: width - 5, alignment: .leading)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Sort by \(f.name)")

                            // Column resize drag handle (global coordinate space prevents local x-origin oscillation!)
                            Rectangle()
                                .fill(hoveringDividerFieldID == f.id ? Color.accentColor.opacity(0.45) : Color.primary.opacity(0.08))
                                .frame(width: hoveringDividerFieldID == f.id ? 2 : 1, height: 18)
                                .padding(.horizontal, 2.5)
                                .contentShape(Rectangle())
                                .onHover { hovering in
                                    if hovering && hoveringDividerFieldID != f.id {
                                        if hoveringDividerFieldID != nil { NSCursor.pop() }
                                        hoveringDividerFieldID = f.id
                                        NSCursor.resizeLeftRight.push()
                                    } else if !hovering && hoveringDividerFieldID == f.id {
                                        hoveringDividerFieldID = nil
                                        NSCursor.pop()
                                    }
                                }
                                .onDisappear {
                                    if hoveringDividerFieldID == f.id {
                                        hoveringDividerFieldID = nil
                                        NSCursor.pop()
                                    }
                                }
                                .gesture(
                                    DragGesture(minimumDistance: 1, coordinateSpace: .global)
                                        .onChanged { val in
                                            let base = resizeDragStartWidth ?? width
                                            if resizeDragStartWidth == nil {
                                                resizeDragStartWidth = base
                                            }
                                            let nextWidth = min(440, max(100, (base + val.translation.width).rounded(.toNearestOrEven)))
                                            if abs((customColumnWidths[f.id] ?? width) - nextWidth) >= 0.5 {
                                                var tx = Transaction()
                                                tx.disablesAnimations = true
                                                withTransaction(tx) {
                                                    customColumnWidths[f.id] = nextWidth
                                                }
                                            }
                                        }
                                        .onEnded { _ in
                                            resizeDragStartWidth = nil
                                        }
                                )
                        }
                        .frame(width: width)
                    }
                }
                .background(Color.primary.opacity(colorScheme == .dark ? 0.06 : 0.035))

                Divider()

                ForEach(Array(docs.enumerated()), id: \.element.id) { rowIndex, doc in
                    let selected = store.selectedDocumentIDs.contains(doc.id)
                    let zebraFill: Color = {
                        if selected { return Color.accentColor.opacity(0.16) }
                        return rowIndex.isMultiple(of: 2)
                            ? Color.clear
                            : Color.primary.opacity(colorScheme == .dark ? 0.03 : 0.02)
                    }()

                    HStack(spacing: 0) {
                        ForEach(fields) { f in
                            let ctx = store.formulaContext
                            let isVis = FormulaAndSummaryEngine.isFieldConditionallyVisible(
                                f,
                                on: doc,
                                collectionFields: store.activeFields,
                                context: ctx
                            )
                            Group {
                                if isVis,
                                   let linkedItems = store.resolvedLinkedDocumentItems(for: f, on: doc, context: ctx),
                                   !linkedItems.isEmpty {
                                    CurioRelatedDocumentLinksInlineView(
                                        items: linkedItems,
                                        fontSize: 13,
                                        fontWeight: .regular,
                                        allowMultipleLines: false,
                                        maxVisibleItems: 3
                                    ) { targetID in
                                        store.navigateToDocument(id: targetID)
                                        dismiss()
                                    }
                                } else {
                                    Text(isVis ? store.displayString(for: f, on: doc, context: ctx) : "")
                                        .font(.system(size: 13, weight: f.isPrimaryTitle ? .semibold : .regular))
                                        .lineLimit(1)
                                }
                            }
                            .frame(width: resolvedColumnWidth(for: f), alignment: .leading)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 9)
                        }
                    }
                    .background(zebraFill)
                    .contentShape(Rectangle())
                    .onTapGesture(count: 2) {
                        store.selectedDocumentIDs = [doc.id]
                        dismiss()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                            store.beginEditDocumentSheet(for: doc.id)
                        }
                    }
                    .onTapGesture {
                        store.selectedDocumentIDs = [doc.id]
                    }
                    Divider().opacity(0.35)
                }
            }
        }
        .curioFluidScroll(axes: [.horizontal, .vertical])
    }

    private func explorerGallery(fields: [FieldDefinition], docs: [DocumentRecord]) -> some View {
        let innerMediaRadius = CurioConcentricMetrics.innerRadius(
            outer: CurioConcentricMetrics.cardRadius,
            padding: 12,
            minimum: 8
        )

        return ScrollView {
            CurioAdaptiveCardsGridHost(
                minCardWidth: 196,
                minColumns: 2,
                maxColumns: 6,
                spacing: 14
            ) {
                ForEach(docs) { doc in
                    let ctx = store.formulaContext
                    let visibleFields = FormulaAndSummaryEngine.visibleFields(
                        in: store.activeFields,
                        on: doc,
                        context: ctx
                    )
                    let cover = doc.coverMedia(fields: visibleFields)
                    VStack(alignment: .leading, spacing: 8) {
                        if let cover {
                            VaultGalleryCoverHeader(
                                mediaRef: cover,
                                vault: store.mediaVault,
                                height: 148,
                                cornerRadius: innerMediaRadius
                            )
                        }
                        Text(doc.primaryTitle(fields: fields))
                            .font(.system(size: 13.5, weight: .semibold))
                            .lineLimit(1)
                        if let subField = fields.first(where: \.isSubtitle),
                           FormulaAndSummaryEngine.isFieldConditionallyVisible(
                               subField,
                               on: doc,
                               collectionFields: fields,
                               context: ctx
                           ) {
                            if let linkedItems = store.resolvedLinkedDocumentItems(for: subField, on: doc, context: ctx),
                               !linkedItems.isEmpty {
                                CurioRelatedDocumentLinksInlineView(
                                    items: linkedItems,
                                    fontSize: 12.5,
                                    fontWeight: .regular,
                                    allowMultipleLines: false
                                ) { targetID in
                                    store.navigateToDocument(id: targetID)
                                    dismiss()
                                }
                            } else {
                                let sub = store.displayString(for: subField, on: doc, context: ctx)
                                if !sub.isEmpty {
                                    Text(sub)
                                        .font(.system(size: 12.5))
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                            }
                        }
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .curioGroupedCard(
                        cornerRadius: CurioConcentricMetrics.cardRadius,
                        isSelected: store.selectedDocumentIDs.contains(doc.id)
                    )
                    .geometryGroup()
                    .onTapGesture {
                        store.selectedDocumentIDs = [doc.id]
                        dismiss()
                    }
                }
            }
            .padding(20)
        }
        .curioFluidScroll()
    }

    private func explorerKanban(fields: [FieldDefinition], docs: [DocumentRecord]) -> some View {
        let boardField = store.activeFields.first(where: { $0.id == store.activeKanbanFieldID })
            ?? store.activeFields.first(where: { $0.kind == .select })

        return Group {
            if let boardField {
                let options = store.resolvedOptions(for: boardField)
                ScrollView(.horizontal) {
                    HStack(alignment: .top, spacing: 14) {
                        ForEach(options) { opt in
                            let colDocs = docs.filter { (doc: DocumentRecord) in
                                doc.values[boardField.id]?.stringValue == opt.name
                            }
                            VStack(alignment: .leading, spacing: 10) {
                                HStack {
                                    Circle().fill(Color(hex: opt.colorHex)).frame(width: 8, height: 8)
                                    Text(opt.name)
                                        .font(.system(size: 13, weight: .semibold))
                                    Spacer()
                                    Text("\(colDocs.count)")
                                        .font(.system(size: 11.5))
                                        .foregroundStyle(.secondary)
                                }
                                .padding(.horizontal, 4)

                                ScrollView {
                                    VStack(spacing: 8) {
                                        ForEach(colDocs) { doc in
                                            VStack(alignment: .leading, spacing: 4) {
                                                Text(doc.primaryTitle(fields: fields))
                                                    .font(.system(size: 13, weight: .semibold))
                                                let sub = store.resolvedSubtitle(for: doc, fields: fields)
                                                if !sub.isEmpty {
                                                    Text(sub).font(.system(size: 11.5)).foregroundStyle(.secondary)
                                                }
                                            }
                                            .frame(maxWidth: .infinity, alignment: .leading)
                                            .padding(11)
                                            .curioGroupedCard(cornerRadius: 10, isSelected: store.selectedDocumentIDs.contains(doc.id))
                                            .onTapGesture {
                                                store.selectedDocumentIDs = [doc.id]
                                                dismiss()
                                            }
                                        }
                                    }
                                }
                                .curioFluidScroll(edgeBlurLength: 18)
                            }
                            .frame(width: 250)
                            .padding(12)
                            .background(Color.primary.opacity(0.03), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                    }
                    .padding(18)
                }
                .curioFluidScroll(axes: .horizontal)
            } else {
                VStack(spacing: 10) {
                    Spacer()
                    Text("Add a Selection / List field in Fields to group documents into Board columns.")
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                    Spacer()
                }
                .frame(maxWidth: .infinity)
            }
        }
    }
}

// MARK: - 8. Global Search & Online Catalog Palette (`🔍 Search` at Sidebar Bottom / `⌘K`)

public struct CommandAndCatalogSheet: View {
    @Bindable var store: WorkspaceStore
    @State private var activeTab: Int
    @State private var query: String = ""
    @State private var catalogCategoryOverride: CatalogCategory?
    @State private var catalogResults: [CatalogSearchItem] = []
    @State private var isSearchingCatalog: Bool = false
    @State private var importingItemID: String?
    @State private var showLocalAutoFillConsent: Bool = false
    @Environment(\.dismiss) private var dismiss

    public init(store: WorkspaceStore, initialTab: Int = 0) {
        self.store = store
        self._activeTab = State(initialValue: initialTab)
    }

    public var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.tertiary)
                TextField(
                    "",
                    text: $query,
                    prompt: Text(activeTab == 0 ? "Search all collections & documents…" : "Search online catalog to auto-fill…")
                        .foregroundStyle(.secondary.opacity(0.6))
                )
                .textFieldStyle(.plain)
                .font(.system(size: 15))
                .onSubmit {
                    if activeTab == 1 { runOnlineSearch() }
                }

                Picker("", selection: $activeTab) {
                    Text("Workspace").tag(0)
                    Text("Online Auto-Fill").tag(1)
                }
                .pickerStyle(.segmented)
                .frame(width: 210)

                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11.5, weight: .semibold))
                        .frame(width: 22, height: 22)
                }
                .curioGlassButton(shape: .circle)
                .accessibilityLabel("Close Search")
            }
            .padding(.horizontal, 18)
            .padding(.top, 13)
            .padding(.bottom, 6)

            if activeTab == 0 {
                globalSearchList
            } else {
                onlineCatalogList
            }
        }
        .frame(width: 612, height: 470)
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

    private var globalSearchList: some View {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let matchingCollections = store.collections.filter {
            trimmed.isEmpty || $0.name.localizedCaseInsensitiveContains(trimmed)
        }
        let matchingDocs: [DocumentRecord] = {
            guard !trimmed.isEmpty else {
                return Array(
                    store.orderedDocumentIDs
                        .compactMap { store.documentsByID[$0] }
                        .filter { doc in
                            guard let col = store.collections.first(where: { $0.id == doc.collectionID }) else { return false }
                            return store.isCollectionUnlocked(col)
                        }
                        .prefix(15)
                )
            }
            if let ids = try? store.database.searchDocumentIDsFTS(query: trimmed), !ids.isEmpty {
                return ids.compactMap { store.documentsByID[$0] }
            }
            return store.orderedDocumentIDs.compactMap { store.documentsByID[$0] }.filter { doc in
                guard let col = store.collections.first(where: { $0.id == doc.collectionID }),
                      store.isCollectionUnlocked(col) else { return false }
                let fields = store.fieldsByCollection[doc.collectionID] ?? []
                return doc.primaryTitle(fields: fields).localizedCaseInsensitiveContains(trimmed)
            }
        }()

        return ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if !matchingCollections.isEmpty {
                    CurioSectionHeader("Collections")

                    CurioFormCard {
                        ForEach(Array(matchingCollections.prefix(6).enumerated()), id: \.element.id) { idx, col in
                            Button {
                                store.selectCollection(col.id)
                                dismiss()
                            } label: {
                                HStack(spacing: 10) {
                                    Image(systemName: col.iconName)
                                        .foregroundStyle(Color(hex: col.accentHex))
                                        .frame(width: 20)
                                    Text(col.name)
                                        .font(.system(size: 13.5, weight: .medium))
                                    Spacer()
                                    Text("\(store.totalDocumentCount(in: col.id))")
                                        .font(.system(size: 12))
                                        .foregroundStyle(.secondary)
                                }
                                .frame(maxWidth: .infinity, minHeight: CurioFormMetrics.rowMinHeight, alignment: .leading)
                                .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                                .padding(.vertical, CurioFormMetrics.rowVerticalPadding)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            if idx < min(matchingCollections.count, 6) - 1 {
                                CurioFormDivider(leadingInset: 44)
                            }
                        }
                    }
                }

                if !matchingDocs.isEmpty {
                    CurioSectionHeader("Documents")

                    CurioFormCard {
                        ForEach(Array(matchingDocs.prefix(25).enumerated()), id: \.element.id) { idx, doc in
                            let fields = store.fieldsByCollection[doc.collectionID] ?? []
                            let col = store.collections.first(where: { $0.id == doc.collectionID })
                            Button {
                                store.navigateToDocument(id: doc.id)
                                dismiss()
                            } label: {
                                HStack(spacing: 10) {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(doc.primaryTitle(fields: fields))
                                            .font(.system(size: 13.5, weight: .semibold))
                                        if let col {
                                            Text(col.name)
                                                .font(.system(size: 11.5))
                                                .foregroundStyle(.secondary)
                                        }
                                    }
                                    Spacer()
                                    Text(doc.shortID)
                                        .font(.system(size: 11.5, design: .monospaced))
                                        .foregroundStyle(.tertiary)
                                }
                                .frame(maxWidth: .infinity, minHeight: CurioFormMetrics.rowMinHeight, alignment: .leading)
                                .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                                .padding(.vertical, CurioFormMetrics.rowVerticalPadding)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            if idx < min(matchingDocs.count, 25) - 1 {
                                CurioFormDivider()
                            }
                        }
                    }
                }
            }
            .padding(CurioFormMetrics.sheetHorizontalPadding)
        }
        .curioFluidScroll()
    }

    private var onlineCatalogList: some View {
        let col = store.activeCollection
        let activeCategory = catalogCategoryOverride ?? col?.catalogCategory ?? .books
        return VStack(spacing: 12) {
            HStack(spacing: 10) {
                Text("Target: \(col?.name ?? "None")")
                    .font(.system(size: 12.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                Menu {
                    Section("Catalog Source") {
                        ForEach(CatalogCategory.allCases.filter { $0 != .customREST || col?.customCatalogConfig != nil }) { cat in
                            Button {
                                catalogCategoryOverride = cat
                                if !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                    runOnlineSearch()
                                }
                            } label: {
                                HStack {
                                    Label(cat.displayName, systemImage: cat.symbolName)
                                    if activeCategory == cat {
                                        Image(systemName: "checkmark")
                                    }
                                }
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: activeCategory.symbolName)
                            .font(.system(size: 11, weight: .semibold))
                        Text(activeCategory.shortName)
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

                Spacer()

                Button("Search Online") { runOnlineSearch() }
                    .curioGlassButton(prominent: true)
                    .controlSize(.small)
            }
            .padding(.horizontal, CurioFormMetrics.sheetHorizontalPadding)
            .padding(.top, 10)

            if isSearchingCatalog {
                Spacer()
                ProgressView("Searching \(activeCategory.shortName)…")
                Spacer()
            } else if catalogResults.isEmpty {
                Spacer()
                Text("Type a book, IMDb movie/TV show, album, game, or topic above and press Return to auto-fill with cover art.")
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
                                    Text([item.creator, item.year.map(String.init) ?? "", item.genre, item.providerName].filter { !$0.isEmpty }.joined(separator: " • "))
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
        }
    }

    private func runOnlineSearch() {
        guard store.activeCollection != nil else { return }
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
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
        let activeCategory = catalogCategoryOverride ?? col.catalogCategory
        isSearchingCatalog = true
        Task {
            do {
                catalogResults = try await store.catalogService.search(
                    query: q,
                    category: activeCategory,
                    customConfig: col.customCatalogConfig
                )
            } catch {
                store.alertBannerMessage = error.localizedDescription
                catalogResults = []
            }
            isSearchingCatalog = false
        }
    }
}

// MARK: - 9. `Settings` Modal Sheet (`media_...923f9c40.jpg`) + `CurioSettingsView`

public struct SettingsModalSheet: View {
    @Bindable var store: WorkspaceStore
    @Environment(\.dismiss) private var dismiss

    public init(store: WorkspaceStore) {
        self.store = store
    }

    public var body: some View {
        CurioSettingsContent(store: store, onClose: { dismiss() })
            .frame(width: 476, height: 590)
    }
}

public struct CurioSettingsView: View {
    @Bindable var store: WorkspaceStore

    public init(store: WorkspaceStore) {
        self.store = store
    }

    public var body: some View {
        CurioSettingsContent(store: store, onClose: nil)
            .frame(width: 492, height: 590)
    }
}

private struct CurioSettingsContent: View {
    @Bindable var store: WorkspaceStore
    var onClose: (() -> Void)?
    @Bindable private var dataBridge = CurioAppEnvironment.shared.dataBridge
    @State private var subpage: Subpage?
    @State private var selectedGuideTopic: QuickGuideTopic?
    @State private var tmdbKey: String = ""
    @State private var brandfetchKey: String = ""
    @State private var discogsKey: String = ""
    @State private var googleBooksKey: String = ""
    @State private var workerProxyURL: String = ""
    @State private var portInputText: String = ""
    @State private var showExportFormatPrompt: Bool = false
    @State private var selectedExportFormat: SpreadsheetExportFormat = .csvExcelBOM
    @State private var showBackupFormatPrompt: Bool = false
    @State private var backupUseEncryption: Bool = true
    @State private var backupSecretInput: String = ""
    @State private var showNetworkActivitySheet: Bool = false
    @State private var showDecryptionKeySheet: Bool = false
    @State private var showSecurityAuditSheet: Bool = false
    @State private var showLinkedDevicesSheet: Bool = false
    @State private var showDiagnosticsSheet: Bool = false

    private enum Subpage: Equatable {
        case spreadsheetsAndExport
        case shortcuts
        case shortcutsActivity
        case dataBridge
        case catalogKeys
        case security
        case storage
        case activationKey
        case quickGuide
    }

    private enum QuickGuideTopic: String, CaseIterable, Identifiable {
        case collections
        case fieldsAndFormulas
        case documentsAndLinks
        case summaryExplorerCharts
        case spreadsheetsImportExport
        case shortcutsAndDataBridge

        var id: String { rawValue }

        var numberTitle: String {
            switch self {
            case .collections: return "1. Collections & Sub-collections"
            case .fieldsAndFormulas: return "2. Fields, Dividers & Formulas"
            case .documentsAndLinks: return "3. Documents & Cross-References"
            case .summaryExplorerCharts: return "4. Summary, Explorer & Charts"
            case .spreadsheetsImportExport: return "5. Spreadsheets, Import & Export"
            case .shortcutsAndDataBridge:
                #if CURIO_APP_STORE
                return "6. Siri Shortcuts & Deep Links"
                #else
                return "6. Siri Shortcuts & Local Data API"
                #endif
            }
        }

        var shortHeaderTitle: String {
            switch self {
            case .collections: return "Collections & Sub-collections"
            case .fieldsAndFormulas: return "Fields, Dividers & Formulas"
            case .documentsAndLinks: return "Documents & Cross-References"
            case .summaryExplorerCharts: return "Summary, Explorer & Charts"
            case .spreadsheetsImportExport: return "Spreadsheets, Import & Export"
            case .shortcutsAndDataBridge:
                #if CURIO_APP_STORE
                return "Shortcuts & Deep Links"
                #else
                return "Shortcuts & Local Data API"
                #endif
            }
        }

        var iconName: String {
            switch self {
            case .collections: return "folder.fill.badge.plus"
            case .fieldsAndFormulas: return "slider.horizontal.3"
            case .documentsAndLinks: return "link.circle.fill"
            case .summaryExplorerCharts: return "chart.pie.fill"
            case .spreadsheetsImportExport: return "tablecells.fill"
            case .shortcutsAndDataBridge: return "sparkles.rectangle.stack.fill"
            }
        }

        var colorHex: String {
            switch self {
            case .collections: return "#007AFF"
            case .fieldsAndFormulas: return "#5856D6"
            case .documentsAndLinks: return "#34C759"
            case .summaryExplorerCharts: return "#FF9500"
            case .spreadsheetsImportExport: return "#00C7BE"
            case .shortcutsAndDataBridge: return "#AF52DE"
            }
        }

        var overview: String {
            switch self {
            case .collections:
                return "Organize books, subscriptions, research, inventory, or media into structured collections — and nest sub-collections cleanly inside parent folders in the sidebar."
            case .fieldsAndFormulas:
                return "Customize every collection with 23 specialized field types (including repeating Group fields), Conditional Visibility, visual card dividers, live Formulas, and Rollups."
            case .documentsAndLinks:
                return "Capture rich records with cover art, attachments, encrypted secrets, and two-way relational links that connect documents across collections."
            case .summaryExplorerCharts:
                return "Aggregate live totals in the Summary bar or switch into full-window Explorer mode for sortable Tables, visual Galleries, Kanban Boards, and Swift Charts."
            case .spreadsheetsImportExport:
                return "Round-trip tables effortlessly with Apple Numbers, Excel, and Google Sheets without creating duplicate rows, or archive your entire workspace as lossless JSON."
            case .shortcutsAndDataBridge:
                #if CURIO_APP_STORE
                return "Automate Curio with 12 native Apple Shortcuts actions and zero-code curio:// quick-capture and deep-link URLs."
                #else
                return "Automate Curio with 12 native Apple Shortcuts actions, zero-code curio:// quick-capture URLs, or the opt-in 127.0.0.1 REST & live CSV feed server."
                #endif
            }
        }

        var steps: [(heading: String, detail: String)] {
            switch self {
            case .collections:
                return [
                    ("Create a Collection", "Click the + button at the top of the left sidebar (or press ⇧⌘N). Pick a curated starter template or start from a blank custom schema."),
                    ("Nest Sub-collections", "When creating or editing a collection (⋯ → Edit → Edit Collection…), set Location to any parent collection to organize hierarchical trees."),
                    ("Customize Icon, Color & Sorting", "Choose an SF Symbol badge, accent color, default sort field, and optional Online Catalog Auto-Fill domain (Books, Movies, Music, Games, General)."),
                    ("Pin Key Records", "Pin important documents from any collection so they appear together inside the unified Pinned view (⇧⌘P) at the top of your sidebar.")
                ]
            case .fieldsAndFormulas:
                return [
                    ("Open the Schema Designer", "Select a collection and click ⋯ → Fields in the middle column header to add, edit, or reorder fields."),
                    ("Configure Visual Hierarchy", "Toggle Show in List to surface key fields as subtitles in the middle column, and enable Add Divider After to group related fields into clean cards in the inspector."),
                    ("Write Live Formulas", "Add a Formula field and click token pills like {Amount} or {Author.Country} to compute math, conditionals, or date/text expressions on the fly."),
                    ("Aggregate with Rollups", "Add a Rollup field pointing to a Document Reference or Inverse Relationship field to calculate Count, Sum, Average, Min, or Max across linked records.")
                ]
            case .documentsAndLinks:
                return [
                    ("Add & Edit Documents", "Click + in the middle column (⌘N) to add a record, or click the pencil button (⌘E) in the right inspector to edit fields."),
                    ("Link Across Collections", "Add a Document Reference (single link) or Documents (multi-link) field targeting another collection — e.g., linking Books to Authors."),
                    ("Automatic Two-Way Relationships", "Keep 'Create reciprocal Inverse Relationship field' enabled when saving a link field so the target collection automatically lists every back-linked record."),
                    ("Auto-Fill Metadata & Cover Art", "Click ⋯ → Edit → Auto-Fill from Online Catalog… (or use Auto-Fill inside the document editor) to pull titles, creators, years, and artwork automatically.")
                ]
            case .summaryExplorerCharts:
                return [
                    ("Pin Live Totals to the List", "Click ⋯ → Summary in the middle column to choose Sum, Average, Median, Min, Max, or Count per field, and toggle Pin to Bottom for always-visible metrics."),
                    ("Open Full Explorer (⇧⌘1)", "Click ⋯ → Explorer to expand your collection into a wide multi-view workspace."),
                    ("Switch Between 4 Layouts", "Use the segmented toolbar to switch between a sortable multi-column Table, cover-art Gallery, drag-ready Kanban Board (grouped by Picklist/Checkbox), or Swift Charts."),
                    ("Build Accessible Charts", "In Charts layout, pick Bar, Line, Area, or Donut and select your X category and Y numeric/formula measure for instant visual breakdowns.")
                ]
            case .spreadsheetsImportExport:
                return [
                    ("Copy to Numbers / Excel / Sheets", "Press ⇧⌘C (or use Settings → Spreadsheets & Sync) to copy the active collection as tab-separated rows with evaluated Formulas."),
                    ("Idempotent Paste & Upsert", "Edit cells or add rows in your spreadsheet, copy them, and press ⌥⌘V in Curio. Rows match by Short ID or Title — updating existing records cleanly instead of duplicating them."),
                    ("Import or Sync .CSV / .TSV Files", "Import any CSV/TSV to auto-detect field types for a new collection, or sync a file directly into an existing collection."),
                    ("Multi-Format Export & Backups", "Open Settings → Export & Backups to export Excel-ready CSV, TSV, Markdown tables, JSON records, or a complete workspace backup archive.")
                ]
            case .shortcutsAndDataBridge:
                #if CURIO_APP_STORE
                return [
                    ("Automate with Apple Shortcuts", "Open Apple Shortcuts and search for 'Curio' to chain Add Document, Auto-Fill from Online Catalog, Find Documents, Get Field, Calculate Summary, and Sync Spreadsheet."),
                    ("Add 1-Click Starter Shortcuts", "Open Settings → Siri & Apple Shortcuts and click + Add next to any of Curio's 12 actions to install a pre-built workflow."),
                    ("Capture Instantly via URL Scheme", "Invoke curio://add?collection=Name&title=Item&Field=Value from Raycast, Alfred, Obsidian, or browser bookmarklets.")
                ]
                #else
                return [
                    ("Automate with Apple Shortcuts", "Open Apple Shortcuts and search for 'Curio' to chain Add Document, Auto-Fill from Online Catalog, Find Documents, Get Field, Calculate Summary, and Sync Spreadsheet."),
                    ("Capture Instantly via URL Scheme", "Invoke curio://add?collection=Name&title=Item&Field=Value from Raycast, Alfred, Obsidian, or browser bookmarklets."),
                    ("Enable 127.0.0.1 Data Bridge", "Turn on Enable Local Data Bridge Server in Settings → Data Queries & Local API to expose authenticated localhost JSON & CSV endpoints."),
                    ("Connect Power Query, Python & DuckDB", "Use Copy Live CSV Feed URL for zero-script spreadsheet refreshes, or Copy curl JSON Command with your Keychain Bearer token for Python/pandas and scripts.")
                ]
                #endif
            }
        }

        var codeOrShortcutExample: String {
            switch self {
            case .collections:
                return "⇧⌘N  New Collection    ⌘,  Settings\n⇧⌘P  Pinned View       ⌘[  Navigate Back"
            case .fieldsAndFormulas:
                return "ifelse({Duration} == \"Year\", {Amount} / 12, {Amount})\nround({Price} * (1 - {Discount}), 2)"
            case .documentsAndLinks:
                return "⌘N   New Document      ⌘E  Edit Selected Document\n⌘F   Search Workspace  ⌥⌘I Toggle Detail Column"
            case .summaryExplorerCharts:
                return "⇧⌘1  Open Collection Explorer (Table • Gallery • Kanban • Charts)"
            case .spreadsheetsImportExport:
                return "⇧⌘C  Copy Active Table (TSV)\n⌥⌘V  Paste & Upsert Rows by Short ID / Title"
            case .shortcutsAndDataBridge:
                #if CURIO_APP_STORE
                return "curio://add?collection=Subscriptions&title=Linear&Amount=10\ncurio://open?id=AB12CD"
                #else
                return "curio://add?collection=Subscriptions&title=Linear&Amount=10\ncurl -H \"Authorization: Bearer <TOKEN>\" http://127.0.0.1:51420/v1/collections"
                #endif
            }
        }

        var helpfulTips: [String] {
            switch self {
            case .collections:
                return [
                    "Right-click any collection in the sidebar for quick access to Fields, Charts, Copy Table, Sub-collections, and Touch ID Lock.",
                    "Collections locked with Password & Touch ID are automatically hidden from global search, Shortcuts, and the local API until unlocked."
                ]
            case .fieldsAndFormulas:
                return [
                    "Password / Secret fields encrypt values with AES-GCM using a 256-bit key stored in your macOS Keychain.",
                    "Cross-collection dot syntax like {Publisher.Country} pulls values directly through Document Reference links."
                ]
            case .documentsAndLinks:
                return [
                    "Every document has a stable Short ID (visible in ⋯ → Copy URL) so external notes in Obsidian or Things can deep-link straight back to it.",
                    "Click any linked document chip in the inspector to jump directly to that record, then press ⌘[ to return."
                ]
            case .summaryExplorerCharts:
                return [
                    "Active search or quick-filter pills also scope Summary totals and CSV/TSV clipboard copies so you can analyze filtered subsets.",
                    "Kanban boards automatically group records by any Select / Picklist field in your collection."
                ]
            case .spreadsheetsImportExport:
                return [
                    "Keep the Short ID column when editing in Numbers or Excel if you plan to rename document titles and still want in-place updates on paste.",
                    "Full Workspace Backups (.json) preserve all schemas, picklists, formulas, relationships, and records in a single portable file."
                ]
            case .shortcutsAndDataBridge:
                #if CURIO_APP_STORE
                return [
                    "In Shortcuts' Add or Update Document action, pass multiple fields at once using simple 'Key = Value' lines.",
                    "You can disable Shortcuts & curio:// URL access anytime in Settings → Privacy & Security."
                ]
                #else
                return [
                    "In Shortcuts' Add or Update Document action, pass multiple fields at once using simple 'Key = Value' lines.",
                    "The Local Data Bridge binds strictly to 127.0.0.1 (never exposed on Wi-Fi/LAN) and can rotate Keychain tokens anytime."
                ]
                #endif
            }
        }
    }

    var body: some View {
        ZStack {
            if onClose == nil {
                CurioColumnBackground()
            }

            if let topic = selectedGuideTopic {
                quickGuideDetailPage(topic)
            } else if let subpage {
                subpageBody(subpage)
            } else {
                rootSettingsMenu
            }
        }
        .onAppear {
            portInputText = "\(dataBridge.port)"
            applyInitialSubpageIfNeeded()
        }
        .onChange(of: store.settingsInitialSubpage) { _, _ in
            applyInitialSubpageIfNeeded()
        }
        .sheet(isPresented: $showExportFormatPrompt) {
            exportFormatPromptSheet
        }
        .sheet(isPresented: $showBackupFormatPrompt) {
            backupFormatPromptSheet
        }
        .sheet(isPresented: $showNetworkActivitySheet) {
            OutboundNetworkActivitySheet(store: store)
        }
        .sheet(isPresented: $showDecryptionKeySheet) {
            VaultDecryptionKeySheet(store: store)
        }
        .sheet(isPresented: $showSecurityAuditSheet) {
            PrivacyAuditProofSheet(store: store)
        }
        .sheet(isPresented: $showLinkedDevicesSheet) {
            LinkedDevicesSyncSheet(store: store)
        }
        .sheet(isPresented: $showDiagnosticsSheet) {
            LocalDiagnosticsReportSheet(store: store)
        }
    }

    private func applyInitialSubpageIfNeeded() {
        guard let target = store.settingsInitialSubpage else { return }
        selectedGuideTopic = nil
        switch target {
        case "dataBridge":
            #if CURIO_APP_STORE
            subpage = .shortcuts
            #else
            portInputText = "\(dataBridge.port)"
            subpage = .dataBridge
            #endif
        case "shortcuts":
            subpage = .shortcuts
        case "shortcutsActivity":
            subpage = .shortcutsActivity
        case "spreadsheets", "exportBackups", "spreadsheetsAndExport":
            subpage = .spreadsheetsAndExport
        case "security", "privacy":
            subpage = .security
        case "catalogKeys":
            tmdbKey = store.cipher.loadAPIKey(for: .tmdb) ?? ""
            brandfetchKey = store.cipher.loadAPIKey(for: .brandfetchClientID) ?? ""
            discogsKey = store.cipher.loadAPIKey(for: .discogs) ?? ""
            googleBooksKey = store.cipher.loadAPIKey(for: .googleBooks) ?? ""
            workerProxyURL = store.cipher.loadAPIKey(for: .catalogProxyBaseURL) ?? ""
            subpage = .catalogKeys
        case "quickGuide", "help":
            subpage = .quickGuide
        case "activationKey", "activation":
            #if !CURIO_APP_STORE
            subpage = .activationKey
            #endif
        default:
            break
        }
        store.settingsInitialSubpage = nil
    }

    private var settingsHeaderBar: some View {
        HStack(spacing: 10) {
            if selectedGuideTopic != nil {
                Button {
                    withAnimation(CurioMotion.fluidSpring) {
                        selectedGuideTopic = nil
                    }
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 13, weight: .semibold))
                        .frame(width: 22, height: 22)
                }
                .curioGlassButton(shape: .circle)
                .accessibilityLabel("Back to Quick Guide")
            } else if subpage == .shortcutsActivity {
                Button {
                    withAnimation(CurioMotion.fluidSpring) {
                        subpage = .shortcuts
                    }
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 13, weight: .semibold))
                        .frame(width: 22, height: 22)
                }
                .curioGlassButton(shape: .circle)
                .accessibilityLabel("Back to Siri & Apple Shortcuts")
            } else if subpage != nil {
                Button {
                    withAnimation(CurioMotion.fluidSpring) {
                        subpage = nil
                    }
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 13, weight: .semibold))
                        .frame(width: 22, height: 22)
                }
                .curioGlassButton(shape: .circle)
                .accessibilityLabel("Back to Settings")
            } else if let onClose {
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 11.5, weight: .semibold))
                        .frame(width: 22, height: 22)
                }
                .curioGlassButton(shape: .circle)
                .accessibilityLabel("Close Settings")
            }

            Text(headerTitle)
                .font(.system(size: 14, weight: .semibold))
                .lineLimit(1)

            Spacer()

            if let info = currentHeaderInfo {
                CurioHeaderInfoButton(
                    title: info.title,
                    summary: info.summary,
                    steps: info.steps,
                    example: info.example
                )
            }
        }
        .padding(.horizontal, 20)
        .frame(height: 52)
    }

    private var headerTitle: String {
        if let topic = selectedGuideTopic {
            return topic.shortHeaderTitle
        }
        switch subpage {
        case .none: return "Settings"
        case .spreadsheetsAndExport: return "Spreadsheets, Import & Export"
        case .shortcuts: return "Siri & Apple Shortcuts"
        case .shortcutsActivity: return "Shortcuts Activity"
        case .dataBridge: return "Data Queries & Local API"
        case .catalogKeys: return "Catalog API Keys"
        case .security: return "Privacy & Security"
        case .storage: return "Storage"
        case .activationKey: return "Activation Key"
        case .quickGuide: return "Quick Guide"
        }
    }

    private var currentHeaderInfo: (title: String, summary: String, steps: [(heading: String, detail: String)], example: String?)? {
        if let topic = selectedGuideTopic {
            return (
                title: topic.shortHeaderTitle,
                summary: topic.overview,
                steps: Array(topic.steps.prefix(3)),
                example: topic.codeOrShortcutExample
            )
        }
        switch subpage {
        case .none:
            return nil
        case .spreadsheetsAndExport:
            return (
                title: "Spreadsheets, Import & Export",
                summary: "Copy, paste, sync, import, and export tabular data between Curio and Apple Numbers, Excel, or Google Sheets, or back up your entire workspace.",
                steps: [
                    ("Clipboard Sync (⇧⌘C / ⌥⌘V)", "Copy your active collection to the clipboard, edit or append rows in Numbers/Excel/Sheets, and Paste to upsert by Short ID or Title without duplicates."),
                    ("Import, Sync & Multi-Format Export", "Sync a .csv / .tsv file into your active collection, import a spreadsheet as a new collection, or click Export… to choose CSV, TSV, Markdown, or JSON."),
                    ("End-to-End Encrypted Backups", "Click Back Up… to create a zero-knowledge AES-256-GCM encrypted .curioarchive (PBKDF2 600,000 rounds) or a portable .json archive.")
                ],
                example: "Matched columns on Paste/Sync: Short ID, Title, and any Field Name."
            )
        case .shortcuts:
            return (
                title: "Siri & Apple Shortcuts",
                summary: "Automate Curio from macOS Shortcuts, Siri voice commands, Raycast, Alfred, or Markdown apps using native App Intents and curio:// URLs — with Blind Alias protection so sensitive collection names never sync to iCloud Shortcuts.",
                steps: [
                    ("Blind iCloud Aliases", "Keep 'Hide Names in iCloud Shortcuts' enabled so Shortcuts workflows store opaque CUR-XXXX tokens instead of real collection names."),
                    ("Per-Collection Access", "Set each collection to Allowed, Require Touch ID, or Hidden from Shortcuts, or run 100% local Quick Recipes without Shortcuts."),
                    ("Zero-Code URL Capture", "Open curio://add?... links from any launcher, script, or bookmarklet to add records instantly.")
                ],
                example: "curio://add?collection=Subscriptions&title=Linear&Amount=10&Duration=Month"
            )
        case .shortcutsActivity:
            return (
                title: "Shortcuts Activity (RAM-Only)",
                summary: "Inspect recent Apple Shortcuts & Siri actions executed during this session. Entries live strictly in volatile memory and are never written to disk.",
                steps: [
                    ("Verify Automation Access", "Review which action ran, which collection or alias was targeted, and whether access succeeded or was blocked."),
                    ("Ephemeral Audit Trail", "Quitting Curio or clicking Clear immediately purges the in-memory activity list.")
                ],
                example: nil
            )
        case .dataBridge:
            return (
                title: "Data Queries & Local API (127.0.0.1)",
                summary: "An opt-in localhost HTTP server for live spreadsheet queries (Excel Power Query), Python/pandas, R, DuckDB, and custom local scripts.",
                steps: [
                    ("Strict Localhost Security", "Listens exclusively on 127.0.0.1 (never reachable on Wi-Fi or LAN) and protects endpoints with 256-bit macOS Keychain tokens."),
                    ("REST JSON Endpoints", "Query GET /v1/collections and /v1/collections/<id>/documents, or POST /upsert with an Authorization: Bearer <token> header."),
                    ("Live CSV / TSV Feeds", "Enable Read-Only Feed Token to pull live evaluated CSV/TSV URLs directly into Excel Power Query or notebooks.")
                ],
                example: "GET http://127.0.0.1:\(dataBridge.port)/v1/collections"
            )
        case .catalogKeys:
            return (
                title: "Catalog & Image Search API Keys",
                summary: "Music (iTunes 1000×1000 & Cover Art Archive), Books (Open Library & Apple Books), Apps, Brandfetch, and Web Image Search work automatically with zero setup whenever Online Services are enabled. Add optional keys below for TMDB theatrical posters, Brandfetch/Logo.dev dark-mode wordmarks, or a Cloudflare Worker proxy.",
                steps: [
                    ("Film & Logos (TMDB + Brandfetch / Logo.dev)", "Add a free TMDB key for textless 2:3 posters & title logos, and a publishable Brandfetch Client ID or Logo.dev pk_ key for light/dark brand logos."),
                    ("Built-In Web Image Search & Optional Proxy", "Web image search is ready out of the box when Offline Mode is off. Optionally route catalog lookups through your own HTTPS Cloudflare Worker URL."),
                    ("This-Device-Only Keychain", "Keys are stored exclusively in your local macOS Keychain — leave any field blank and click Save to clear it.")
                ],
                example: nil
            )
        case .security:
            return (
                title: "Zero-Trust Privacy & Encryption",
                summary: "Curio runs with zero servers, zero accounts, and zero telemetry. Offline Mode is on by default, and protected collections encrypt every record and attachment on disk with AES-256-GCM.",
                steps: [
                    ("Offline Mode by Default", "Blocks all outbound HTTP and DNS requests until you explicitly allow Online Catalog Auto-Fill. Inspect or toggle individual providers via Activity…"),
                    ("28-Character Decryption Key & RAM-Only Mode", "Like Apple Advanced Data Protection and hardware crypto wallets, only your 28-character Decryption Key (or memorized RAM-Only Passphrase) can unlock encrypted data."),
                    ("Forensic Hygiene & Audit", "SQLite secure_delete overwrites deleted rows, photo GPS/EXIF metadata is stripped on import, and Verify… shows terminal commands to independently audit Curio.")
                ],
                example: "Shortcut: Press ⌃⌘L anytime to lock all protected collections immediately."
            )
        case .storage:
            return (
                title: "Local Storage & MediaVault",
                summary: "Curio is 100% local-first. Your database runs on SQLite WAL mode with PRAGMA secure_delete = ON alongside content-addressed media attachments on your Mac.",
                steps: [
                    ("SQLite WAL Database", "Provides instant startup, full-text FTS5 indexing, and crash-safe atomic writes with zero cloud lock-in."),
                    ("Encrypted MediaVault", "Cover art and images strip GPS/EXIF metadata on import and encrypt on disk (AES-256-GCM) when stored inside a protected collection.")
                ],
                example: nil
            )
        case .activationKey:
            return nil
        case .quickGuide:
            return (
                title: "Curio Quick Guide",
                summary: "Click any topic card below to open a step-by-step walkthrough with keyboard shortcuts, syntax examples, and workflow tips.",
                steps: [],
                example: nil
            )
        }
    }

    // MARK: - Root Settings Menu (Apple System Settings Organization)

    private var rootSettingsMenu: some View {
        let _ = store.privacyRefreshRevision
        let dbBytes = (try? FileManager.default.attributesOfItem(atPath: store.database.databaseURL.path)[.size] as? Int64) ?? 0

        return ScrollView {
            VStack(spacing: 14) {
                // Group 1: Spreadsheets, Import, Export & Backups (Unified)
                VStack(spacing: 0) {
                    settingsRow(
                        icon: "tablecells.fill",
                        hex: "#34C759",
                        title: "Spreadsheets, Import & Export"
                    ) {
                        withAnimation(CurioMotion.fluidSpring) { subpage = .spreadsheetsAndExport }
                    }
                }
                .curioGroupedCard(cornerRadius: 12)

                // Group 2: Automation, Data Queries & APIs
                VStack(spacing: 0) {
                    settingsRow(
                        icon: "sparkles.rectangle.stack.fill",
                        hex: "#5856D6",
                        title: "Siri & Apple Shortcuts"
                    ) {
                        withAnimation(CurioMotion.fluidSpring) { subpage = .shortcuts }
                    }
                    #if !CURIO_APP_STORE
                    Divider().padding(.leading, 54)
                    settingsRow(
                        icon: "network",
                        hex: "#00C7BE",
                        title: "Data Queries & Local API",
                        value: dataBridge.isRunning ? "On" : "Off"
                    ) {
                        portInputText = "\(dataBridge.port)"
                        withAnimation(CurioMotion.fluidSpring) { subpage = .dataBridge }
                    }
                    #endif
                    Divider().padding(.leading, 54)
                    settingsRow(
                        icon: "sparkles",
                        hex: "#007AFF",
                        title: "Catalog API Keys"
                    ) {
                        tmdbKey = store.cipher.loadAPIKey(for: .tmdb) ?? ""
                        brandfetchKey = store.cipher.loadAPIKey(for: .brandfetchClientID) ?? ""
                        discogsKey = store.cipher.loadAPIKey(for: .discogs) ?? ""
                        googleBooksKey = store.cipher.loadAPIKey(for: .googleBooks) ?? ""
                        workerProxyURL = store.cipher.loadAPIKey(for: .catalogProxyBaseURL) ?? ""
                        withAnimation(CurioMotion.fluidSpring) { subpage = .catalogKeys }
                    }
                }
                .curioGroupedCard(cornerRadius: 12)

                // Group 3: Workspace, Security, Storage & Curio Pro
                VStack(spacing: 0) {
                    settingsRow(
                        icon: "list.bullet.rectangle",
                        hex: "#32ADE6",
                        title: "Lists"
                    ) {
                        onClose?()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                            store.showListsManagerSheet = true
                        }
                    }
                    Divider().padding(.leading, 54)
                    settingsRow(
                        icon: "lock.shield.fill",
                        hex: "#007AFF",
                        title: "Privacy & Security",
                        value: CurioPrivacyPolicy.shared.isOfflineModeEnabled ? "Offline" : nil
                    ) {
                        withAnimation(CurioMotion.fluidSpring) { subpage = .security }
                    }
                    Divider().padding(.leading, 54)
                    settingsRow(
                        icon: "externaldrive.fill",
                        hex: "#FF9500",
                        title: "Storage",
                        value: dbBytes > 0 ? ByteCountFormatter.string(fromByteCount: dbBytes, countStyle: .file) : nil
                    ) {
                        withAnimation(CurioMotion.fluidSpring) { subpage = .storage }
                    }
                    Divider().padding(.leading, 54)
                    settingsRow(
                        icon: "crown.fill",
                        hex: "#5856D6",
                        title: "Curio Pro",
                        value: store.proStore.isProUnlocked ? "Lifetime Active" : "Free Tier"
                    ) {
                        onClose?()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                            store.showProPaywallSheet = true
                        }
                    }
                    #if !CURIO_APP_STORE
                    if store.proStore.channel == .directDMG {
                        Divider().padding(.leading, 54)
                        settingsRow(
                            icon: "key.fill",
                            hex: "#FF9500",
                            title: "Activation Key",
                            value: store.proStore.activatedDirectLicense != nil ? "Active" : nil
                        ) {
                            withAnimation(CurioMotion.fluidSpring) { subpage = .activationKey }
                        }
                    }
                    #endif
                }
                .curioGroupedCard(cornerRadius: 12)

                // Group 4: Help
                VStack(spacing: 0) {
                    settingsRow(
                        icon: "book.fill",
                        hex: "#34C759",
                        title: "Quick Guide"
                    ) {
                        selectedGuideTopic = nil
                        withAnimation(CurioMotion.fluidSpring) { subpage = .quickGuide }
                    }
                }
                .curioGroupedCard(cornerRadius: 12)
            }
            .padding(.horizontal, 18)
            .padding(.top, 4)
            .padding(.bottom, 22)
        }
        .curioFluidScroll { settingsHeaderBar }
    }

    private func settingsRow(
        icon: String,
        hex: String,
        title: String,
        value: String? = nil,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                CurioSettingsBadgeIcon(systemName: icon, colorHex: hex)
                Text(title)
                    .font(.system(size: 13.5, weight: .regular))
                    .foregroundStyle(.primary)
                Spacer()
                if let value, !value.isEmpty {
                    Text(value)
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                }
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
    }

    private func settingsFooterCaption(_ text: String, monospaced: Bool = false) -> some View {
        Text(text)
            .font(.system(size: 11.5, design: monospaced ? .monospaced : .default))
            .foregroundStyle(.secondary)
            .textSelection(.enabled)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 6)
            .padding(.top, -6)
    }

    // MARK: - Subpage Router

    @ViewBuilder
    private func subpageBody(_ page: Subpage) -> some View {
        switch page {
        case .spreadsheetsAndExport:
            spreadsheetsAndExportSubpage

        case .shortcuts:
            shortcutsGallerySubpage

        case .shortcutsActivity:
            shortcutsActivitySubpage

        case .dataBridge:
            dataBridgeSubpage

        case .security:
            securityAndPrivacySubpage

        case .activationKey:
            ScrollView {
                ActivationKeySettingsBody(proStore: store.proStore)
                    .padding(.horizontal, CurioFormMetrics.sheetHorizontalPadding)
                    .padding(.top, 4)
                    .padding(.bottom, 22)
            }
            .curioFluidScroll { settingsHeaderBar }

        case .catalogKeys:
            ScrollView {
                VStack(alignment: .leading, spacing: CurioFormMetrics.cardSpacing) {
                    CurioSectionHeader("Media, Logo & Web Search Keys")

                    CurioFormCard {
                        catalogSecretRow(
                            providerLabel: "TMDB (Film)",
                            placeholder: "Optional API Key or Read Token",
                            text: $tmdbKey
                        )

                        CurioFormDivider()

                        catalogSecretRow(
                            providerLabel: "Brandfetch / Logo.dev",
                            placeholder: "Publishable Client ID or pk_…",
                            text: $brandfetchKey
                        )

                        CurioFormDivider()

                        catalogSecretRow(
                            providerLabel: "Discogs",
                            placeholder: "Optional Personal Token",
                            text: $discogsKey
                        )

                        CurioFormDivider()

                        catalogSecretRow(
                            providerLabel: "Google Books",
                            placeholder: "Optional API Key",
                            text: $googleBooksKey
                        )

                        CurioFormDivider()

                        CurioFormTextInputRow(
                            "https://proxy.example.workers.dev",
                            text: $workerProxyURL,
                            trailingCaption: "Worker Proxy",
                            monospaced: true
                        )

                        CurioFormDivider()

                        CurioFormControlRow("Keychain Credentials", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                            Button("Save") {
                                try? store.cipher.saveAPIKey(tmdbKey, for: .tmdb)
                                try? store.cipher.saveAPIKey(brandfetchKey, for: .brandfetchClientID)
                                try? store.cipher.saveAPIKey(discogsKey, for: .discogs)
                                try? store.cipher.saveAPIKey(googleBooksKey, for: .googleBooks)
                                try? store.cipher.saveAPIKey(workerProxyURL, for: .catalogProxyBaseURL)
                                store.alertBannerMessage = "Saved API keys to macOS Keychain."
                            }
                            .curioPillButton()
                        }
                    }

                    settingsFooterCaption("Music (Apple iTunes 1000×1000 & Cover Art Archive), Books (Open Library), Apps, Brandfetch, and Web Image Search work automatically with zero API keys. This product uses the TMDB API when configured, but is not endorsed or certified by TMDB.")
                }
                .padding(.horizontal, CurioFormMetrics.sheetHorizontalPadding)
                .padding(.top, 4)
                .padding(.bottom, 22)
            }
            .curioFluidScroll { settingsHeaderBar }

        case .storage:
            let dbBytes = (try? FileManager.default.attributesOfItem(atPath: store.database.databaseURL.path)[.size] as? Int64) ?? 0
            ScrollView {
                VStack(alignment: .leading, spacing: CurioFormMetrics.cardSpacing) {
                    CurioFormCard {
                        CurioFormControlRow("Collections", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                            Text("\(store.collections.count)").foregroundStyle(.secondary)
                        }
                        CurioFormDivider()
                        CurioFormControlRow("Documents (Active View)", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                            Text("\(store.orderedDocumentIDs.count)").foregroundStyle(.secondary)
                        }
                        CurioFormDivider()
                        CurioFormControlRow("Database Size", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                            Text(ByteCountFormatter.string(fromByteCount: dbBytes, countStyle: .file)).foregroundStyle(.secondary)
                        }
                        CurioFormDivider()
                        CurioFormControlRow("Library Folder", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                            Button("Show in Finder") {
                                NSWorkspace.shared.activateFileViewerSelecting([store.database.databaseURL])
                            }
                            .curioPillButton()
                        }
                        CurioFormDivider()
                        CurioFormControlRow("Example Collections", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                            Button("Add Examples") {
                                do {
                                    let count = try store.installExampleCollections(overwriteExisting: true)
                                    UserDefaults.standard.set(true, forKey: CurioExampleShowcase.seedDefaultsKey)
                                    store.alertBannerMessage = "Loaded \(count) example collections and sample documents."
                                } catch {
                                    store.alertBannerMessage = error.localizedDescription
                                }
                            }
                            .curioPillButton()
                        }
                    }
                }
                .padding(.horizontal, CurioFormMetrics.sheetHorizontalPadding)
                .padding(.top, 4)
                .padding(.bottom, 22)
            }
            .curioFluidScroll { settingsHeaderBar }

        case .quickGuide:
            quickGuideTopicsSubpage
        }
    }

    private func catalogSecretRow(
        providerLabel: String,
        placeholder: String,
        text: Binding<String>
    ) -> some View {
        HStack(spacing: 12) {
            Text(providerLabel)
                .font(.system(size: 13.5, weight: .regular))
                .foregroundStyle(.primary)
                .frame(width: 96, alignment: .leading)

            SecureField(
                "",
                text: text,
                prompt: Text(placeholder).foregroundStyle(.secondary.opacity(0.55))
            )
            .textFieldStyle(.plain)
            .font(.system(size: 13.5))
        }
        .frame(maxWidth: .infinity, minHeight: CurioFormMetrics.rowMinHeight)
        .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
        .padding(.vertical, CurioFormMetrics.rowVerticalPadding)
    }

    // MARK: - 1. Spreadsheets, Import & Export Subpage (Unified Apple System Settings Layout)

    private var spreadsheetsAndExportSubpage: some View {
        let activeCol = store.activeCollection ?? store.collections.first

        return ScrollView {
            VStack(alignment: .leading, spacing: CurioFormMetrics.cardSpacing) {
                CurioSectionHeader(activeCol.map { "Active Collection (\($0.name))" } ?? "Active Collection")

                CurioFormCard {
                    CurioFormControlRow("Copy Table to Clipboard", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                        Button("Copy") {
                            store.copyActiveCollectionAsTSVToClipboard()
                        }
                        .curioPillButton()
                        .disabled(activeCol == nil)
                    }

                    CurioFormDivider()

                    CurioFormControlRow("Paste & Sync Rows", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                        Button("Paste") {
                            store.pasteSpreadsheetRowsFromClipboard()
                        }
                        .curioPillButton()
                        .disabled(activeCol == nil)
                    }

                    CurioFormDivider()

                    CurioFormControlRow("Sync Spreadsheet File", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                        Button("Sync…") {
                            onClose?()
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                                store.requestSpreadsheetSyncDialog = true
                            }
                        }
                        .curioPillButton()
                        .disabled(activeCol == nil)
                    }

                    CurioFormDivider()

                    CurioFormControlRow("Export Collection", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                        Button("Export…") {
                            showExportFormatPrompt = true
                        }
                        .curioPillButton()
                        .disabled(activeCol == nil)
                    }
                }

                CurioSectionHeader("New Collection")

                CurioFormCard {
                    CurioFormControlRow("Import Spreadsheet (.csv, .tsv)", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                        Button("Import…") {
                            onClose?()
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                                store.requestCSVImportDialog = true
                            }
                        }
                        .curioPillButton()
                    }
                }

                CurioSectionHeader("Workspace Backup")

                CurioFormCard {
                    CurioFormControlRow("Back Up Workspace", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                        Button("Back Up…") {
                            backupSecretInput = ""
                            showBackupFormatPrompt = true
                        }
                        .curioPillButton()
                    }

                    CurioFormDivider()

                    CurioFormControlRow("Restore from Backup", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                        Button("Restore…") {
                            onClose?()
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                                store.requestWorkspaceImportDialog = true
                            }
                        }
                        .curioPillButton()
                    }
                }
            }
            .padding(.horizontal, CurioFormMetrics.sheetHorizontalPadding)
            .padding(.top, 4)
            .padding(.bottom, 22)
        }
        .curioFluidScroll { settingsHeaderBar }
    }

    // MARK: - 1B. Privacy & Security Subpage (Zero-Trust Apple System Settings Layout)

    private var securityAndPrivacySubpage: some View {
        let _ = store.privacyRefreshRevision
        let policy = CurioPrivacyPolicy.shared

        return ScrollView {
            VStack(alignment: .leading, spacing: CurioFormMetrics.cardSpacing) {
                // Card 1: Top Master Switch Card (Apple Wi-Fi / Lockdown Style)
                CurioFormCard {
                    CurioFormToggleRow(
                        "Offline Mode",
                        isOn: Binding(
                            get: { policy.isOfflineModeEnabled },
                            set: { newVal in
                                policy.isOfflineModeEnabled = newVal
                                store.privacyRefreshRevision &+= 1
                            }
                        ),
                        iconName: "wifi.slash",
                        iconColor: Color(hex: "#007AFF"),
                        subtitle: "Blocks all outbound internet & DNS connections"
                    )

                    CurioFormDivider()

                    CurioFormControlRow("Catalog Providers & Log", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                        Button("Activity…") {
                            showNetworkActivitySheet = true
                        }
                        .curioPillButton()
                    }
                }

                // Card 2: Zero-Knowledge Encryption & Linked Devices
                CurioSectionHeader("Encryption & Sync")

                CurioFormCard {
                    CurioFormControlRow("Decryption Key & Passphrase", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                        Button("Manage…") {
                            showDecryptionKeySheet = true
                        }
                        .curioPillButton()
                    }

                    CurioFormDivider()

                    CurioFormControlRow("Linked Devices & QR Sync", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                        Button("Manage…") {
                            showLinkedDevicesSheet = true
                        }
                        .curioPillButton()
                    }

                    CurioFormDivider()

                    CurioFormControlRow("Auto-Lock", trailingInset: CurioFormMetrics.switchTrailingPadding) {
                        Picker(
                            "",
                            selection: Binding(
                                get: { policy.autoLockTimeoutSeconds },
                                set: { newVal in
                                    policy.autoLockTimeoutSeconds = newVal
                                    store.privacyRefreshRevision &+= 1
                                }
                            )
                        ) {
                            Text("Immediately").tag(1)
                            Text("After 1 Minute").tag(60)
                            Text("After 5 Minutes").tag(300)
                            Text("After 15 Minutes").tag(900)
                            Text("On Quit Only").tag(0)
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                        .fixedSize()
                    }

                    CurioFormDivider()

                    CurioFormControlRow("Protected Sessions", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                        Button("Lock") {
                            store.lockAllProtectedCollections()
                            store.alertBannerMessage = "Locked all protected collections."
                        }
                        .curioPillButton()
                    }
                }

                // Card 3: Protected Collections (AES-256-GCM Record & Media Encryption at Rest)
                CurioSectionHeader("Protected Collections")

                CurioFormCard {
                    ForEach(Array(store.collections.enumerated()), id: \.element.id) { idx, col in
                        CurioFormToggleRow(
                            col.name,
                            isOn: Binding(
                                get: { col.isLocked },
                                set: { val in
                                    var copy = col
                                    copy.isLocked = val
                                    store.updateCollection(copy)
                                }
                            ),
                            iconName: col.iconName,
                            iconColor: Color(hex: col.accentHex)
                        )
                        if idx < store.collections.count - 1 {
                            CurioFormDivider(leadingInset: 46)
                        }
                    }
                }

                // Card 4: Forensic Data Hygiene & Local Surface Controls
                CurioSectionHeader("Data Hygiene & Access")

                CurioFormCard {
                    CurioFormToggleRow(
                        "Strip Photo GPS & Metadata",
                        isOn: Binding(
                            get: { policy.stripImageMetadataOnImport },
                            set: { newVal in
                                policy.stripImageMetadataOnImport = newVal
                                store.privacyRefreshRevision &+= 1
                            }
                        )
                    )

                    CurioFormDivider()

                    CurioFormToggleRow(
                        "Blur Protected Views in Background",
                        isOn: Binding(
                            get: { policy.blurWhenInactive },
                            set: { newVal in
                                policy.blurWhenInactive = newVal
                                store.privacyRefreshRevision &+= 1
                            }
                        )
                    )

                    CurioFormDivider()

                    CurioFormToggleRow(
                        "Block Screen Capture",
                        isOn: Binding(
                            get: { policy.blockScreenCapture },
                            set: { newVal in
                                policy.blockScreenCapture = newVal
                                store.applyWindowScreenCaptureProtection()
                            }
                        )
                    )

                    CurioFormDivider()

                    CurioFormToggleRow(
                        "Allow Apple Shortcuts & Siri",
                        isOn: Binding(
                            get: { policy.allowAppleShortcutsAccess },
                            set: { newVal in
                                policy.allowAppleShortcutsAccess = newVal
                                store.privacyRefreshRevision &+= 1
                            }
                        )
                    )

                    CurioFormDivider()

                    CurioFormToggleRow(
                        "Allow curio:// External Links",
                        isOn: Binding(
                            get: { policy.allowExternalURLScheme },
                            set: { newVal in
                                policy.allowExternalURLScheme = newVal
                                store.privacyRefreshRevision &+= 1
                            }
                        )
                    )

                    CurioFormDivider()

                    CurioFormToggleRow(
                        "Exclude from System Backups",
                        isOn: Binding(
                            get: { policy.excludeFromSystemBackups },
                            set: { newVal in
                                policy.excludeFromSystemBackups = newVal
                                store.applyBackupExclusionPolicy()
                            }
                        )
                    )

                    CurioFormDivider()

                    CurioFormControlRow("Wipe Deleted Free Space", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                        Button("Compact") {
                            do {
                                try store.database.compactAndWipeFreeSpace()
                                store.alertBannerMessage = "Compacted SQLite database and wiped free pages."
                            } catch {
                                store.alertBannerMessage = error.localizedDescription
                            }
                        }
                        .curioPillButton()
                    }

                    CurioFormDivider()

                    CurioFormControlRow("Security & Privacy Audit", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                        Button("Verify…") {
                            showSecurityAuditSheet = true
                        }
                        .curioPillButton()
                    }

                    CurioFormDivider()

                    CurioFormControlRow("Local Diagnostics", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                        Button("Inspect…") {
                            showDiagnosticsSheet = true
                        }
                        .curioPillButton()
                    }
                }
            }
            .padding(.horizontal, CurioFormMetrics.sheetHorizontalPadding)
            .padding(.top, 4)
            .padding(.bottom, 22)
        }
        .curioFluidScroll { settingsHeaderBar }
    }

    private var backupFormatPromptSheet: some View {
        let trimmedSecret = backupSecretInput.trimmingCharacters(in: .whitespacesAndNewlines)

        return VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Back Up Workspace")
                    .font(.system(size: 15, weight: .semibold))
                Text("Save a portable copy of all collections, schemas, and records.")
                    .font(.system(size: 12.5))
                    .foregroundStyle(.secondary)
            }

            CurioFormCard {
                CurioFormControlRow("Format", trailingInset: CurioFormMetrics.switchTrailingPadding) {
                    Picker("", selection: $backupUseEncryption) {
                        Text("Encrypted Archive").tag(true)
                        Text("JSON").tag(false)
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .fixedSize()
                }

                if backupUseEncryption {
                    CurioFormDivider()

                    HStack(spacing: 10) {
                        SecureField(
                            "",
                            text: $backupSecretInput,
                            prompt: Text("Passphrase or 28-character Decryption Key…")
                                .foregroundStyle(.secondary.opacity(0.6))
                        )
                        .textFieldStyle(.plain)
                        .font(.system(size: 13))

                        if !store.vaultKeyManager.isRAMOnlyPassphraseMode {
                            Button("Use Key") {
                                Task {
                                    if let ok = try? await BiometricGate.authenticate(reason: "Use your Curio Decryption Key for encrypted backup"),
                                       ok,
                                       let rk = try? store.vaultKeyManager.ensureProvisionedAndReadRecoveryKey() {
                                        backupSecretInput = rk
                                    }
                                }
                            }
                            .curioPillButton(compact: true)
                        }
                    }
                    .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                    .frame(minHeight: CurioFormMetrics.rowMinHeight)
                }
            }

            Text(
                backupUseEncryption
                    ? "Encrypted with AES-256-GCM and 600,000-round PBKDF2-HMAC-SHA256. Without this passphrase or Decryption Key, the archive cannot be opened by anyone."
                    : "Plaintext JSON archive readable by external scripts and tools."
            )
            .font(.system(size: 11.5))
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 4)

            HStack(spacing: 8) {
                Spacer()
                Button("Cancel") {
                    backupSecretInput = ""
                    showBackupFormatPrompt = false
                }
                .curioPillButton()
                .keyboardShortcut(.cancelAction)

                Button("Save…") {
                    let encrypt = backupUseEncryption
                    let secret = trimmedSecret
                    backupSecretInput = ""
                    showBackupFormatPrompt = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) {
                        if encrypt {
                            exportEncryptedWorkspaceBackupArchive(secret: secret)
                        } else {
                            exportWorkspaceBackupArchive()
                        }
                    }
                }
                .curioPillButton(prominent: true)
                .keyboardShortcut(.defaultAction)
                .disabled(backupUseEncryption && trimmedSecret.count < 6)
            }
            .padding(.top, 2)
        }
        .padding(18)
        .frame(width: 400)
    }

    private var exportFormatPromptSheet: some View {
        let activeCol = store.activeCollection ?? store.collections.first

        return VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Export Collection")
                    .font(.system(size: 15, weight: .semibold))
                if let col = activeCol {
                    Text(col.name)
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                }
            }

            CurioFormCard {
                CurioFormControlRow("Format", trailingInset: CurioFormMetrics.switchTrailingPadding) {
                    Picker("", selection: $selectedExportFormat) {
                        Text("CSV").tag(SpreadsheetExportFormat.csvExcelBOM)
                        Text("TSV").tag(SpreadsheetExportFormat.tsv)
                        Text("Markdown").tag(SpreadsheetExportFormat.markdownTable)
                        Text("JSON").tag(SpreadsheetExportFormat.jsonRecords)
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .fixedSize()
                }
            }

            Text(exportFormatSubtitle(selectedExportFormat))
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 4)

            HStack(spacing: 8) {
                Spacer()
                Button("Cancel") {
                    showExportFormatPrompt = false
                }
                .curioPillButton()
                .keyboardShortcut(.cancelAction)

                Button("Export…") {
                    let chosenFormat = selectedExportFormat
                    let colID = activeCol?.id
                    showExportFormatPrompt = false
                    if let colID {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) {
                            saveExportedCollection(colID, format: chosenFormat)
                        }
                    }
                }
                .curioPillButton(prominent: true)
                .keyboardShortcut(.defaultAction)
                .disabled(activeCol == nil)
            }
            .padding(.top, 2)
        }
        .padding(18)
        .frame(width: 356)
    }

    private func exportFormatSubtitle(_ format: SpreadsheetExportFormat) -> String {
        switch format {
        case .csvUTF8, .csvExcelBOM:
            return "UTF-8 CSV formatted for Apple Numbers and Microsoft Excel."
        case .tsv:
            return "Tab-separated rows ideal for Google Sheets and text pipelines."
        case .markdownTable:
            return "Formatted Markdown table ready for Obsidian, Notion, or documentation."
        case .jsonRecords:
            return "Structured JSON records including evaluated Formula and Rollup values."
        }
    }

    private func saveExportedCollection(_ collectionID: UUID, format: SpreadsheetExportFormat) {
        guard let payload = store.exportCollectionTable(
            collectionID: collectionID,
            format: format,
            useVisibleFilter: true
        ) else { return }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = payload.filename
        switch format {
        case .csvUTF8, .csvExcelBOM:
            panel.allowedContentTypes = [.commaSeparatedText]
        case .tsv:
            panel.allowedContentTypes = [.tabSeparatedText, .plainText]
        case .markdownTable:
            panel.allowedContentTypes = [.plainText]
        case .jsonRecords:
            panel.allowedContentTypes = [.json]
        }
        if panel.runModal() == .OK, let dest = panel.url {
            try? Data(payload.content.utf8).write(to: dest, options: .atomic)
            store.alertBannerMessage = "Exported \(payload.filename)."
        }
    }

    private func exportWorkspaceBackupArchive() {
        guard let data = try? store.exportFullWorkspaceArchiveData() else { return }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "Curio-Workspace-Backup.json"
        panel.allowedContentTypes = [.json]
        if panel.runModal() == .OK, let dest = panel.url {
            try? data.write(to: dest, options: .atomic)
            store.alertBannerMessage = "Saved workspace backup archive."
        }
    }

    private func exportEncryptedWorkspaceBackupArchive(secret: String) {
        do {
            let data = try store.exportEncryptedWorkspaceArchiveData(secret: secret)
            let panel = NSSavePanel()
            panel.nameFieldStringValue = "Curio-Workspace-Backup.curioarchive"
            panel.allowedContentTypes = [.data]
            panel.allowsOtherFileTypes = true
            if panel.runModal() == .OK, let dest = panel.url {
                try data.write(to: dest, options: .atomic)
                store.alertBannerMessage = "Saved encrypted .curioarchive backup."
            }
        } catch {
            store.alertBannerMessage = error.localizedDescription
        }
    }

    // MARK: - 2. Siri & Apple Shortcuts Subpage

    private var shortcutsGallerySubpage: some View {
        let _ = store.privacyRefreshRevision
        let policy = CurioPrivacyPolicy.shared
        let activityCount = policy.shortcutsActivityLog.count

        return ScrollView {
            VStack(alignment: .leading, spacing: CurioFormMetrics.cardSpacing) {
                HStack(spacing: 8) {
                    AppleShortcutsLinkButton()
                    Spacer()
                    Button {
                        onClose?()
                        DispatchQueue.main.asyncAfter(deadline: .now() + (onClose == nil ? 0.0 : 0.12)) {
                            store.showQuickRecipesSheet = true
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "wand.and.stars")
                                .font(.system(size: 11.5, weight: .semibold))
                            Text("Quick Recipes…")
                                .font(.system(size: 12.5, weight: .medium))
                        }
                    }
                    .curioPillButton()
                }
                .padding(.horizontal, 2)
                .padding(.top, 2)

                CurioSectionHeader("iCloud Shortcuts Privacy")

                CurioFormCard {
                    CurioFormToggleRow(
                        "Hide Names in iCloud Shortcuts",
                        isOn: Binding(
                            get: { policy.useBlindShortcutAliases },
                            set: { newVal in
                                policy.useBlindShortcutAliases = newVal
                                store.privacyRefreshRevision &+= 1
                                CurioShortcutsProvider.updateAppShortcutParameters()
                            }
                        ),
                        iconName: "eye.slash.fill",
                        iconColor: Color(hex: "#5856D6"),
                        subtitle: "Stores blind CUR-XXXX aliases inside Apple Shortcuts instead of real collection names"
                    )

                    CurioFormDivider()

                    CurioFormControlRow("Shortcuts Activity", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                        Button(activityCount == 0 ? "Inspect…" : "\(activityCount) Recent…") {
                            withAnimation(CurioMotion.fluidSpring) {
                                subpage = .shortcutsActivity
                            }
                        }
                        .curioPillButton()
                    }
                }

                if !store.collections.isEmpty {
                    CurioSectionHeader("Collection Shortcuts Access")

                    CurioFormCard {
                        ForEach(Array(store.collections.enumerated()), id: \.element.id) { idx, col in
                            HStack(spacing: 10) {
                                Image(systemName: col.iconName)
                                    .font(.system(size: 12.5, weight: .semibold))
                                    .foregroundStyle(Color(hex: col.accentHex))
                                    .frame(width: 20)

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(col.name)
                                        .font(.system(size: 13.5, weight: .regular))
                                        .foregroundStyle(.primary)
                                        .lineLimit(1)

                                    Button {
                                        NSPasteboard.general.clearContents()
                                        NSPasteboard.general.setString(col.shortcutsAliasCode, forType: .string)
                                        store.alertBannerMessage = "Copied Blind Alias \(col.shortcutsAliasCode)."
                                    } label: {
                                        HStack(spacing: 4) {
                                            Text(col.shortcutsAliasCode)
                                                .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                                            Image(systemName: "doc.on.doc")
                                                .font(.system(size: 9.5))
                                        }
                                        .foregroundStyle(.secondary)
                                    }
                                    .buttonStyle(.plain)
                                    .help("Copy Blind Alias token for Apple Shortcuts")
                                }

                                Spacer(minLength: 8)

                                Picker(
                                    "",
                                    selection: Binding(
                                        get: { col.shortcutsPolicy },
                                        set: { newPolicy in
                                            var copy = col
                                            copy.shortcutsPolicy = newPolicy
                                            store.updateCollection(copy)
                                            CurioShortcutsProvider.updateAppShortcutParameters()
                                        }
                                    )
                                ) {
                                    ForEach(CollectionShortcutsPolicy.allCases) { p in
                                        Text(p.displayName).tag(p)
                                    }
                                }
                                .labelsHidden()
                                .pickerStyle(.menu)
                                .fixedSize()
                            }
                            .frame(maxWidth: .infinity, minHeight: CurioFormMetrics.rowMinHeight)
                            .padding(.leading, CurioFormMetrics.rowLeadingPadding)
                            .padding(.trailing, CurioFormMetrics.switchTrailingPadding)
                            .padding(.vertical, 6)

                            if idx < store.collections.count - 1 {
                                CurioFormDivider(leadingInset: 46)
                            }
                        }
                    }
                }

                CurioSectionHeader("Actions")

                // Group A: Documents & Online Catalog
                CurioFormCard {
                    shortcutCompactActionRow(
                        symbol: "plus.circle.fill",
                        color: "#007AFF",
                        title: "Add Document",
                        shortcutFileName: "Add Document in Curio",
                        infoMessage: "Create a document with Title, Pin toggle, and multi-field 'Key = Value' lines or JSON (including cross-document links).",
                        infoSteps: [
                            "Pick a target Collection and enter the Document Title.",
                            "Optionally pass 'Field Name = Value' lines or JSON to populate multiple fields in one step.",
                            "Link Document Reference fields by passing a target record's Short ID or Title."
                        ],
                        infoExample: "Amount = 14.99\nDuration = Month\nActive = true"
                    )
                    CurioFormDivider(leadingInset: 54)
                    shortcutCompactActionRow(
                        symbol: "pencil.circle.fill",
                        color: "#0A84FF",
                        title: "Update Document",
                        shortcutFileName: "Update Document in Curio",
                        infoMessage: "Updates one or multiple fields (and optional Pin status) on an existing Curio document.",
                        infoSteps: [
                            "Pass a Document returned by Find Documents (or pick one directly).",
                            "Provide updated 'Field Name = New Value' lines or a JSON object."
                        ],
                        infoExample: "Status = Completed\nRating = 5"
                    )
                    CurioFormDivider(leadingInset: 54)
                    shortcutCompactActionRow(
                        symbol: "sparkles",
                        color: "#34C759",
                        title: "Auto-Fill Document from Online Catalog",
                        shortcutFileName: "Auto-Fill from Catalog in Curio",
                        infoMessage: "Pass a book ISBN, movie, album, or topic — Curio fetches metadata and saves cover artwork into MediaVault automatically.",
                        infoSteps: [
                            "Select a Collection and pass a search query, title, or ISBN.",
                            "Curio queries OpenLibrary, iTunes, MusicBrainz, Wikipedia, or your configured Keychain catalog keys."
                        ],
                        infoExample: "Query: \"Dune Frank Herbert\" → Auto-fills Author, Year & Cover"
                    )
                    CurioFormDivider(leadingInset: 54)
                    shortcutCompactActionRow(
                        symbol: "trash.fill",
                        color: "#FF3B30",
                        title: "Delete Document",
                        shortcutFileName: "Delete Document in Curio",
                        infoMessage: "Deletes a document from Curio while preserving an in-app Undo snapshot.",
                        infoSteps: [
                            "Pass a Document entity from Find Documents or select a specific record.",
                            "Enable Shortcuts confirmation if automating bulk cleanups."
                        ],
                        infoExample: nil
                    )
                }

                // Group B: Search, Field Reading & Summaries
                CurioFormCard {
                    shortcutCompactActionRow(
                        symbol: "magnifyingglass",
                        color: "#5856D6",
                        title: "Find Documents",
                        shortcutFileName: "Find Documents in Curio",
                        infoMessage: "Instant SQLite FTS5 full-text search across all unlocked collections or a specific collection, with optional Pinned filter.",
                        infoSteps: [
                            "Enter a search query (or leave blank to list documents in a collection).",
                            "Optionally filter by Collection, Pinned Only, and Maximum Results."
                        ],
                        infoExample: "Find documents matching \"Active\" in Subscriptions"
                    )
                    CurioFormDivider(leadingInset: 54)
                    shortcutCompactActionRow(
                        symbol: "doc.text.magnifyingglass",
                        color: "#AF52DE",
                        title: "Get Document Field or JSON",
                        shortcutFileName: "Get Document Field in Curio",
                        infoMessage: "Reads any field value (evaluating live Formulas & Rollups) from a document, or returns full JSON when Field Name is blank.",
                        infoSteps: [
                            "Pass a Document from Find Documents or Add Document.",
                            "Enter a Field Name (e.g. 'Monthly Cost'), or leave blank to get all fields as JSON."
                        ],
                        infoExample: "Field Name: \"Monthly Cost\" → Returns live Formula result"
                    )
                    CurioFormDivider(leadingInset: 54)
                    shortcutCompactActionRow(
                        symbol: "chart.bar.xaxis",
                        color: "#FF9500",
                        title: "Calculate Collection Summary",
                        shortcutFileName: "Calculate Summary in Curio",
                        infoMessage: "Ask Siri or Shortcuts for live Sum, Average, Minimum, Maximum, Count, or Summary Bar overviews on any collection.",
                        infoSteps: [
                            "Choose a Collection and Summary Metric (Overview, Sum, Average, Min, Max, Count).",
                            "Specify a numeric or Formula Field Name when calculating a field aggregate."
                        ],
                        infoExample: nil
                    )
                }

                // Group C: Spreadsheets, Collections & Navigation
                CurioFormCard {
                    shortcutCompactActionRow(
                        symbol: "arrow.triangle.2.circlepath",
                        color: "#00C7BE",
                        title: "Sync Spreadsheet into Collection",
                        shortcutFileName: "Sync Spreadsheet into Curio",
                        infoMessage: "Idempotently upserts CSV or TSV rows from Apple Numbers, Excel, or Google Sheets by Short ID or Title without duplicates.",
                        infoSteps: [
                            "Pass either a .csv / .tsv file or raw CSV/TSV clipboard/text.",
                            "Matching Short IDs or Titles update in place; new rows are appended."
                        ],
                        infoExample: nil
                    )
                    CurioFormDivider(leadingInset: 54)
                    shortcutCompactActionRow(
                        symbol: "tablecells.fill",
                        color: "#30B0C7",
                        title: "Export Collection to Spreadsheet",
                        shortcutFileName: "Export Spreadsheet from Curio",
                        infoMessage: "Exports any collection (with evaluated Formulas & Rollups) as a CSV, TSV, Markdown Table, or JSON file.",
                        infoSteps: [
                            "Select a Collection and choose CSV (Excel/Numbers), TSV, Markdown, or JSON.",
                            "Chain the returned file into Save File, Share, or Numbers/Excel actions."
                        ],
                        infoExample: nil
                    )
                    CurioFormDivider(leadingInset: 54)
                    shortcutCompactActionRow(
                        symbol: "folder.fill.badge.plus",
                        color: "#007AFF",
                        title: "Create Collection",
                        shortcutFileName: "Create Collection in Curio",
                        infoMessage: "Creates a new collection from any built-in starter template (Books, Subscriptions, Movies, Inventory, etc.) or a blank schema.",
                        infoSteps: [
                            "Enter a Collection Name and pick a starter Template or Blank Custom Collection."
                        ],
                        infoExample: nil
                    )
                    CurioFormDivider(leadingInset: 54)
                    shortcutCompactActionRow(
                        symbol: "macwindow",
                        color: "#5856D6",
                        title: "Open Collection",
                        shortcutFileName: "Open Collection in Curio",
                        infoMessage: "Brings Curio to the front and opens the selected collection (with an option to jump straight into Swift Charts Explorer).",
                        infoSteps: [
                            "Pick a Collection and optionally toggle Open Charts Explorer on."
                        ],
                        infoExample: nil
                    )
                    CurioFormDivider(leadingInset: 54)
                    shortcutCompactActionRow(
                        symbol: "doc.richtext.fill",
                        color: "#34C759",
                        title: "Open Document",
                        shortcutFileName: "Open Document in Curio",
                        infoMessage: "Brings Curio to the front and opens a specific document directly in the detail inspector.",
                        infoSteps: [
                            "Select a specific Document or pass one from Find Documents."
                        ],
                        infoExample: nil
                    )
                }

                CurioSectionHeader("Quick Capture")

                CurioFormCard {
                    CurioFormControlRow("Sample curio:// Link", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                        Button("Copy") {
                            let sample = "curio://add?collection=Personal%20Library&title=Neuromancer"
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(sample, forType: .string)
                            store.alertBannerMessage = "Copied curio:// quick-capture URL."
                        }
                        .curioPillButton()
                    }
                }

                settingsFooterCaption("curio://add?collection=Subscriptions&title=Linear&Amount=10&Duration=Month", monospaced: true)
            }
            .padding(.horizontal, CurioFormMetrics.sheetHorizontalPadding)
            .padding(.top, 4)
            .padding(.bottom, 22)
        }
        .curioFluidScroll { settingsHeaderBar }
    }

    private var shortcutsActivitySubpage: some View {
        let _ = store.privacyRefreshRevision
        let entries = CurioPrivacyPolicy.shared.shortcutsActivityLog

        return ScrollView {
            VStack(alignment: .leading, spacing: CurioFormMetrics.cardSpacing) {
                HStack {
                    CurioSectionHeader("Session Shortcuts Log")
                    Spacer()
                    if !entries.isEmpty {
                        Button("Clear") {
                            CurioPrivacyPolicy.shared.clearShortcutsActivityLog()
                            store.privacyRefreshRevision &+= 1
                        }
                        .curioPillButton(compact: true)
                    }
                }

                CurioFormCard {
                    if entries.isEmpty {
                        VStack(spacing: 6) {
                            Image(systemName: "checkmark.shield")
                                .font(.system(size: 20, weight: .medium))
                                .foregroundStyle(.secondary)
                            Text("No Shortcuts Activity in This Session")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(.primary)
                            Text("Invocations from Apple Shortcuts and Siri appear here in volatile RAM and are never saved to disk.")
                                .font(.system(size: 11.5))
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 22)
                        .padding(.horizontal, 16)
                    } else {
                        ForEach(Array(entries.enumerated()), id: \.element.id) { idx, entry in
                            let isBlocked = entry.status.localizedCaseInsensitiveContains("block")
                                || entry.status.localizedCaseInsensitiveContains("denied")
                                || entry.status.localizedCaseInsensitiveContains("cancel")

                            HStack(alignment: .top, spacing: 10) {
                                Image(systemName: isBlocked ? "hand.raised.fill" : "sparkles")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(isBlocked ? Color.orange : Color.accentColor)
                                    .frame(width: 18)
                                    .padding(.top, 2)

                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 6) {
                                        Text(entry.actionName)
                                            .font(.system(size: 13, weight: .medium))
                                            .foregroundStyle(.primary)
                                        Spacer()
                                        Text(entry.timestamp.formatted(date: .omitted, time: .standard))
                                            .font(.system(size: 11, design: .monospaced))
                                            .foregroundStyle(.tertiary)
                                    }
                                    HStack(spacing: 6) {
                                        Text(entry.targetLabel)
                                            .font(.system(size: 11.5, design: .monospaced))
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                        Spacer()
                                        Text(entry.status)
                                            .font(.system(size: 11, weight: .medium))
                                            .foregroundStyle(isBlocked ? Color.orange : .secondary)
                                            .lineLimit(1)
                                    }
                                }
                            }
                            .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                            .padding(.vertical, 9)

                            if idx < entries.count - 1 {
                                CurioFormDivider(leadingInset: 42)
                            }
                        }
                    }
                }

                settingsFooterCaption("RAM-only log: entries exist solely in memory while Curio is open and clear automatically on quit.")
            }
            .padding(.horizontal, CurioFormMetrics.sheetHorizontalPadding)
            .padding(.top, 4)
            .padding(.bottom, 22)
        }
        .curioFluidScroll { settingsHeaderBar }
    }

    private func shortcutCompactActionRow(
        symbol: String,
        color: String,
        title: String,
        shortcutFileName: String,
        infoMessage: String,
        infoSteps: [String],
        infoExample: String?
    ) -> some View {
        HStack(spacing: 12) {
            CurioSettingsBadgeIcon(systemName: symbol, colorHex: color)

            HStack(spacing: 5) {
                Text(title)
                    .font(.system(size: 13.5, weight: .regular))
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                CurioInfoTooltipButton(
                    title: title,
                    message: infoMessage,
                    steps: infoSteps,
                    example: infoExample
                )
            }

            Spacer(minLength: 8)

            Button("Add") {
                openStarterShortcutInAppleShortcuts(named: shortcutFileName)
            }
            .curioPillButton()
            .help("Create a new Shortcut in Apple Shortcuts with '\(title)'")
        }
        .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
        .padding(.vertical, 9)
    }

    private func openStarterShortcutInAppleShortcuts(named shortcutFileName: String) {
        let bundledURL = Bundle.main.url(
            forResource: shortcutFileName,
            withExtension: "shortcut",
            subdirectory: "StarterShortcuts"
        ) ?? Bundle.main.url(forResource: shortcutFileName, withExtension: "shortcut")

        if let src = bundledURL {
            let tempDir = FileManager.default.temporaryDirectory
                .appendingPathComponent("CurioShortcuts", isDirectory: true)
            try? FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
            let destURL = tempDir.appendingPathComponent("\(shortcutFileName).shortcut")
            try? FileManager.default.removeItem(at: destURL)
            if (try? FileManager.default.copyItem(at: src, to: destURL)) != nil {
                NSWorkspace.shared.open(destURL)
                return
            }
            NSWorkspace.shared.open(src)
        } else if let fallback = URL(string: "shortcuts://create-shortcut") {
            NSWorkspace.shared.open(fallback)
        }
    }

    // MARK: - 3. Data Queries & Local API Subpage (Apple Wi-Fi / Voice Control Master-Switch Style)

    private var dataBridgeSubpage: some View {
        let activeCol = store.activeCollection ?? store.collections.first

        return ScrollView {
            VStack(alignment: .leading, spacing: CurioFormMetrics.cardSpacing) {
                CurioFormCard {
                    // Top Master Switch Row (Apple System Settings Wi-Fi / Voice Control pattern)
                    HStack(alignment: .center, spacing: 12) {
                        CurioSettingsBadgeIcon(systemName: "network", colorHex: "#00C7BE")

                        VStack(alignment: .leading, spacing: 2) {
                            Text("Local Data Bridge")
                                .font(.system(size: 13.5, weight: .medium))
                                .foregroundStyle(.primary)

                            HStack(spacing: 5) {
                                Circle()
                                    .fill(dataBridge.isRunning ? Color.green : Color.secondary.opacity(0.45))
                                    .frame(width: 7, height: 7)
                                Text(dataBridge.isRunning ? dataBridge.statusMessage : "Localhost 127.0.0.1 REST & live spreadsheet feed server.")
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(2)
                            }
                        }

                        Spacer(minLength: 12)

                        Toggle("", isOn: $dataBridge.isEnabled)
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .controlSize(.regular)
                            .fixedSize()
                            .accessibilityLabel("Local Data Bridge")
                    }
                    .padding(.leading, CurioFormMetrics.rowLeadingPadding)
                    .padding(.trailing, CurioFormMetrics.switchTrailingPadding)
                    .padding(.vertical, 11)

                    CurioFormDivider()

                    CurioFormControlRow("Port", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                        TextField("Port", text: $portInputText)
                            .textFieldStyle(.roundedBorder)
                            .font(.system(size: 12.5, design: .monospaced))
                            .frame(width: 76)
                            .onSubmit {
                                if let p = UInt16(portInputText), p >= 1024 {
                                    dataBridge.port = p
                                }
                            }
                    }

                    CurioFormDivider()

                    CurioFormToggleRow(
                        "Read-Only Feed Token",
                        isOn: $dataBridge.allowSpreadsheetFeedToken
                    )

                    CurioFormDivider()

                    CurioFormControlRow("Bearer API Token", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                        Button("Copy") {
                            ConcealedClipboard.copySecret(dataBridge.bearerToken)
                            store.alertBannerMessage = "Copied Keychain Bearer API token (concealed, expires in 30s)."
                        }
                        .curioPillButton()
                    }

                    CurioFormDivider()

                    CurioFormControlRow("Reset Credentials", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                        Button("Rotate") {
                            dataBridge.rotateTokens()
                            store.alertBannerMessage = "Rotated Data Bridge tokens in Keychain."
                        }
                        .curioPillButton()
                    }
                }

                if let col = activeCol {
                    CurioSectionHeader("Quick Integration (\(col.name))")

                    CurioFormCard {
                        CurioFormControlRow("Live CSV Feed URL", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                            Button("Copy") {
                                let url = dataBridge.liveCSVFeedURL(for: col)
                                ConcealedClipboard.copySecret(url)
                                store.alertBannerMessage = "Copied live CSV feed URL (concealed, expires in 30s)."
                            }
                            .curioPillButton()
                        }

                        CurioFormDivider()

                        CurioFormControlRow("cURL JSON Command", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                            Button("Copy") {
                                let cmd = "curl -s -H \"Authorization: Bearer \(dataBridge.bearerToken)\" \"\(dataBridge.baseURLString)/collections/\(col.id.uuidString)/documents\""
                                ConcealedClipboard.copySecret(cmd)
                                store.alertBannerMessage = "Copied curl JSON command (concealed, expires in 30s)."
                            }
                            .curioPillButton()
                        }
                    }
                }
            }
            .padding(.horizontal, CurioFormMetrics.sheetHorizontalPadding)
            .padding(.top, 4)
            .padding(.bottom, 22)
        }
        .curioFluidScroll { settingsHeaderBar }
    }

    // MARK: - 4. Interactive Quick Guide (Cards -> In-Depth Step-by-Step Detail Page)

    private var quickGuideTopicsSubpage: some View {
        ScrollView {
            VStack(spacing: 10) {
                ForEach(QuickGuideTopic.allCases) { topic in
                    Button {
                        withAnimation(CurioMotion.fluidSpring) {
                            selectedGuideTopic = topic
                        }
                    } label: {
                        HStack(spacing: 12) {
                            CurioSettingsBadgeIcon(systemName: topic.iconName, colorHex: topic.colorHex)
                            Text(topic.numberTitle)
                                .font(.system(size: 13.5, weight: .semibold))
                                .foregroundStyle(.primary)
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(.tertiary)
                        }
                        .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                        .padding(.vertical, 12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .curioGroupedCard(cornerRadius: CurioFormMetrics.cardCornerRadius)
                        .contentShape(RoundedRectangle(cornerRadius: CurioFormMetrics.cardCornerRadius, style: .continuous))
                    }
                    .buttonStyle(FluidInteractiveCardStyle())
                    .focusEffectDisabled()
                }
            }
            .padding(.horizontal, CurioFormMetrics.sheetHorizontalPadding)
            .padding(.top, 4)
            .padding(.bottom, 22)
        }
        .curioFluidScroll { settingsHeaderBar }
    }

    private func quickGuideDetailPage(_ topic: QuickGuideTopic) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: CurioFormMetrics.cardSpacing) {
                CurioFormCard {
                    HStack(alignment: .top, spacing: 12) {
                        CurioSettingsBadgeIcon(systemName: topic.iconName, colorHex: topic.colorHex)
                        Text(topic.overview)
                            .font(.system(size: 13))
                            .foregroundStyle(.primary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(CurioFormMetrics.rowLeadingPadding)
                }

                CurioSectionHeader("How to Use It")

                CurioFormCard {
                    ForEach(Array(topic.steps.enumerated()), id: \.offset) { idx, step in
                        HStack(alignment: .top, spacing: 11) {
                            Text("\(idx + 1)")
                                .font(.system(size: 11.5, weight: .bold, design: .rounded))
                                .foregroundStyle(Color(hex: topic.colorHex))
                                .frame(width: 22, height: 22)
                                .background(
                                    Circle()
                                        .fill(Color(hex: topic.colorHex).opacity(0.14))
                                )

                            VStack(alignment: .leading, spacing: 2.5) {
                                Text(step.heading)
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(.primary)
                                Text(step.detail)
                                    .font(.system(size: 12))
                                    .foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                        .padding(.vertical, 11)

                        if idx < topic.steps.count - 1 {
                            CurioFormDivider(leadingInset: 47)
                        }
                    }
                }

                CurioSectionHeader("Shortcuts & Examples")

                CurioFormCard {
                    Text(topic.codeOrShortcutExample)
                        .font(.system(size: 11.5, design: .monospaced))
                        .foregroundStyle(.primary)
                        .textSelection(.enabled)
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(Color.primary.opacity(0.045))
                        )
                        .padding(12)
                }

                CurioSectionHeader("Helpful Tips")

                CurioFormCard {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(Array(topic.helpfulTips.enumerated()), id: \.offset) { _, tip in
                            HStack(alignment: .top, spacing: 8) {
                                Image(systemName: "lightbulb.fill")
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(.orange)
                                    .padding(.top, 2)
                                Text(tip)
                                    .font(.system(size: 12))
                                    .foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                    .padding(CurioFormMetrics.rowLeadingPadding)

                    if topic == .spreadsheetsImportExport {
                        CurioFormDivider()
                        CurioFormControlRow("Spreadsheets, Import & Export", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                            Button("Open") {
                                withAnimation(CurioMotion.fluidSpring) {
                                    selectedGuideTopic = nil
                                    subpage = .spreadsheetsAndExport
                                }
                            }
                            .curioPillButton()
                        }
                    } else if topic == .shortcutsAndDataBridge {
                        CurioFormDivider()
                        CurioFormControlRow("Siri & Apple Shortcuts", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                            Button("Open") {
                                withAnimation(CurioMotion.fluidSpring) {
                                    selectedGuideTopic = nil
                                    subpage = .shortcuts
                                }
                            }
                            .curioPillButton()
                        }
                        #if !CURIO_APP_STORE
                        CurioFormDivider()
                        CurioFormControlRow("Data Queries & Local API", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                            Button("Open") {
                                portInputText = "\(dataBridge.port)"
                                withAnimation(CurioMotion.fluidSpring) {
                                    selectedGuideTopic = nil
                                    subpage = .dataBridge
                                }
                            }
                            .curioPillButton()
                        }
                        #endif
                    }
                }
            }
            .padding(.horizontal, CurioFormMetrics.sheetHorizontalPadding)
            .padding(.top, 4)
            .padding(.bottom, 22)
        }
        .curioFluidScroll { settingsHeaderBar }
    }
}

// MARK: - 10. Curio Pro Lifetime Unlock Sheet

public struct CurioProPaywallSheet: View {
    @Bindable var proStore: CurioProStore
    public let activeCollectionName: String?
    public let activeCollectionDocCount: Int?
    public var onOpenActivationKeySettings: (() -> Void)?

    @Environment(\.dismiss) private var dismiss
    @State private var showingInlineActivationPage: Bool = false

    public init(
        proStore: CurioProStore,
        activeCollectionName: String? = nil,
        activeCollectionDocCount: Int? = nil,
        onOpenActivationKeySettings: (() -> Void)? = nil
    ) {
        self.proStore = proStore
        self.activeCollectionName = activeCollectionName
        self.activeCollectionDocCount = activeCollectionDocCount
        self.onOpenActivationKeySettings = onOpenActivationKeySettings
    }

    public var body: some View {
        Group {
            if showingInlineActivationPage {
                ScrollView {
                    ActivationKeySettingsBody(proStore: proStore)
                        .padding(.horizontal, CurioFormMetrics.sheetHorizontalPadding)
                        .padding(.top, 4)
                        .padding(.bottom, 22)
                }
                .curioFluidScroll {
                    HStack(spacing: 10) {
                        Button {
                            withAnimation(CurioMotion.fluidSpring) {
                                showingInlineActivationPage = false
                            }
                        } label: {
                            Image(systemName: "chevron.left")
                                .font(.system(size: 13, weight: .semibold))
                                .frame(width: 22, height: 22)
                        }
                        .curioGlassButton(shape: .circle)
                        .accessibilityLabel("Back to Curio Pro")

                        Text("Activation Key")
                            .font(.system(size: 14, weight: .semibold))

                        Spacer()
                    }
                    .padding(.horizontal, 20)
                    .frame(height: 52)
                }
            } else {
                paywallMainBody
            }
        }
        .frame(width: 468, height: proStore.channel == .directDMG && !proStore.isProUnlocked ? 536 : 500)
        .task {
            if proStore.lifetimeProduct == nil {
                await proStore.refreshStoreKitState()
            }
        }
    }

    private var paywallMainBody: some View {
        ScrollView {
            VStack(spacing: CurioFormMetrics.cardSpacing) {
                heroHeader

                if !proStore.isProUnlocked,
                   let colName = activeCollectionName,
                   let count = activeCollectionDocCount {
                    freeTierProgressCard(collectionName: colName, count: count)
                }

                benefitsCard

                if proStore.isProUnlocked {
                    activeEntitlementCard
                } else {
                    purchaseOrActivationSection
                }

                if let status = proStore.purchaseStatusMessage, !status.isEmpty {
                    feedbackBanner(message: status, isError: false)
                } else if let err = proStore.purchaseErrorMessage, !err.isEmpty {
                    feedbackBanner(message: err, isError: true)
                }

                #if DEBUG
                debugOverrideCard
                #endif

                legalFooter
            }
            .padding(.horizontal, CurioFormMetrics.sheetHorizontalPadding)
            .padding(.top, 4)
            .padding(.bottom, 20)
        }
        .curioFluidScroll {
            headerBar
                .padding(.horizontal, CurioFormMetrics.sheetHorizontalPadding)
                .padding(.top, 14)
                .padding(.bottom, 8)
        }
    }

    private var headerBar: some View {
        HStack {
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 11.5, weight: .semibold))
                    .frame(width: 22, height: 22)
            }
            .curioGlassButton(shape: .circle)
            .accessibilityLabel("Close Curio Pro")

            Spacer()

            if proStore.isProUnlocked {
                Text("Lifetime Active")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(Color(hex: "#34C759"))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(
                        Capsule()
                            .fill(Color(hex: "#34C759").opacity(0.14))
                    )
            }
        }
    }

    private var heroHeader: some View {
        VStack(spacing: 8) {
            ZStack {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color(hex: "#5856D6"), Color(hex: "#007AFF")],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 52, height: 52)
                    .shadow(color: Color(hex: "#007AFF").opacity(0.24), radius: 10, x: 0, y: 4)

                Image(systemName: "crown.fill")
                    .font(.system(size: 23, weight: .semibold))
                    .foregroundStyle(.white)
            }
            .padding(.top, 2)

            Text("Curio Pro")
                .font(.system(size: 22, weight: .bold))
                .tracking(-0.3)

            Text(
                proStore.isProUnlocked
                    ? "Thank you for supporting independent native Mac software. Every collection in your workspace supports unlimited documents."
                    : "Unlimited collections and up to \(CurioProStore.freeDocumentCapPerCollection) documents per collection are always free. Unlock unlimited documents everywhere with one lifetime purchase."
            )
            .font(.system(size: 13))
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            .lineSpacing(2)
            .padding(.horizontal, 8)
        }
    }

    private func freeTierProgressCard(collectionName: String, count: Int) -> some View {
        let cap = CurioProStore.freeDocumentCapPerCollection
        let clamped = min(cap, max(0, count))
        let ratio = Double(clamped) / Double(cap)
        let atCap = count >= cap

        return CurioFormCard {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(collectionName)
                        .font(.system(size: 13, weight: .medium))
                        .lineLimit(1)
                    Spacer()
                    Text("\(count) of \(cap) free documents")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(atCap ? Color(hex: "#FF9500") : .secondary)
                        .monospacedDigit()
                }

                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(Color.primary.opacity(0.08))
                        Capsule()
                            .fill(atCap ? Color(hex: "#FF9500") : Color.accentColor)
                            .frame(width: max(6, geo.size.width * ratio))
                    }
                }
                .frame(height: 6)
            }
            .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
            .padding(.vertical, 11)
        }
    }

    private var benefitsCard: some View {
        CurioFormCard {
            VStack(alignment: .leading, spacing: 10) {
                proFeatureRow(
                    icon: "infinity",
                    colorHex: "#007AFF",
                    text: "Unlimited documents in every collection & sub-collection"
                )
                proFeatureRow(
                    icon: "function",
                    colorHex: "#5856D6",
                    text: "All 22 field types, live formulas, cross-links & Swift Charts"
                )
                proFeatureRow(
                    icon: "lock.shield.fill",
                    colorHex: "#34C759",
                    text: "100% local SQLite database, Touch ID & AES-256 secret fields"
                )
                proFeatureRow(
                    icon: proStore.channel == .appStore ? "person.2.fill" : "key.fill",
                    colorHex: "#FF9500",
                    text: proStore.channel == .appStore
                        ? "Includes Apple Family Sharing across all your Macs"
                        : "Offline-verifiable license stored securely in macOS Keychain"
                )
            }
            .padding(CurioFormMetrics.rowLeadingPadding)
        }
    }

    private func proFeatureRow(icon: String, colorHex: String, text: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(Color(hex: colorHex))
                .frame(width: 20)
            Text(text)
                .font(.system(size: 13))
                .foregroundStyle(.primary)
            Spacer(minLength: 0)
        }
    }

    private var activeEntitlementCard: some View {
        CurioFormCard {
            VStack(spacing: 0) {
                HStack {
                    Label("Curio Pro - Lifetime", systemImage: "checkmark.seal.fill")
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(Color(hex: "#34C759"))
                    Spacer()
                    Text("Unlocked")
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                .frame(minHeight: CurioFormMetrics.rowMinHeight)

                if let summary = proStore.activeEntitlementSummary {
                    CurioFormDivider()
                    HStack {
                        Text("Entitlement")
                            .font(.system(size: 13))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text(summary)
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                    }
                    .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                    .frame(minHeight: CurioFormMetrics.rowMinHeight)
                }

                #if !CURIO_APP_STORE
                if proStore.channel == .directDMG, proStore.activatedDirectLicense != nil {
                    CurioFormDivider()
                    HStack {
                        Text("Mac Activation")
                            .font(.system(size: 13))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("Deactivate This Mac") {
                            proStore.deactivateDirectLicense()
                        }
                        .curioPillButton()
                    }
                    .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                    .frame(minHeight: CurioFormMetrics.rowMinHeight)
                }
                #endif
            }
        }
    }

    @ViewBuilder
    private var purchaseOrActivationSection: some View {
        switch proStore.channel {
        case .appStore:
            VStack(spacing: 10) {
                HStack(spacing: 10) {
                    Button(proStore.isRestoring ? "Restoring…" : "Restore Purchase") {
                        Task { await proStore.restorePurchases() }
                    }
                    .curioPillButton()
                    .disabled(proStore.isPurchasing || proStore.isRestoring)

                    Button(
                        proStore.isPurchasing
                            ? "Purchasing…"
                            : "Unlock Lifetime Pro — \(proStore.formattedLifetimePrice)"
                    ) {
                        Task { await proStore.purchaseLifetimeUnlock() }
                    }
                    .curioPillButton(prominent: true)
                    .disabled(proStore.isPurchasing || proStore.isRestoring)
                }
            }
            .padding(.top, 2)

        case .directDMG:
            #if !CURIO_APP_STORE
            VStack(spacing: CurioFormMetrics.cardSpacing) {
                HStack {
                    Spacer()
                    Button("Unlock Lifetime Pro — \(proStore.formattedLifetimePrice)") {
                        proStore.openDirectWebCheckout()
                    }
                    .curioPillButton(prominent: true)
                    Spacer()
                }

                Button {
                    if let onOpenActivationKeySettings {
                        onOpenActivationKeySettings()
                    } else {
                        withAnimation(CurioMotion.fluidSpring) {
                            showingInlineActivationPage = true
                        }
                    }
                } label: {
                    HStack(spacing: 12) {
                        CurioSettingsBadgeIcon(systemName: "key.fill", colorHex: "#FF9500")
                        Text("Activation Key")
                            .font(.system(size: 13.5, weight: .regular))
                            .foregroundStyle(.primary)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.tertiary)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .focusEffectDisabled()
                .curioGroupedCard(cornerRadius: 12)
            }
            #else
            EmptyView()
            #endif
        }
    }

    private func feedbackBanner(message: String, isError: Bool) -> some View {
        HStack(spacing: 8) {
            Image(systemName: isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                .font(.system(size: 13))
                .foregroundStyle(isError ? Color(hex: "#FF9500") : Color(hex: "#34C759"))
            Text(message)
                .font(.system(size: 12.5))
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill((isError ? Color(hex: "#FF9500") : Color(hex: "#34C759")).opacity(0.11))
        )
    }

    #if DEBUG
    private var debugOverrideCard: some View {
        CurioFormCard {
            CurioFormToggleRow(
                "Debug QA Override (Simulate Pro)",
                isOn: Binding(
                    get: { proStore.testingOverrideUnlocked ?? false },
                    set: { newVal in
                        proStore.testingOverrideUnlocked = newVal ? true : nil
                    }
                )
            )
        }
    }
    #endif

    private var legalFooter: some View {
        HStack(spacing: 12) {
            Link("Privacy Policy", destination: URL(string: "https://curiodb.app/privacy.html")!)
            Text("·")
            Link("Terms of Use", destination: URL(string: "https://curiodb.app/terms.html")!)
        }
        .font(.system(size: 11.5))
        .foregroundStyle(.secondary)
        .padding(.top, 2)
    }
}

private struct ActivationKeySettingsBody: View {
    @Bindable var proStore: CurioProStore
    @State private var keyInput: String = ""

    var body: some View {
        #if CURIO_APP_STORE
        EmptyView()
        #else
        VStack(alignment: .leading, spacing: CurioFormMetrics.cardSpacing) {
            if proStore.activatedDirectLicense != nil {
                CurioFormCard {
                    HStack {
                        Label("Activation Key Verified", systemImage: "checkmark.seal.fill")
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundStyle(Color(hex: "#34C759"))
                        Spacer()
                        Button("Deactivate") {
                            proStore.deactivateDirectLicense()
                        }
                        .curioPillButton()
                    }
                    .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                    .frame(minHeight: CurioFormMetrics.rowMinHeight)
                }
            } else {
                CurioSectionHeader("Enter Activation Key")

                CurioFormCard {
                    HStack(spacing: 8) {
                        TextField("Paste CURIO1.… key", text: $keyInput)
                            .textFieldStyle(.plain)
                            .font(.system(size: 13, design: .monospaced))
                            .onSubmit {
                                Task { _ = await proStore.activateDirectLicense(keyInput) }
                            }

                        Button("Paste") {
                            if let clip = NSPasteboard.general.string(forType: .string) {
                                keyInput = clip.trimmingCharacters(in: .whitespacesAndNewlines)
                            }
                        }
                        .curioPillButton()

                        Button(proStore.isActivatingLicense ? "Verifying…" : "Activate") {
                            Task {
                                let ok = await proStore.activateDirectLicense(keyInput)
                                if ok { keyInput = "" }
                            }
                        }
                        .curioPillButton(prominent: true)
                        .disabled(
                            proStore.isActivatingLicense ||
                            keyInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        )
                    }
                    .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                    .frame(minHeight: CurioFormMetrics.rowMinHeight + 2)
                }
            }

            if let status = proStore.purchaseStatusMessage, !status.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(Color(hex: "#34C759"))
                    Text(status)
                        .font(.system(size: 12.5))
                }
                .padding(.horizontal, 4)
            } else if let err = proStore.purchaseErrorMessage, !err.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(Color(hex: "#FF9500"))
                    Text(err)
                        .font(.system(size: 12.5))
                }
                .padding(.horizontal, 4)
            }

            CurioSectionHeader("How to Buy or Activate")

            CurioFormCard {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Buy an Activation Key")
                                .font(.system(size: 13.5, weight: .medium))
                            Text("One-time purchase (\(proStore.formattedLifetimePrice)), sent instantly by email")
                                .font(.system(size: 11.5))
                                .foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 8)
                        Button("Buy Key") {
                            proStore.openDirectWebCheckout()
                        }
                        .curioPillButton(prominent: true)
                    }
                    .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                    .padding(.vertical, 10)

                    CurioFormDivider()

                    VStack(alignment: .leading, spacing: 6) {
                        Text("How to Activate")
                            .font(.system(size: 13.5, weight: .medium))
                        Text("Click the 1-click activation button in your receipt email, or paste your CURIO1.… key above and click Activate. Your key is stored locally in your Mac's Keychain and works offline.")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                    .padding(.vertical, 11)
                }
            }
        }
        #endif
    }
}

// MARK: - 11. Zero-Trust Privacy, Decryption Key & Security Audit Sheets

public struct OfflineAutoFillConsentSheet: View {
    public var onKeepOffline: () -> Void
    public var onAllowAutoFill: () -> Void

    public init(
        onKeepOffline: @escaping () -> Void,
        onAllowAutoFill: @escaping () -> Void
    ) {
        self.onKeepOffline = onKeepOffline
        self.onAllowAutoFill = onAllowAutoFill
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                CurioSettingsBadgeIcon(systemName: "wifi.slash", colorHex: "#007AFF")
                VStack(alignment: .leading, spacing: 2) {
                    Text("Allow Online Catalog Auto-Fill?")
                        .font(.system(size: 15, weight: .semibold))
                    Text("Offline Mode is enabled by default")
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                }
            }

            Text("Curio makes zero outbound network or DNS connections unless you allow Online Auto-Fill. When allowed, only your search query is sent over HTTPS to public catalog providers (OpenLibrary, iTunes, MusicBrainz, Wikipedia, or your configured keys) — never your collection records.")
                .font(.system(size: 12.5))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Text("You can turn Offline Mode back on or toggle individual catalog providers anytime in Settings → Privacy & Security.")
                .font(.system(size: 11.5))
                .foregroundStyle(.tertiary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 8) {
                Spacer()
                Button("Keep Offline") {
                    onKeepOffline()
                }
                .curioPillButton()
                .keyboardShortcut(.cancelAction)

                Button("Allow Auto-Fill") {
                    onAllowAutoFill()
                }
                .curioPillButton(prominent: true)
                .keyboardShortcut(.defaultAction)
            }
            .padding(.top, 4)
        }
        .padding(20)
        .frame(width: 416)
    }
}

public struct VaultPassphraseUnlockSheet: View {
    @Bindable var store: WorkspaceStore
    @Environment(\.dismiss) private var dismiss
    @State private var secretInput: String = ""
    @State private var errorMessage: String?

    public init(store: WorkspaceStore) {
        self.store = store
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                CurioSettingsBadgeIcon(systemName: "lock.shield.fill", colorHex: "#007AFF")
                VStack(alignment: .leading, spacing: 2) {
                    Text("Unlock Encrypted Vault")
                        .font(.system(size: 15, weight: .semibold))
                    Text("Enter your Vault Passphrase or 28-character Decryption Key")
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                }
            }

            CurioFormCard {
                SecureField(
                    "",
                    text: $secretInput,
                    prompt: Text("Passphrase or XXXX-XXXX-XXXX-XXXX-XXXX-XXXX-XXXX")
                        .foregroundStyle(.secondary.opacity(0.6))
                )
                .textFieldStyle(.plain)
                .font(.system(size: 13.5))
                .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                .frame(minHeight: CurioFormMetrics.rowMinHeight)
                .onSubmit {
                    attemptUnlock()
                }
            }

            if let errorMessage {
                Text(errorMessage)
                    .font(.system(size: 12))
                    .foregroundStyle(Color(hex: "#FF3B30"))
                    .padding(.horizontal, 4)
            } else {
                Text("In RAM-Only Passphrase Mode, your unwrapped key lives exclusively in active memory until locked.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 4)
            }

            HStack(spacing: 8) {
                Spacer()
                Button("Cancel") {
                    secretInput = ""
                    store.pendingUnlockCollectionID = nil
                    store.showVaultPassphraseUnlockSheet = false
                    dismiss()
                }
                .curioPillButton()
                .keyboardShortcut(.cancelAction)

                Button("Unlock") {
                    attemptUnlock()
                }
                .curioPillButton(prominent: true)
                .keyboardShortcut(.defaultAction)
                .disabled(secretInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .padding(.top, 2)
        }
        .padding(20)
        .frame(width: 416)
    }

    private func attemptUnlock() {
        do {
            try store.unlockVaultWithPassphraseOrKey(secretInput)
            secretInput = ""
            errorMessage = nil
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

public struct EncryptedBackupRestoreSheet: View {
    @Bindable var store: WorkspaceStore
    @Environment(\.dismiss) private var dismiss
    @State private var secretInput: String = ""
    @State private var errorMessage: String?

    public init(store: WorkspaceStore) {
        self.store = store
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                CurioSettingsBadgeIcon(systemName: "lock.doc.fill", colorHex: "#34C759")
                VStack(alignment: .leading, spacing: 2) {
                    Text("Decrypt Backup Archive")
                        .font(.system(size: 15, weight: .semibold))
                    Text("Enter the passphrase or Decryption Key used to create this .curioarchive")
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                }
            }

            CurioFormCard {
                HStack(spacing: 10) {
                    SecureField(
                        "",
                        text: $secretInput,
                        prompt: Text("Passphrase or 28-character Decryption Key…")
                            .foregroundStyle(.secondary.opacity(0.6))
                    )
                    .textFieldStyle(.plain)
                    .font(.system(size: 13.5))
                    .onSubmit {
                        attemptRestore()
                    }

                    if !store.vaultKeyManager.isRAMOnlyPassphraseMode {
                        Button("Use Key") {
                            Task {
                                if let ok = try? await BiometricGate.authenticate(reason: "Use your Curio Decryption Key to decrypt backup"),
                                   ok,
                                   let rk = try? store.vaultKeyManager.ensureProvisionedAndReadRecoveryKey() {
                                    secretInput = rk
                                }
                            }
                        }
                        .curioPillButton(compact: true)
                    }
                }
                .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                .frame(minHeight: CurioFormMetrics.rowMinHeight)
            }

            if let errorMessage {
                Text(errorMessage)
                    .font(.system(size: 12))
                    .foregroundStyle(Color(hex: "#FF3B30"))
                    .padding(.horizontal, 4)
            }

            HStack(spacing: 8) {
                Spacer()
                Button("Cancel") {
                    secretInput = ""
                    store.pendingEncryptedRestoreData = nil
                    store.showEncryptedRestorePromptSheet = false
                    dismiss()
                }
                .curioPillButton()
                .keyboardShortcut(.cancelAction)

                Button("Restore") {
                    attemptRestore()
                }
                .curioPillButton(prominent: true)
                .keyboardShortcut(.defaultAction)
                .disabled(secretInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .padding(.top, 2)
        }
        .padding(20)
        .frame(width: 424)
    }

    private func attemptRestore() {
        guard let data = store.pendingEncryptedRestoreData else {
            dismiss()
            return
        }
        do {
            let archive = try CSVAndJSONCodec.decodeEncryptedWorkspaceArchive(data, secret: secretInput)
            try store.importWorkspaceArchive(archive)
            secretInput = ""
            errorMessage = nil
            store.pendingEncryptedRestoreData = nil
            store.showEncryptedRestorePromptSheet = false
            store.alertBannerMessage = "Restored encrypted workspace backup."
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

private struct VaultDecryptionKeySheet: View {
    @Bindable var store: WorkspaceStore
    @Environment(\.dismiss) private var dismiss
    @State private var revealedRecoveryKey: String?
    @State private var newPassphrase: String = ""
    @State private var confirmPassphrase: String = ""
    @State private var recoveryKeyInput: String = ""
    @State private var statusMessage: String?
    @State private var isError: Bool = false

    var body: some View {
        let isRAMOnly = store.vaultKeyManager.isRAMOnlyPassphraseMode

        ScrollView {
            VStack(alignment: .leading, spacing: CurioFormMetrics.cardSpacing) {
                CurioSectionHeader("28-Character Decryption Key")

                    CurioFormCard {
                        if let key = revealedRecoveryKey {
                            VStack(alignment: .leading, spacing: 10) {
                                Text(key)
                                    .font(.system(size: 13, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(.primary)
                                    .textSelection(.enabled)
                                    .frame(maxWidth: .infinity, alignment: .leading)

                                HStack(spacing: 8) {
                                    Spacer()
                                    Button("Hide") {
                                        revealedRecoveryKey = nil
                                    }
                                    .curioPillButton()

                                    Button("Copy") {
                                        ConcealedClipboard.copySecret(key)
                                        setFeedback("Copied Decryption Key (concealed, expires in 30s).", error: false)
                                    }
                                    .curioPillButton(prominent: true)
                                }
                            }
                            .padding(CurioFormMetrics.rowLeadingPadding)
                        } else if isRAMOnly {
                            CurioFormControlRow("Keychain Storage", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                                Text("Removed (RAM-Only Mode)")
                                    .font(.system(size: 12.5))
                                    .foregroundStyle(.secondary)
                            }
                        } else {
                            CurioFormControlRow("Zero-Knowledge Recovery Key", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                                Button("Reveal…") {
                                    Task {
                                        do {
                                            let ok = try await BiometricGate.authenticate(reason: "Reveal your 28-character Curio Decryption Key")
                                            if ok {
                                                revealedRecoveryKey = try store.vaultKeyManager.ensureProvisionedAndReadRecoveryKey()
                                            }
                                        } catch {
                                            setFeedback("Authentication cancelled.", error: true)
                                        }
                                    }
                                }
                                .curioPillButton()
                            }
                        }
                    }

                    Text("Store this 28-character key offline (like an Apple Recovery Key or crypto seed). Curio has zero servers and cannot recover encrypted data without it.")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 6)
                        .padding(.top, -6)

                    CurioSectionHeader("Key Protection Mode")

                    CurioFormCard {
                        CurioFormControlRow("Current Mode", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                            Text(isRAMOnly ? "RAM-Only Passphrase" : "Touch ID & Local Keychain")
                                .font(.system(size: 12.5, weight: .medium))
                                .foregroundStyle(.secondary)
                        }

                        CurioFormDivider()

                        if isRAMOnly {
                            VStack(alignment: .leading, spacing: 10) {
                                SecureField(
                                    "",
                                    text: $recoveryKeyInput,
                                    prompt: Text("Enter 28-character Decryption Key to restore Touch ID mode…")
                                        .foregroundStyle(.secondary.opacity(0.6))
                                )
                                .textFieldStyle(.plain)
                                .font(.system(size: 13))

                                HStack {
                                    Spacer()
                                    Button("Restore Touch ID") {
                                        do {
                                            try store.vaultKeyManager.restoreKeychainMode(withRecoveryKey: recoveryKeyInput)
                                            recoveryKeyInput = ""
                                            store.privacyRefreshRevision &+= 1
                                            setFeedback("Restored Touch ID & This-Device-Only Keychain mode.", error: false)
                                        } catch {
                                            setFeedback(error.localizedDescription, error: true)
                                        }
                                    }
                                    .curioPillButton()
                                    .disabled(recoveryKeyInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                                }
                            }
                            .padding(CurioFormMetrics.rowLeadingPadding)
                        } else {
                            VStack(alignment: .leading, spacing: 10) {
                                SecureField(
                                    "",
                                    text: $newPassphrase,
                                    prompt: Text("New Vault Passphrase (min 6 characters)…")
                                        .foregroundStyle(.secondary.opacity(0.6))
                                )
                                .textFieldStyle(.plain)
                                .font(.system(size: 13))

                                Divider()

                                SecureField(
                                    "",
                                    text: $confirmPassphrase,
                                    prompt: Text("Confirm Vault Passphrase…")
                                        .foregroundStyle(.secondary.opacity(0.6))
                                )
                                .textFieldStyle(.plain)
                                .font(.system(size: 13))

                                HStack {
                                    Spacer()
                                    Button("Enable RAM-Only") {
                                        enableRAMOnlyMode()
                                    }
                                    .curioPillButton()
                                    .disabled(
                                        newPassphrase.trimmingCharacters(in: .whitespacesAndNewlines).count < 6 ||
                                        newPassphrase != confirmPassphrase
                                    )
                                }
                            }
                            .padding(CurioFormMetrics.rowLeadingPadding)
                        }
                    }

                    Text("RAM-Only Mode wraps your encryption key with 600,000-round PBKDF2-HMAC-SHA256 and deletes the unwrapped key from macOS Keychain so it exists strictly in active memory while unlocked.")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 6)
                        .padding(.top, -6)

                    if !isRAMOnly {
                        CurioSectionHeader("Import Existing Decryption Key")

                        CurioFormCard {
                            HStack(spacing: 10) {
                                SecureField(
                                    "",
                                    text: $recoveryKeyInput,
                                    prompt: Text("XXXX-XXXX-XXXX-XXXX-XXXX-XXXX-XXXX")
                                        .foregroundStyle(.secondary.opacity(0.6))
                                )
                                .textFieldStyle(.plain)
                                .font(.system(size: 13))

                                Button("Import") {
                                    do {
                                        let canonical = try store.vaultKeyManager.importRecoveryKey(recoveryKeyInput)
                                        recoveryKeyInput = ""
                                        revealedRecoveryKey = canonical
                                        try? store.reloadFromDatabase()
                                        setFeedback("Imported 28-character Decryption Key.", error: false)
                                    } catch {
                                        setFeedback(error.localizedDescription, error: true)
                                    }
                                }
                                .curioPillButton()
                                .disabled(recoveryKeyInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                            }
                            .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                            .frame(minHeight: CurioFormMetrics.rowMinHeight)
                        }
                    }

                    if let statusMessage {
                        Text(statusMessage)
                            .font(.system(size: 12))
                            .foregroundStyle(isError ? Color(hex: "#FF3B30") : Color(hex: "#34C759"))
                            .padding(.horizontal, 6)
                    }
                }
                .padding(.horizontal, CurioFormMetrics.sheetHorizontalPadding)
                .padding(.top, 4)
                .padding(.bottom, 22)
        }
        .curioFluidScroll {
            ZStack {
                HStack {
                    Button {
                        revealedRecoveryKey = nil
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 12, weight: .semibold))
                            .frame(width: 22, height: 22)
                    }
                    .curioGlassButton(shape: .circle)
                    .accessibilityLabel("Close")
                    Spacer()
                }
                Text("Decryption Key & Passphrase")
                    .font(.system(size: 14, weight: .semibold))
            }
            .padding(.horizontal, 20)
            .frame(height: 52)
        }
        .frame(width: 468, height: 540)
    }

    private func enableRAMOnlyMode() {
        Task {
            do {
                let ok = try await BiometricGate.authenticate(reason: "Enable RAM-Only Passphrase Mode in Curio")
                guard ok else { return }
                // Ensure the user has provisioned a recovery key before removing it from Keychain
                _ = try store.vaultKeyManager.ensureProvisionedAndReadRecoveryKey()
                try store.vaultKeyManager.enableRAMOnlyPassphrase(newPassphrase)
                newPassphrase = ""
                confirmPassphrase = ""
                revealedRecoveryKey = nil
                store.privacyRefreshRevision &+= 1
                setFeedback("Enabled RAM-Only Passphrase Mode. Unwrapped key removed from Keychain.", error: false)
            } catch {
                setFeedback(error.localizedDescription, error: true)
            }
        }
    }

    private func setFeedback(_ text: String, error: Bool) {
        statusMessage = text
        isError = error
    }
}

private struct OutboundNetworkActivitySheet: View {
    @Bindable var store: WorkspaceStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let _ = store.privacyRefreshRevision
        let policy = CurioPrivacyPolicy.shared
        let entries = policy.recentOutboundRequests

        ScrollView {
            VStack(alignment: .leading, spacing: CurioFormMetrics.cardSpacing) {
                CurioSectionHeader("Allowed Online Catalog Providers")

                    CurioFormCard {
                        ForEach(Array(CatalogProviderID.allCases.enumerated()), id: \.element.id) { idx, provider in
                            CurioFormToggleRow(
                                provider.displayName,
                                isOn: Binding(
                                    get: { policy.isProviderEnabled(provider) },
                                    set: { enabled in
                                        policy.setProviderEnabled(enabled, for: provider)
                                        store.privacyRefreshRevision &+= 1
                                    }
                                )
                            )
                            if idx < CatalogProviderID.allCases.count - 1 {
                                CurioFormDivider()
                            }
                        }
                    }

                    HStack {
                        CurioSectionHeader("Session Outbound Log (RAM Only)")
                        Spacer()
                        if !entries.isEmpty {
                            Button("Clear") {
                                policy.clearOutboundRequestLog()
                                store.privacyRefreshRevision &+= 1
                            }
                            .curioPillButton(compact: true)
                        }
                    }

                    CurioFormCard {
                        if entries.isEmpty {
                            HStack {
                                Text("Zero outbound connections recorded in this session.")
                                    .font(.system(size: 12.5))
                                    .foregroundStyle(.secondary)
                                Spacer()
                            }
                            .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                            .frame(minHeight: CurioFormMetrics.rowMinHeight)
                        } else {
                            ForEach(Array(entries.prefix(30).enumerated()), id: \.element.id) { idx, entry in
                                HStack(spacing: 10) {
                                    Circle()
                                        .fill(entry.wasBlocked ? Color(hex: "#FF9500") : Color(hex: "#34C759"))
                                        .frame(width: 7, height: 7)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(entry.host)
                                            .font(.system(size: 12.5, weight: .medium, design: .monospaced))
                                        Text(entry.outcome)
                                            .font(.system(size: 11.5))
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Text(entry.timestamp.formatted(date: .omitted, time: .standard))
                                        .font(.system(size: 11, design: .monospaced))
                                        .foregroundStyle(.tertiary)
                                }
                                .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                                .padding(.vertical, 8)

                                if idx < min(entries.count, 30) - 1 {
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
        .curioFluidScroll {
            ZStack {
                HStack {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 12, weight: .semibold))
                            .frame(width: 22, height: 22)
                    }
                    .curioGlassButton(shape: .circle)
                    .accessibilityLabel("Close")
                    Spacer()
                }
                Text("Catalog Providers & Network Log")
                    .font(.system(size: 14, weight: .semibold))
            }
            .padding(.horizontal, 20)
            .frame(height: 52)
        }
        .frame(width: 468, height: 530)
    }
}

private struct PrivacyAuditProofSheet: View {
    @Bindable var store: WorkspaceStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let _ = store.privacyRefreshRevision
        let policy = CurioPrivacyPolicy.shared
        let dbPath = store.database.databaseURL.path
        let bridge = CurioAppEnvironment.shared.dataBridge

        ScrollView {
            VStack(alignment: .leading, spacing: CurioFormMetrics.cardSpacing) {
                CurioSectionHeader("Live Runtime Posture")

                    CurioFormCard {
                        auditStatusRow("Cloud Accounts & Telemetry SDKs", value: "None (Zero Third-Party Frameworks)")
                        CurioFormDivider()
                        auditStatusRow("Outbound Network Lockdown", value: policy.isOfflineModeEnabled ? "Offline (0 Packets)" : "Catalog Auto-Fill Allowed")
                        CurioFormDivider()
                        auditStatusRow("Vault Key Architecture", value: store.vaultKeyManager.isRAMOnlyPassphraseMode ? "RAM-Only Passphrase + 28-Char Key" : "ThisDeviceOnly Keychain + 28-Char Key")
                        CurioFormDivider()
                        auditStatusRow("Protected Record & Media Cipher", value: "AES-256-GCM (Authenticated)")
                        CurioFormDivider()
                        auditStatusRow("SQLite PRAGMA secure_delete", value: store.database.isSecureDeleteEnabled ? "Enabled (Overwrites Deleted Pages)" : "Standard")
                        CurioFormDivider()
                        auditStatusRow("Photo GPS & EXIF Stripping", value: policy.stripImageMetadataOnImport ? "Enabled" : "Off")
                        CurioFormDivider()
                        #if CURIO_APP_STORE
                        let _ = bridge
                        auditStatusRow("Incoming Network Sockets", value: "Disabled (No Server Entitlement)")
                        #else
                        auditStatusRow("Local Data Bridge Server", value: bridge.isRunning ? "127.0.0.1:\(bridge.port) (Loopback Only)" : "Stopped")
                        #endif
                    }

                    CurioSectionHeader("Independent Terminal Verification")

                    CurioFormCard {
                        auditCommandRow(
                            title: "Inspect Linked Frameworks",
                            command: "otool -L /Applications/Curio.app/Contents/MacOS/Curio"
                        )
                        CurioFormDivider()
                        auditCommandRow(
                            title: "Inspect Code Signature & Entitlements",
                            command: "codesign -d --entitlements - /Applications/Curio.app"
                        )
                        CurioFormDivider()
                        auditCommandRow(
                            title: "Verify SQLite secure_delete Flag",
                            command: "sqlite3 \"\(dbPath)\" \"PRAGMA secure_delete;\""
                        )
                    }

                    Text("Because Curio runs exclusively on your Mac with zero developer servers, Curio cannot read, sell, or hand over your database to anyone. Enable Apple FileVault on macOS (and Advanced Data Protection if using iCloud Drive) for full-disk hardware encryption.")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 6)
                        .padding(.top, -4)
            }
            .padding(.horizontal, CurioFormMetrics.sheetHorizontalPadding)
            .padding(.top, 4)
            .padding(.bottom, 22)
        }
        .curioFluidScroll {
            ZStack {
                HStack {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 12, weight: .semibold))
                            .frame(width: 22, height: 22)
                    }
                    .curioGlassButton(shape: .circle)
                    .accessibilityLabel("Close")
                    Spacer()
                }
                Text("Security & Privacy Audit")
                    .font(.system(size: 14, weight: .semibold))
            }
            .padding(.horizontal, 20)
            .frame(height: 52)
        }
        .frame(width: 476, height: 540)
    }

    private func auditStatusRow(_ label: String, value: String) -> some View {
        CurioFormControlRow(label, trailingInset: CurioFormMetrics.rowTrailingPadding) {
            Text(value)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.trailing)
        }
    }

    private func auditCommandRow(title: String, command: String) -> some View {
        CurioFormControlRow(title, trailingInset: CurioFormMetrics.rowTrailingPadding) {
            Button("Copy") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(command, forType: .string)
                store.alertBannerMessage = "Copied audit command for Terminal."
            }
            .curioPillButton()
        }
    }
}

// MARK: - 12. Signal-Inspired QR Device Linking, Safety Numbers & Scrubbed Diagnostics Sheets

/// Renders a crisp nearest-neighbor QR code from a `curio-pair://` URI using Apple's built-in `CIQRCodeGenerator`.
public struct CurioQRCodeImageView: View {
    public let payload: String
    public var size: CGFloat = 176

    public init(payload: String, size: CGFloat = 176) {
        self.payload = payload
        self.size = size
    }

    public var body: some View {
        if let nsImg = Self.makeQRImage(from: payload) {
            Image(nsImage: nsImg)
                .interpolation(.none)
                .resizable()
                .scaledToFit()
                .frame(width: size, height: size)
                .padding(12)
                .background(Color.white, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(Color.black.opacity(0.08), lineWidth: 1)
                )
        } else {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.primary.opacity(0.06))
                .frame(width: size, height: size)
        }
    }

    private static func makeQRImage(from string: String) -> NSImage? {
        let context = CIContext()
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(string.utf8)
        filter.correctionLevel = "M"
        guard let outputImage = filter.outputImage else { return nil }
        let scaled = outputImage.transformed(by: CGAffineTransform(scaleX: 10, y: 10))
        guard let cgImage = context.createCGImage(scaled, from: scaled.extent) else { return nil }
        return NSImage(cgImage: cgImage, size: NSSize(width: scaled.extent.width, height: scaled.extent.height))
    }
}

public struct LinkedDevicesSyncSheet: View {
    @Bindable var store: WorkspaceStore
    @Environment(\.dismiss) private var dismiss

    @State private var activeSession: QRPairingSessionDescriptor?
    @State private var offlineOfferToken: String?
    @State private var joinURIInput: String = ""
    @State private var isSyncingNow: Bool = false
    @State private var isPairingPeer: Bool = false
    @State private var selectedPeer: TrustedPeerDevice?
    @State private var statusBanner: String?
    @State private var showiCloudOfflineConsentAlert: Bool = false

    public init(store: WorkspaceStore) {
        self.store = store
    }

    public var body: some View {
        let _ = store.syncStatusRevision
        let _ = store.privacyRefreshRevision
        let syncSettings = CurioSyncSettings.shared
        let peers = store.syncKeyring.trustedPeers
        let localDesc = store.syncKeyring.localDeviceDescriptor

        return Group {
            if let peer = selectedPeer {
                peerDeviceDetailPage(for: peer)
            } else {
                mainSyncPage(syncSettings: syncSettings, peers: peers, localDeviceName: localDesc.deviceName)
            }
        }
        .frame(width: 478, height: 556)
        .alert("Turn Off Offline Mode for Encrypted iCloud Relay?", isPresented: $showiCloudOfflineConsentAlert) {
            Button("Keep Offline", role: .cancel) {}
            Button("Turn Off Offline Mode & Enable") {
                CurioPrivacyPolicy.shared.isOfflineModeEnabled = false
                store.privacyRefreshRevision &+= 1
                completeEnableEncryptediCloudRelay()
            }
        } message: {
            Text("Encrypted iCloud Relay sends only QR-keyed post-quantum padded ciphertext over iCloud — never collection names, document titles, or encryption keys.")
        }
        .task(id: activeSession?.sessionID) {
            guard let session = activeSession else { return }
            while !Task.isCancelled && Date() < session.expiresAt {
                try? await Task.sleep(nanoseconds: 2_500_000_000)
                guard !Task.isCancelled,
                      CurioSyncSettings.shared.isEncryptediCloudRelayEnabled,
                      !CurioPrivacyPolicy.shared.isOfflineModeEnabled else {
                    continue
                }
                if (try? await store.iCloudRelay.approvePendingPairingRequestIfPresent(
                    descriptor: session,
                    using: store.syncCoordinator
                )) == true {
                    try? store.reloadFromDatabase()
                    activeSession = nil
                    offlineOfferToken = nil
                    statusBanner = "Linked device over Encrypted iCloud Relay."
                    store.syncStatusRevision &+= 1
                    break
                }
            }
        }
    }

    private func mainSyncPage(
        syncSettings: CurioSyncSettings,
        peers: [TrustedPeerDevice],
        localDeviceName: String
    ) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: CurioFormMetrics.cardSpacing) {
                // 1. Optical QR Pairing Card
                CurioSectionHeader("Link a Device")

                CurioFormCard {
                    if let session = activeSession {
                        VStack(spacing: 12) {
                            CurioQRCodeImageView(payload: session.qrURIString, size: 172)

                            VStack(spacing: 3) {
                                Text("Scan in Curio on iPhone or iPad")
                                    .font(.system(size: 13, weight: .semibold))
                                Text("Expires \(session.expiresAt, style: .relative)")
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(.secondary)
                                    .multilineTextAlignment(.center)
                            }

                            HStack(spacing: 8) {
                                Button("Copy Link") {
                                    NSPasteboard.general.clearContents()
                                    NSPasteboard.general.setString(session.qrURIString, forType: .string)
                                    statusBanner = "Copied pairing link."
                                }
                                .curioPillButton()

                                Button("Refresh") {
                                    generatePairingCodeAfterAuth()
                                }
                                .curioPillButton()

                                Button("Hide") {
                                    activeSession = nil
                                    offlineOfferToken = nil
                                }
                                .curioPillButton()
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .padding(16)
                    } else {
                        CurioFormControlRow("QR Pairing Code", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                            Button("Show Code…") {
                                generatePairingCodeAfterAuth()
                            }
                            .curioPillButton(prominent: true)
                        }
                    }

                    CurioFormDivider()

                    HStack(spacing: 8) {
                        TextField(
                            "",
                            text: $joinURIInput,
                            prompt: Text("Or paste curio-pair:// link…")
                                .foregroundStyle(.secondary.opacity(0.6))
                        )
                        .textFieldStyle(.plain)
                        .font(.system(size: 12.5, design: .monospaced))

                        Button(isPairingPeer ? "Linking…" : "Join") {
                            joinPeerByURI()
                        }
                        .curioPillButton()
                        .disabled(isPairingPeer || joinURIInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                    .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                    .frame(minHeight: CurioFormMetrics.rowMinHeight)
                }

                if let banner = statusBanner ?? store.lastSyncSummary, !banner.isEmpty {
                    Text(banner)
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 6)
                        .padding(.top, -4)
                }

                // 2. Linked Devices (clean rows -> click device to open separate Details page)
                CurioSectionHeader("Linked Devices")

                CurioFormCard {
                    HStack(spacing: 10) {
                        Image(systemName: "laptopcomputer")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(Color.accentColor)
                            .frame(width: 22)
                        Text(localDeviceName)
                            .font(.system(size: 13, weight: .medium))
                        Spacer()
                        Text("This Mac")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                    .padding(.vertical, 10)

                    ForEach(peers) { peer in
                        CurioFormDivider(leadingInset: 46)
                        Button {
                            withAnimation(CurioMotion.fluidSpring) {
                                selectedPeer = peer
                            }
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: peer.platform.lowercased().contains("mac") ? "desktopcomputer" : (peer.platform.lowercased().contains("pad") ? "ipad" : "iphone"))
                                    .font(.system(size: 14, weight: .medium))
                                    .foregroundStyle(.secondary)
                                    .frame(width: 22)

                                VStack(alignment: .leading, spacing: 1.5) {
                                    Text(peer.deviceName)
                                        .font(.system(size: 13, weight: .medium))
                                        .foregroundStyle(.primary)
                                    Text(peer.lastSyncedAt.map { "Last synced \($0.formatted(.relative(presentation: .named)))" } ?? "Linked")
                                        .font(.system(size: 11))
                                        .foregroundStyle(.secondary)
                                }

                                Spacer(minLength: 8)

                                Image(systemName: "chevron.right")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(.tertiary)
                            }
                            .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                            .padding(.vertical, 9)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }

                // 3. Zero-Knowledge Encrypted Transports
                CurioSectionHeader("Sync Transport & Options")

                CurioFormCard {
                    CurioFormToggleRow(
                        "Local Wi-Fi & Hotspot Peer Sync",
                        isOn: Binding(
                            get: { syncSettings.isLocalPeerSyncEnabled },
                            set: { enabled in
                                syncSettings.isLocalPeerSyncEnabled = enabled
                                if enabled {
                                    store.localPeerSync.startListening()
                                    store.scheduleAutomaticSyncIfEnabled(delayNanoseconds: 250_000_000)
                                } else {
                                    store.localPeerSync.stopListening()
                                }
                                store.syncStatusRevision &+= 1
                            }
                        )
                    )

                    CurioFormDivider()

                    CurioFormToggleRow(
                        "Encrypted iCloud Relay",
                        isOn: Binding(
                            get: { syncSettings.isEncryptediCloudRelayEnabled },
                            set: { enabled in
                                handleEncryptediCloudRelayToggle(enabled)
                            }
                        )
                    )

                    if syncSettings.isEncryptediCloudRelayEnabled
                        && !ZeroKnowledgeiCloudRelay.isCloudKitContainerEntitled
                        && !ZeroKnowledgeiCloudRelay.isUbiquityContainerEntitled {
                        CurioFormDivider()

                        CurioFormControlRow("iCloud Relay Folder", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                            HStack(spacing: 6) {
                                if let displayPath = syncSettings.iCloudRelayFolderDisplayPath, !displayPath.isEmpty {
                                    Text((displayPath as NSString).lastPathComponent)
                                        .font(.system(size: 12))
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                                Button("Choose…") {
                                    _ = chooseiCloudRelayFolder()
                                }
                                .curioPillButton()
                            }
                        }
                    }

                    CurioFormDivider()

                    CurioFormControlRow("Blind Mailbox Folder", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                        HStack(spacing: 6) {
                            if let path = syncSettings.blindMailboxDirectoryPath, !path.isEmpty {
                                Text((path as NSString).lastPathComponent)
                                    .font(.system(size: 12))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                Button("Clear") {
                                    syncSettings.blindMailboxDirectoryPath = nil
                                    store.syncStatusRevision &+= 1
                                }
                                .curioPillButton(compact: true)
                            }
                            Button("Choose…") {
                                chooseBlindMailboxFolder()
                            }
                            .curioPillButton()
                        }
                    }

                    CurioFormDivider()

                    CurioFormToggleRow(
                        "Download Full-Resolution Media",
                        isOn: Binding(
                            get: { syncSettings.downloadOriginalsAutomatically },
                            set: { val in
                                syncSettings.downloadOriginalsAutomatically = val
                                store.syncStatusRevision &+= 1
                            }
                        )
                    )

                    CurioFormDivider()

                    CurioFormControlRow("Sync Now", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                        Button(isSyncingNow ? "Syncing…" : "Sync Now") {
                            isSyncingNow = true
                            Task {
                                await store.synchronizeLinkedDevicesNow()
                                isSyncingNow = false
                            }
                        }
                        .curioPillButton(prominent: true)
                        .disabled(isSyncingNow || peers.isEmpty)
                    }
                }
            }
            .padding(.horizontal, CurioFormMetrics.sheetHorizontalPadding)
            .padding(.top, 4)
            .padding(.bottom, 22)
        }
        .curioFluidScroll {
            ZStack {
                HStack {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 12, weight: .semibold))
                            .frame(width: 22, height: 22)
                    }
                    .curioGlassButton(shape: .circle)
                    .accessibilityLabel("Close")
                    Spacer()
                    CurioHeaderInfoButton(
                        title: "Zero-Knowledge Encrypted Sync",
                        summary: "Link Mac, iPhone, and iPad optically via QR code using post-quantum XWingMLKEM768X25519 key encapsulation and forward-secret ratchets — with zero cloud key custody.",
                        steps: [
                            ("Local Wi-Fi & Hotspot Peer Sync", "Syncs directly peer-to-peer over Bonjour TCP on your local network, even while Offline Mode is enabled."),
                            ("Encrypted iCloud Relay", "Exchanges fixed-bucket (4 KB / 64 KB / 1 MB) padded ciphertext across iCloud anywhere so Apple Shortcuts and mobile edits stay synced automatically."),
                            ("Blind Mailbox Folder", "Syncs sealed envelopes through any custom folder such as Proton Drive, Syncthing, Nextcloud, or NAS.")
                        ],
                        example: "Compare the 60-digit Safety Number on any linked device to verify cryptographic authenticity."
                    )
                }
                Text("Linked Devices & QR Sync")
                    .font(.system(size: 14, weight: .semibold))
            }
            .padding(.horizontal, 20)
            .frame(height: 52)
        }
    }

    private func peerDeviceDetailPage(for peer: TrustedPeerDevice) -> some View {
        let safety = store.syncKeyring.safetyNumber(with: peer)
        return ScrollView {
            VStack(alignment: .leading, spacing: CurioFormMetrics.cardSpacing) {
                CurioSectionHeader("Device")

                CurioFormCard {
                    CurioFormControlRow("Name", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                        Text(peer.deviceName)
                            .font(.system(size: 13))
                            .foregroundStyle(.secondary)
                    }
                    CurioFormDivider()
                    CurioFormControlRow("Platform", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                        Text(peer.platform)
                            .font(.system(size: 13))
                            .foregroundStyle(.secondary)
                    }
                    CurioFormDivider()
                    CurioFormControlRow("Status", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                        Text(peer.lastSyncedAt.map { "Synced \($0.formatted(.relative(presentation: .named)))" } ?? "Linked")
                            .font(.system(size: 13))
                            .foregroundStyle(.secondary)
                    }
                }

                CurioSectionHeader("Safety Number")

                CurioFormCard {
                    VStack(spacing: 12) {
                        Text(safety)
                            .font(.system(size: 16, weight: .semibold, design: .monospaced))
                            .multilineTextAlignment(.center)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity)
                            .padding(.top, 4)

                        Text("Compare these 60 digits with Curio on \"\(peer.deviceName)\" to verify your encrypted connection.")
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .padding(16)

                    CurioFormDivider()

                    CurioFormControlRow("Verification Code", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                        Button("Copy Safety Number") {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(safety, forType: .string)
                            statusBanner = "Copied Safety Number."
                        }
                        .curioPillButton()
                    }
                }

                CurioFormCard {
                    CurioFormControlRow("Remove Access", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                        Button("Unlink Device") {
                            store.unlinkPeerDevice(peer.deviceID)
                            statusBanner = "Unlinked \(peer.deviceName)."
                            withAnimation(CurioMotion.fluidSpring) {
                                selectedPeer = nil
                            }
                        }
                        .foregroundStyle(.red)
                        .curioPillButton()
                    }
                }
            }
            .padding(.horizontal, CurioFormMetrics.sheetHorizontalPadding)
            .padding(.top, 4)
            .padding(.bottom, 22)
        }
        .curioFluidScroll {
            ZStack {
                HStack {
                    Button {
                        withAnimation(CurioMotion.fluidSpring) {
                            selectedPeer = nil
                        }
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 13, weight: .semibold))
                            .frame(width: 22, height: 22)
                    }
                    .curioGlassButton(shape: .circle)
                    .accessibilityLabel("Back to Linked Devices")
                    Spacer()
                }
                Text(peer.deviceName)
                    .font(.system(size: 14, weight: .semibold))
            }
            .padding(.horizontal, 20)
            .frame(height: 52)
        }
    }

    private func generatePairingCodeAfterAuth() {
        Task {
            let authed = (try? await BiometricGate.authenticate(reason: "Link a trusted device to your Curio workspace")) ?? false
            guard authed else {
                statusBanner = "Authentication cancelled."
                return
            }
            if store.collections.contains(where: { $0.isLocked && !$0.localOnly }),
               !store.vaultKeyManager.isVaultKeyAvailable {
                statusBanner = "Unlock a protected collection first so your vault key can be encapsulated for the new device."
                return
            }
            store.localPeerSync.startListening()
            try? await Task.sleep(nanoseconds: 80_000_000)
            let lanIP = LocalPeerSyncService.primaryLocalIPv4Address()
            let port = store.localPeerSync.listeningPort
            do {
                let (desc, offer) = try store.syncKeyring.createPairingSession(localHost: lanIP, localPort: port)
                activeSession = desc
                offlineOfferToken = offer
                statusBanner = lanIP.map { "Listening on local network (\($0):\(port ?? 0))" }
            } catch {
                statusBanner = error.localizedDescription
            }
        }
    }

    private func joinPeerByURI() {
        let trimmed = joinURIInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        isPairingPeer = true
        Task {
            do {
                try await store.localPeerSync.pairOverLocalNetwork(qrURI: trimmed)
                try? store.reloadFromDatabase()
                joinURIInput = ""
                statusBanner = "Linked device and completed initial encrypted sync."
                store.syncStatusRevision &+= 1
            } catch let localError {
                if CurioSyncSettings.shared.isEncryptediCloudRelayEnabled && !CurioPrivacyPolicy.shared.isOfflineModeEnabled {
                    do {
                        let descriptor = try QRPairingSessionDescriptor.parse(qrURI: trimmed)
                        try await store.iCloudRelay.depositPairingRequest(descriptor: descriptor, using: store.syncCoordinator)
                        statusBanner = "Waiting for host approval over Encrypted iCloud Relay…"
                        var linked = false
                        for _ in 0..<15 {
                            try? await Task.sleep(nanoseconds: 2_000_000_000)
                            if try await store.iCloudRelay.pollPairingGrant(descriptor: descriptor, using: store.syncCoordinator) {
                                linked = true
                                break
                            }
                        }
                        if linked {
                            try? store.reloadFromDatabase()
                            joinURIInput = ""
                            statusBanner = "Linked device over Encrypted iCloud Relay."
                            store.syncStatusRevision &+= 1
                        } else {
                            statusBanner = "Timed out waiting for host approval over iCloud Relay."
                        }
                    } catch {
                        statusBanner = error.localizedDescription
                    }
                } else {
                    statusBanner = localError.localizedDescription
                }
            }
            isPairingPeer = false
        }
    }

    private func handleEncryptediCloudRelayToggle(_ requested: Bool) {
        let syncSettings = CurioSyncSettings.shared
        guard requested else {
            syncSettings.isEncryptediCloudRelayEnabled = false
            store.syncStatusRevision &+= 1
            return
        }
        if CurioPrivacyPolicy.shared.isOfflineModeEnabled {
            showiCloudOfflineConsentAlert = true
            return
        }
        completeEnableEncryptediCloudRelay()
    }

    private func completeEnableEncryptediCloudRelay() {
        let syncSettings = CurioSyncSettings.shared
        if !ZeroKnowledgeiCloudRelay.isCloudKitContainerEntitled && !store.iCloudRelay.isReadyWithoutFolderPrompt {
            guard chooseiCloudRelayFolder() else {
                syncSettings.isEncryptediCloudRelayEnabled = false
                store.syncStatusRevision &+= 1
                return
            }
        }
        syncSettings.isEncryptediCloudRelayEnabled = true
        if ZeroKnowledgeiCloudRelay.isCloudKitContainerEntitled {
            NSApplication.shared.registerForRemoteNotifications()
        }
        statusBanner = "Enabled Encrypted iCloud Relay (\(store.iCloudRelay.activeTransportBacking.displayLabel))."
        store.syncStatusRevision &+= 1
        store.scheduleAutomaticSyncIfEnabled(delayNanoseconds: 200_000_000)
    }

    @discardableResult
    private func chooseiCloudRelayFolder() -> Bool {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = "Enable iCloud Relay"
        panel.message = "Select your iCloud Drive folder so Curio can exchange zero-knowledge padded sync envelopes in CurioEncryptedRelay."

        if let defaultRoot = ZeroKnowledgeiCloudRelay.defaultLocaliCloudDriveRootURL,
           FileManager.default.fileExists(atPath: defaultRoot.path) {
            let suggestedSubfolder = defaultRoot.appendingPathComponent(
                ZeroKnowledgeiCloudRelay.relaySubfolderName,
                isDirectory: true
            )
            try? FileManager.default.createDirectory(at: suggestedSubfolder, withIntermediateDirectories: true)
            panel.directoryURL = FileManager.default.fileExists(atPath: suggestedSubfolder.path)
                ? suggestedSubfolder
                : defaultRoot
        }

        guard panel.runModal() == .OK, let selectedURL = panel.url else {
            return false
        }
        do {
            let configuredURL = try ZeroKnowledgeiCloudRelay.configureRelayDirectoryBookmark(from: selectedURL)
            statusBanner = "Configured iCloud Relay folder: \(configuredURL.lastPathComponent)"
            store.syncStatusRevision &+= 1
            return true
        } catch {
            statusBanner = error.localizedDescription
            return false
        }
    }

    private func chooseBlindMailboxFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = "Choose Sync Folder"
        panel.message = "Choose an iCloud Drive, Proton Drive, Syncthing, or local folder for blinded encrypted sync envelopes."
        if panel.runModal() == .OK, let url = panel.url {
            CurioSyncSettings.shared.blindMailboxDirectoryPath = url.path
            store.syncStatusRevision &+= 1
            statusBanner = "Configured Blind Mailbox folder: \(url.lastPathComponent)"
        }
    }
}

/// Displays the strictly scrubbed, zero-telemetry plain-text report on screen for line-by-line user inspection before copying or saving.
public struct LocalDiagnosticsReportSheet: View {
    @Bindable var store: WorkspaceStore
    @Environment(\.dismiss) private var dismiss
    @State private var reportText: String = ""

    public init(store: WorkspaceStore) {
        self.store = store
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ZStack {
                HStack {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 12, weight: .semibold))
                            .frame(width: 22, height: 22)
                    }
                    .curioGlassButton(shape: .circle)
                    .accessibilityLabel("Close")
                    Spacer()
                }
                Text("Local Diagnostic Report")
                    .font(.system(size: 14, weight: .semibold))
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)

            Text("Zero telemetry: Curio never uploads crash logs or diagnostics automatically. Inspect every line below — paths, UUIDs, keys, and collection/document names are automatically scrubbed.")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 20)

            ScrollView {
                Text(reportText)
                    .font(.system(size: 11.5, design: .monospaced))
                    .foregroundStyle(.primary)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
            }
            .curioFluidScroll(edgeBlurLength: 18)
            .curioGroupedCard(cornerRadius: 12)
            .padding(.horizontal, 20)

            HStack(spacing: 8) {
                Button("Clear") {
                    ZeroTelemetryDiagnostics.shared.clearAll()
                    reportText = store.generateInspectableDiagnosticReport()
                }
                .curioPillButton()

                Spacer()

                Button("Copy") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(reportText, forType: .string)
                    store.alertBannerMessage = "Copied scrubbed diagnostic report."
                }
                .curioPillButton()

                Button("Save…") {
                    let panel = NSSavePanel()
                    panel.nameFieldStringValue = "Curio-Diagnostics-Report.txt"
                    panel.allowedContentTypes = [.plainText]
                    if panel.runModal() == .OK, let url = panel.url {
                        try? Data(reportText.utf8).write(to: url, options: .atomic)
                        store.alertBannerMessage = "Saved diagnostic report."
                    }
                }
                .curioPillButton(prominent: true)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 16)
        }
        .frame(width: 520, height: 470)
        .onAppear {
            reportText = store.generateInspectableDiagnosticReport()
        }
    }
}

// MARK: - 13. Formulas 2.0 Interactive Guide & Function Reference Sheet

public struct FormulaReferenceGuideSheet: View {
    public let siblingFields: [FieldDefinition]
    public let onInsertSnippet: (FormulaFunctionSpec) -> Void
    public let onUseExample: (FormulaFunctionSpec) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var searchText: String = ""
    @State private var selectedCategory: FormulaCategory?

    public init(
        siblingFields: [FieldDefinition],
        onInsertSnippet: @escaping (FormulaFunctionSpec) -> Void,
        onUseExample: @escaping (FormulaFunctionSpec) -> Void
    ) {
        self.siblingFields = siblingFields
        self.onInsertSnippet = onInsertSnippet
        self.onUseExample = onUseExample
    }

    private var visibleSpecs: [FormulaFunctionSpec] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        if !q.isEmpty {
            return FormulaAndSummaryEngine.searchFunctions(q)
        }
        if let cat = selectedCategory {
            return FormulaAndSummaryEngine.functions(in: cat)
        }
        return FormulaAndSummaryEngine.functionCatalog
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ZStack {
                HStack {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 12, weight: .semibold))
                            .frame(width: 22, height: 22)
                    }
                    .curioGlassButton(shape: .circle)
                    .accessibilityLabel("Close Formula Guide")
                    Spacer()
                }
                Text("Formula Guide & Functions")
                    .font(.system(size: 14, weight: .semibold))
            }
            .padding(.horizontal, 20)
            .padding(.top, 14)

            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                    TextField(
                        "",
                        text: $searchText,
                        prompt: Text("Search 59 functions (e.g. MONTHLY_COST, NEXT_RENEWAL, REGEX_EXTRACT, LINK_SUM)…")
                            .foregroundStyle(.secondary.opacity(0.6))
                    )
                    .textFieldStyle(.plain)
                    .font(.system(size: 13))
                    if !searchText.isEmpty {
                        Button {
                            searchText = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 12))
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 7)
                .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 9, style: .continuous))

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        categoryChip(label: "All (\(FormulaAndSummaryEngine.functionCatalog.count))", symbol: "square.grid.2x2", isSelected: selectedCategory == nil) {
                            selectedCategory = nil
                        }
                        ForEach(FormulaCategory.allCases) { cat in
                            categoryChip(label: cat.rawValue, symbol: cat.symbolName, isSelected: selectedCategory == cat) {
                                selectedCategory = cat
                            }
                        }
                    }
                }
                .curioFluidScroll(axes: .horizontal, edgeBlurLength: 18)
            }
            .padding(.horizontal, 20)

            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    // Syntax Primer Card
                    CurioFormCard {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Syntax Essentials")
                                .font(.system(size: 12.5, weight: .semibold))
                            Text("• Wrap field names in curly braces: `{Amount} * 12` or cross-collection dot lookups `{Publisher.Country}`.\n• Operators: `+`, `-`, `*`, `/`, `%`, `&` (string concat), `==`, `!=`, `<`, `<=`, `>`, `>=`, `&&`, `||`.\n• Clicking Insert places the function right at your live cursor inside the formula editor.")
                                .font(.system(size: 11.5))
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(12)
                    }

                    ForEach(visibleSpecs) { spec in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Text(spec.signature)
                                    .font(.system(size: 12.5, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(.primary)
                                    .textSelection(.enabled)

                                Text(spec.category.rawValue)
                                    .font(.system(size: 10, weight: .medium))
                                    .foregroundStyle(.secondary)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2)
                                    .background(Color.primary.opacity(0.06), in: Capsule())

                                Spacer()

                                Button("Insert") {
                                    onInsertSnippet(spec)
                                    dismiss()
                                }
                                .curioPillButton(prominent: true, compact: true)

                                Button("Use Example") {
                                    onUseExample(spec)
                                    dismiss()
                                }
                                .curioPillButton(compact: true)
                            }

                            Text(spec.summary)
                                .font(.system(size: 12))
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)

                            HStack(spacing: 6) {
                                Text(spec.example)
                                    .font(.system(size: 11, design: .monospaced))
                                    .foregroundStyle(.primary.opacity(0.85))
                                    .textSelection(.enabled)
                                Image(systemName: "arrow.right")
                                    .font(.system(size: 9.5, weight: .semibold))
                                    .foregroundStyle(.tertiary)
                                Text(spec.exampleOutput)
                                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(Color.accentColor)
                            }
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .background(Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                        }
                        .padding(12)
                        .curioGroupedCard(cornerRadius: 11)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 18)
            }
            .curioFluidScroll(edgeBlurLength: 22)
        }
        .frame(width: 610, height: 560)
    }

    private func categoryChip(label: String, symbol: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: symbol)
                    .font(.system(size: 10.5, weight: .semibold))
                Text(label)
                    .font(.system(size: 11.5, weight: isSelected ? .semibold : .medium))
            }
            .foregroundStyle(isSelected ? Color.white : Color.primary)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Capsule().fill(isSelected ? Color.accentColor : Color.primary.opacity(0.06)))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 14. Per-Field Web Image & Brand Logo Discovery Sheets

public struct WebImageOfflineConsentSheet: View {
    public let onKeepOffline: () -> Void
    public let onTurnOffOfflineAndSearch: () -> Void

    public init(
        onKeepOffline: @escaping () -> Void,
        onTurnOffOfflineAndSearch: @escaping () -> Void
    ) {
        self.onKeepOffline = onKeepOffline
        self.onTurnOffOfflineAndSearch = onTurnOffOfflineAndSearch
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Image(systemName: "wifi.slash")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Offline Mode Is Enabled")
                        .font(.system(size: 15, weight: .semibold))
                    Text("Web Image & Logo Search requires outbound HTTPS access.")
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                }
            }

            Text("Turn off Offline Mode to search App Store icons, company logos, book/IMDb covers, and general web images through Curio's SSRF-guarded network boundary. Selected images are stripped of EXIF/GPS metadata and saved locally into your MediaVault.")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 8) {
                Spacer()
                Button("Keep Offline") {
                    onKeepOffline()
                }
                .curioPillButton()
                .keyboardShortcut(.cancelAction)

                Button("Turn Off Offline Mode & Search") {
                    onTurnOffOfflineAndSearch()
                }
                .curioPillButton(prominent: true)
                .keyboardShortcut(.defaultAction)
            }
            .padding(.top, 4)
        }
        .padding(20)
        .frame(width: 430)
    }
}

@MainActor
private final class WebImagePreviewCache {
    static let shared = WebImagePreviewCache()
    private var entries: [URL: NSImage] = [:]
    private var insertionOrder: [URL] = []
    private let capacity = 128

    func image(for url: URL) -> NSImage? {
        entries[url]
    }

    func store(_ image: NSImage, for url: URL) {
        if entries[url] == nil {
            insertionOrder.append(url)
            if insertionOrder.count > capacity, let oldest = insertionOrder.first {
                insertionOrder.removeFirst()
                entries.removeValue(forKey: oldest)
            }
        }
        entries[url] = image
    }
}

fileprivate struct GuardedRemoteImageThumb: View {
    let url: URL
    var placeholderURL: URL? = nil
    var cornerRadius: CGFloat = 10
    var insetPadding: CGFloat = 10
    var fillFrame: Bool = false

    @State private var loadedImage: NSImage?
    @State private var placeholderImage: NSImage?
    @State private var didFail = false

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(Color.primary.opacity(0.045))

            if let loadedImage {
                if fillFrame {
                    Image(nsImage: loadedImage)
                        .resizable()
                        .interpolation(.high)
                        .scaledToFill()
                } else {
                    Image(nsImage: loadedImage)
                        .resizable()
                        .interpolation(.high)
                        .scaledToFit()
                        .clipShape(RoundedRectangle(cornerRadius: max(4, cornerRadius - 3), style: .continuous))
                        .padding(insetPadding)
                }
            } else if let placeholderImage {
                Image(nsImage: placeholderImage)
                    .resizable()
                    .scaledToFit()
                    .blur(radius: 6)
                    .opacity(0.85)
                    .clipShape(RoundedRectangle(cornerRadius: max(4, cornerRadius - 3), style: .continuous))
                    .padding(insetPadding)
            } else if didFail {
                Image(systemName: "photo")
                    .font(.system(size: 18, weight: .regular))
                    .foregroundStyle(.tertiary)
            } else {
                ProgressView()
                    .controlSize(.small)
            }
        }
        .task(id: placeholderURL) {
            guard loadedImage == nil, let pURL = placeholderURL else { return }
            if let cached = WebImagePreviewCache.shared.image(for: pURL) {
                placeholderImage = cached
                return
            }
            var req = URLRequest(url: pURL)
            req.timeoutInterval = 4
            if let (data, resp) = try? await NetworkBoundaryGuard.secureFetch(request: req, timeoutInterval: 4),
               (200..<300).contains(resp.statusCode),
               let img = NSImage(data: data) {
                WebImagePreviewCache.shared.store(img, for: pURL)
                if loadedImage == nil {
                    placeholderImage = img
                }
            }
        }
        .task(id: url) {
            if let cached = WebImagePreviewCache.shared.image(for: url) {
                loadedImage = cached
                didFail = false
                return
            }
            loadedImage = nil
            placeholderImage = placeholderURL.flatMap { WebImagePreviewCache.shared.image(for: $0) }
            didFail = false
            var req = URLRequest(url: url)
            req.httpMethod = "GET"
            req.timeoutInterval = 8
            req.setValue("Curio/2.8 (https://curiodb.app; macOS Collection Organizer)", forHTTPHeaderField: "User-Agent")
            req.setValue("image/png,image/jpeg,image/webp,image/*,*/*;q=0.8", forHTTPHeaderField: "Accept")
            do {
                let (data, response) = try await NetworkBoundaryGuard.secureFetch(request: req, timeoutInterval: 8)
                guard (200..<300).contains(response.statusCode),
                      let img = NSImage(data: data) else {
                    didFail = true
                    return
                }
                WebImagePreviewCache.shared.store(img, for: url)
                loadedImage = img
            } catch {
                if !Task.isCancelled {
                    didFail = true
                }
            }
        }
    }
}

public struct WebImageDiscoverySheet: View {
    @Bindable var store: WorkspaceStore
    public let initialQuery: String
    public let initialScope: WebImageSearchScope?
    public let collectionIsLocked: Bool
    public let onSelectMedia: (MediaReference) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @FocusState private var isQueryFocused: Bool
    @State private var queryText: String
    @State private var selectedScope: WebImageSearchScope?
    @State private var candidates: [WebImageCandidate] = []
    @State private var isSearching: Bool = false
    @State private var ingestingID: String?
    @State private var errorMessage: String?
    @State private var showScopePromptPopover: Bool = false

    public init(
        store: WorkspaceStore,
        initialQuery: String,
        initialScope: WebImageSearchScope? = nil,
        collectionIsLocked: Bool,
        onSelectMedia: @escaping (MediaReference) -> Void
    ) {
        self.store = store
        self.initialQuery = initialQuery
        self.initialScope = initialScope
        self.collectionIsLocked = collectionIsLocked
        self.onSelectMedia = onSelectMedia
        self._queryText = State(initialValue: initialQuery)
        self._selectedScope = State(initialValue: initialScope)
    }

    private var gridColumns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: 12), count: 3)
    }

    private var searchPlaceholder: String {
        selectedScope?.placeholderPrompt ?? "Enter a search term, then choose which search to use below…"
    }

    public var body: some View {
        Group {
            if !candidates.isEmpty {
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        if let errorMessage {
                            errorBanner(errorMessage)
                        }

                        LazyVGrid(
                            columns: gridColumns,
                            spacing: 12
                        ) {
                            ForEach(candidates) { candidate in
                                candidateCard(candidate)
                            }
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 6)
                    .padding(.bottom, 20)
                }
                .curioFluidScroll(edgeBlurLength: 22) {
                    topHeaderStack
                }
            } else {
                VStack(spacing: 0) {
                    topHeaderStack

                    if let errorMessage {
                        errorBanner(errorMessage)
                            .padding(.horizontal, 20)
                            .padding(.top, 4)
                    }

                    if isSearching {
                        VStack(spacing: 10) {
                            Spacer()
                            ProgressView()
                            Text("Searching \(selectedScope?.displayName ?? "image") catalog…")
                                .font(.system(size: 12.5))
                                .foregroundStyle(.secondary)
                            Spacer()
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else if let activeScope = selectedScope {
                        VStack(spacing: 8) {
                            Spacer()
                            Image(systemName: activeScope.symbolName)
                                .font(.system(size: 28, weight: .regular))
                                .foregroundStyle(.tertiary)
                            Text(queryText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                 ? activeScope.placeholderPrompt
                                 : "No matches in \(activeScope.displayName) — switch tabs above or try a broader search")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                                .padding(.horizontal, 36)
                            Text("Dedicated catalogs: Music (1:1) · Film (2:3) · Books (2:3) · Logos · Apps · Web")
                                .font(.system(size: 11.5))
                                .foregroundStyle(.tertiary)
                            Spacer()
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        scopeSelectionPromptView
                    }
                }
            }
        }
        .frame(width: 604, height: 530)
        .onAppear {
            if queryText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                isQueryFocused = true
            }
        }
        .task {
            if selectedScope != nil,
               !queryText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
               candidates.isEmpty {
                await performSearchAsync()
            }
        }
        .onChange(of: colorScheme) { _, _ in
            if selectedScope == .logos && !queryText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                runSearch()
            }
        }
    }

    private var scopeSelectionPromptView: some View {
        let trimmed = queryText.trimmingCharacters(in: .whitespacesAndNewlines)

        return ScrollView {
            VStack(spacing: 16) {
                VStack(spacing: 5) {
                    Image(systemName: "sparkle.magnifyingglass")
                        .font(.system(size: 24, weight: .medium))
                        .foregroundStyle(Color.accentColor)
                        .padding(.bottom, 2)

                    Text("Which search would you like to use?")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.primary)

                    Text(
                        trimmed.isEmpty
                            ? "Enter a search term above, then choose a search source below."
                            : "Select a search source below to look up \"\(trimmed)\"."
                    )
                    .font(.system(size: 12.5))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 28)
                }
                .padding(.top, 18)

                LazyVGrid(columns: gridColumns, spacing: 10) {
                    ForEach(WebImageSearchScope.allCases) { scope in
                        Button {
                            chooseScopeAndSearch(scope)
                        } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                HStack(spacing: 7) {
                                    Image(systemName: scope.symbolName)
                                        .font(.system(size: 14, weight: .semibold))
                                        .foregroundStyle(Color.accentColor)
                                        .frame(width: 24, height: 24)
                                        .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 7, style: .continuous))

                                    Text(scope.displayName)
                                        .font(.system(size: 13, weight: .semibold))
                                        .foregroundStyle(.primary)

                                    Spacer(minLength: 0)
                                }

                                Text(scope.catalogSummary)
                                    .font(.system(size: 11))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(2)
                                    .multilineTextAlignment(.leading)
                            }
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .curioGroupedCard(cornerRadius: 12)
                            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 20)
            }
        }
    }

    private var topHeaderStack: some View {
        VStack(spacing: 9) {
            HStack(spacing: 10) {
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 12, weight: .semibold))
                        .frame(width: 22, height: 22)
                }
                .curioGlassButton(shape: .circle)
                .accessibilityLabel("Close Web Image Search")

                HStack(spacing: 7) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(.secondary)

                    TextField(
                        "",
                        text: $queryText,
                        prompt: Text(searchPlaceholder)
                            .foregroundStyle(.secondary.opacity(0.62))
                    )
                    .textFieldStyle(.plain)
                    .font(.system(size: 13.5))
                    .focused($isQueryFocused)
                    .onSubmit {
                        handleSearchTrigger()
                    }

                    if !queryText.isEmpty {
                        Button {
                            queryText = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 12.5))
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Clear query")
                    }
                }
                .padding(.horizontal, 12)
                .frame(height: 32)
                .frame(maxWidth: .infinity)
                .curioLiquidGlassCapsule(interactive: true)

                Button {
                    handleSearchTrigger()
                } label: {
                    Group {
                        if isSearching {
                            ProgressView()
                                .controlSize(.small)
                        } else {
                            Image(systemName: "magnifyingglass")
                                .font(.system(size: 13, weight: .semibold))
                        }
                    }
                    .frame(width: 22, height: 22)
                }
                .curioGlassButton(prominent: true, shape: .circle)
                .disabled(queryText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isSearching)
                .help("Search")
                .accessibilityLabel("Search")
                .popover(isPresented: $showScopePromptPopover, arrowEdge: .bottom) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Which search would you like to use?")
                            .font(.system(size: 12.5, weight: .semibold))
                            .padding(.horizontal, 8)
                            .padding(.top, 4)

                        ForEach(WebImageSearchScope.allCases) { scope in
                            Button {
                                showScopePromptPopover = false
                                chooseScopeAndSearch(scope)
                            } label: {
                                HStack(spacing: 8) {
                                    Image(systemName: scope.symbolName)
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(Color.accentColor)
                                        .frame(width: 18)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(scope.displayName)
                                            .font(.system(size: 12.5, weight: .medium))
                                            .foregroundStyle(.primary)
                                        Text(scope.catalogSummary)
                                            .font(.system(size: 10.5))
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer(minLength: 8)
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 5)
                                .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(8)
                    .frame(width: 250)
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 11)

            // Segmented Category Tabs: Music · Film · Books · Logos · Apps · Web (no default selected initially)
            HStack(spacing: 5) {
                ForEach(WebImageSearchScope.allCases) { scope in
                    let isSelected = selectedScope == scope
                    Button {
                        chooseScopeAndSearch(scope)
                    } label: {
                        HStack(spacing: 4.5) {
                            Image(systemName: scope.symbolName)
                                .font(.system(size: 11, weight: .semibold))
                            Text(scope.displayName)
                                .font(.system(size: 11.5, weight: isSelected ? .semibold : .medium))
                        }
                        .foregroundStyle(isSelected ? Color.white : Color.primary.opacity(0.84))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .background(
                            Capsule()
                                .fill(isSelected ? Color.accentColor : Color.primary.opacity(0.055))
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 6)
        }
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 12))
                .foregroundStyle(.orange)
            Text(message)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
            Spacer(minLength: 0)
        }
    }

    private func candidateCard(_ candidate: WebImageCandidate) -> some View {
        let thumbRadius: CGFloat = 10

        return Button {
            ingest(candidate)
        } label: {
            VStack(alignment: .leading, spacing: 7) {
                ZStack(alignment: .topTrailing) {
                    GuardedRemoteImageThumb(
                        url: candidate.previewURL,
                        placeholderURL: candidate.placeholderURL,
                        cornerRadius: thumbRadius,
                        insetPadding: candidate.isLogo ? 14 : 5,
                        fillFrame: false
                    )
                    .frame(height: 132)
                    .frame(maxWidth: .infinity)
                    .clipShape(RoundedRectangle(cornerRadius: thumbRadius, style: .continuous))

                    if let badge = candidate.badgeLabel, !badge.isEmpty {
                        Text(badge)
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 5.5)
                            .padding(.vertical, 2)
                            .background(Color.black.opacity(0.62), in: Capsule())
                            .padding(6)
                    }

                    if ingestingID == candidate.id {
                        RoundedRectangle(cornerRadius: thumbRadius, style: .continuous)
                            .fill(.ultraThinMaterial)
                            .frame(height: 132)
                            .overlay {
                                ProgressView()
                                    .controlSize(.small)
                            }
                    }
                }

                Text(candidate.title)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                Text(candidate.subtitle.isEmpty ? candidate.sourceName : "\(candidate.sourceName) • \(candidate.subtitle)")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .padding(10)
            .curioGroupedCard(cornerRadius: 13)
            .contentShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(ingestingID != nil)
    }

    private func chooseScopeAndSearch(_ scope: WebImageSearchScope) {
        withAnimation(CurioMotion.microSpring) {
            selectedScope = scope
        }
        candidates = []
        errorMessage = nil
        if !queryText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            runSearch()
        } else {
            isQueryFocused = true
        }
    }

    private func handleSearchTrigger() {
        let trimmed = queryText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            isQueryFocused = true
            return
        }
        if selectedScope == nil {
            showScopePromptPopover = true
        } else {
            runSearch()
        }
    }

    private func runSearch() {
        Task {
            await performSearchAsync()
        }
    }

    @MainActor
    private func performSearchAsync() async {
        let trimmed = queryText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        guard let activeScope = selectedScope else {
            showScopePromptPopover = true
            return
        }
        isSearching = true
        errorMessage = nil
        defer { isSearching = false }
        do {
            let service = WebImageDiscoveryService(cipher: store.cipher)
            candidates = try await service.searchImages(
                query: trimmed,
                scope: activeScope,
                prefersDarkTheme: colorScheme == .dark
            )
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func ingest(_ candidate: WebImageCandidate) {
        guard ingestingID == nil else { return }
        ingestingID = candidate.id
        errorMessage = nil
        Task { @MainActor in
            defer { ingestingID = nil }
            do {
                let encKey: SymmetricKey? = collectionIsLocked
                    ? (try? store.vaultKeyManager.resolveOrCreateActiveKey())
                    : nil
                let service = WebImageDiscoveryService(cipher: store.cipher)
                let ref = try await service.downloadAndIngest(
                    candidate,
                    into: store.mediaVault,
                    encryptionKey: encKey
                )
                onSelectMedia(ref)
                dismiss()
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}

public struct WebImageFieldRequestHostSheet: View {
    @Bindable var store: WorkspaceStore
    public let request: WebImageFieldSearchRequest

    @State private var needsOfflineConsent: Bool = CurioPrivacyPolicy.shared.isOfflineModeEnabled

    public init(store: WorkspaceStore, request: WebImageFieldSearchRequest) {
        self.store = store
        self.request = request
    }

    public var body: some View {
        let colIsLocked: Bool = {
            guard let doc = store.documentsByID[request.docID],
                  let col = store.collections.first(where: { $0.id == doc.collectionID }) else {
                return false
            }
            return col.isLocked
        }()

        if needsOfflineConsent {
            WebImageOfflineConsentSheet(
                onKeepOffline: {
                    store.webImageSearchRequest = nil
                },
                onTurnOffOfflineAndSearch: {
                    CurioPrivacyPolicy.shared.isOfflineModeEnabled = false
                    store.privacyRefreshRevision &+= 1
                    needsOfflineConsent = false
                }
            )
        } else {
            WebImageDiscoverySheet(
                store: store,
                initialQuery: request.initialQuery,
                initialScope: request.initialScope,
                collectionIsLocked: colIsLocked,
                onSelectMedia: { mediaRef in
                    store.updateDocumentValue(
                        docID: request.docID,
                        fieldID: request.fieldID,
                        value: .media(mediaRef)
                    )
                    store.webImageSearchRequest = nil
                }
            )
        }
    }
}

// MARK: - 15. Built-In 100% Local On-Device Quick Recipes Sheet (`QuickRecipeEngine`)

public struct QuickRecipesSheet: View {
    @Bindable var store: WorkspaceStore

    @Environment(\.dismiss) private var dismiss
    @State private var selectedRecipe: QuickRecipeKind = .subscriptionQuickAdd
    @State private var targetCollectionID: UUID?
    @State private var subscriptionInput: String = ""
    @State private var urlInput: String = ""
    @State private var clipboardInput: String = ""
    @State private var sourceDocumentID: UUID?
    @State private var clearPrimaryTitle: Bool = false
    @State private var resetDatesToToday: Bool = true

    public init(store: WorkspaceStore) {
        self.store = store
    }

    private var unlockedCollections: [CollectionSchema] {
        store.collections.filter { store.isCollectionUnlocked($0) }
    }

    private var resolvedCollection: CollectionSchema? {
        if let id = targetCollectionID, let hit = unlockedCollections.first(where: { $0.id == id }) {
            return hit
        }
        if let active = store.activeCollection, store.isCollectionUnlocked(active) {
            return active
        }
        return unlockedCollections.first
    }

    private var documentsInResolvedCollection: [DocumentRecord] {
        guard let col = resolvedCollection else { return [] }
        return store.orderedDocumentIDs.compactMap { id in
            guard let d = store.documentsByID[id], d.collectionID == col.id else { return nil }
            return d
        }
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ZStack {
                HStack {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 12, weight: .semibold))
                            .frame(width: 22, height: 22)
                    }
                    .curioGlassButton(shape: .circle)
                    .accessibilityLabel("Close Quick Recipes")
                    Spacer()
                }
                Text("Quick Recipes")
                    .font(.system(size: 14, weight: .semibold))
            }
            .padding(.horizontal, 20)
            .padding(.top, 14)

            Text("100% on-device smart capture and clean templates — runs locally with zero iCloud Shortcuts sync and zero network calls.")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 20)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(QuickRecipeKind.allCases) { kind in
                        let isSelected = (selectedRecipe == kind)
                        Button {
                            selectedRecipe = kind
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: kind.symbolName)
                                    .font(.system(size: 11, weight: .semibold))
                                Text(shortTabLabel(for: kind))
                                    .font(.system(size: 12, weight: isSelected ? .semibold : .medium))
                            }
                            .foregroundStyle(isSelected ? Color.white : Color.primary)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 6)
                            .background(Capsule().fill(isSelected ? Color.accentColor : Color.primary.opacity(0.06)))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 20)
            }
            .curioFluidScroll(axes: .horizontal, edgeBlurLength: 18)

            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    CurioFormCard {
                        CurioFormControlRow("Target Collection", trailingInset: CurioFormMetrics.switchTrailingPadding) {
                            Picker(
                                "",
                                selection: Binding(
                                    get: { resolvedCollection?.id },
                                    set: { newID in
                                        targetCollectionID = newID
                                        sourceDocumentID = nil
                                    }
                                )
                            ) {
                                if unlockedCollections.isEmpty {
                                    Text("No Unlocked Collections").tag(UUID?.none)
                                } else {
                                    ForEach(unlockedCollections) { col in
                                        Text(col.name).tag(UUID?.some(col.id))
                                    }
                                }
                            }
                            .labelsHidden()
                            .pickerStyle(.menu)
                            .fixedSize()
                        }
                    }

                    Text(selectedRecipe.subtitle)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 4)

                    recipeFormBody
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 16)
            }
            .curioFluidScroll(edgeBlurLength: 20)

            HStack(spacing: 8) {
                Spacer()
                Button("Cancel") {
                    dismiss()
                }
                .curioPillButton()
                .keyboardShortcut(.cancelAction)

                Button(primaryActionTitle) {
                    executeSelectedRecipe()
                }
                .curioPillButton(prominent: true)
                .keyboardShortcut(.defaultAction)
                .disabled(!canExecuteSelectedRecipe)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 16)
        }
        .frame(width: 530, height: 485)
        .onAppear {
            targetCollectionID = store.activeCollection?.id ?? unlockedCollections.first?.id
            if let selDoc = store.primarySelectedDocument {
                sourceDocumentID = selDoc.id
            } else {
                sourceDocumentID = documentsInResolvedCollection.first?.id
            }
        }
    }

    private func shortTabLabel(for kind: QuickRecipeKind) -> String {
        switch kind {
        case .subscriptionQuickAdd: return "Subscription"
        case .urlBookmark: return "URL Bookmark"
        case .structuredClipboard: return "Paste Rows / K=V"
        case .cloneCleanTemplate: return "Clean Template"
        }
    }

    @ViewBuilder
    private var recipeFormBody: some View {
        switch selectedRecipe {
        case .subscriptionQuickAdd:
            let trimmed = subscriptionInput.trimmingCharacters(in: .whitespacesAndNewlines)
            let parsed = QuickRecipeEngine.parseSubscriptionQuickAdd(trimmed.isEmpty ? "Netflix $15.49/mo" : trimmed)

            CurioFormCard {
                HStack(spacing: 8) {
                    TextField(
                        "",
                        text: $subscriptionInput,
                        prompt: Text("e.g. Netflix $15.49/mo, Apple Developer $99 yearly, Raycast €8/month")
                            .foregroundStyle(.secondary.opacity(0.6))
                    )
                    .textFieldStyle(.plain)
                    .font(.system(size: 13.5))
                    .onSubmit {
                        if canExecuteSelectedRecipe { executeSelectedRecipe() }
                    }
                }
                .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                .frame(minHeight: CurioFormMetrics.rowMinHeight)
            }

            CurioFormCard {
                CurioFormControlRow("Service", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                    Text(parsed.serviceName)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(trimmed.isEmpty ? .secondary : .primary)
                }
                CurioFormDivider()
                CurioFormControlRow("Amount & Currency", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                    Text(parsed.amount.map { String(format: "%.2f %@", $0, parsed.currencyCode) } ?? "—")
                        .font(.system(size: 12.5, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
                CurioFormDivider()
                CurioFormControlRow("Billing Cycle", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                    Text(parsed.billingCycle)
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                }
            }

        case .urlBookmark:
            let trimmed = urlInput.trimmingCharacters(in: .whitespacesAndNewlines)
            let parsed = QuickRecipeEngine.parseURLBookmark(trimmed)

            CurioFormCard {
                HStack(spacing: 8) {
                    TextField(
                        "",
                        text: $urlInput,
                        prompt: Text("https://linear.app/features — Linear Product Guide")
                            .foregroundStyle(.secondary.opacity(0.6))
                    )
                    .textFieldStyle(.plain)
                    .font(.system(size: 13))
                    .onSubmit {
                        if canExecuteSelectedRecipe { executeSelectedRecipe() }
                    }

                    Button("Paste") {
                        if let str = NSPasteboard.general.string(forType: .string) {
                            urlInput = str.trimmingCharacters(in: .whitespacesAndNewlines)
                        }
                    }
                    .curioPillButton(compact: true)
                }
                .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                .frame(minHeight: CurioFormMetrics.rowMinHeight)
            }

            if let parsed {
                CurioFormCard {
                    CurioFormControlRow("Suggested Title", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                        Text(parsed.suggestedTitle)
                            .font(.system(size: 12.5, weight: .semibold))
                            .lineLimit(1)
                    }
                    CurioFormDivider()
                    CurioFormControlRow("Domain", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                        Text(parsed.hostDomain)
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }
                }
            }

        case .structuredClipboard:
            let targetFields = resolvedCollection.map { store.fieldsByCollection[$0.id] ?? [] } ?? []
            let batch = QuickRecipeEngine.parseKeyValueOrDelimitedClipboard(clipboardInput, targetFields: targetFields)

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Paste `Key: Value` lines, JSON, TSV/CSV rows, or plain titles:")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Load Clipboard") {
                        if let str = NSPasteboard.general.string(forType: .string) {
                            clipboardInput = str
                        }
                    }
                    .curioPillButton(compact: true)
                }

                TextEditor(text: $clipboardInput)
                    .font(.system(size: 12, design: .monospaced))
                    .scrollContentBackground(.hidden)
                    .padding(8)
                    .frame(height: 124)
                    .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.75)
                    )

                if !batch.records.isEmpty {
                    let modeLabel: String = {
                        switch batch.mode {
                        case .keyValueRecord: return "Key = Value Record"
                        case .tabularRows: return "Spreadsheet / JSON Rows"
                        case .plainLines: return "Title Lines"
                        }
                    }()
                    Text("Detected \(batch.records.count) record\(batch.records.count == 1 ? "" : "s") (\(modeLabel)).")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(Color.accentColor)
                        .padding(.horizontal, 4)
                }
            }

        case .cloneCleanTemplate:
            let docs = documentsInResolvedCollection
            let fields = resolvedCollection.map { store.fieldsByCollection[$0.id] ?? [] } ?? []

            CurioFormCard {
                CurioFormControlRow("Source Document", trailingInset: CurioFormMetrics.switchTrailingPadding) {
                    Picker(
                        "",
                        selection: Binding(
                            get: { sourceDocumentID ?? docs.first?.id },
                            set: { sourceDocumentID = $0 }
                        )
                    ) {
                        if docs.isEmpty {
                            Text("No Documents").tag(UUID?.none)
                        } else {
                            ForEach(docs) { d in
                                Text(d.primaryTitle(fields: fields)).tag(UUID?.some(d.id))
                            }
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .frame(maxWidth: 230)
                }

                CurioFormDivider()

                CurioFormToggleRow(
                    "Clear Primary Title",
                    isOn: $clearPrimaryTitle,
                    subtitle: "Leaves title blank instead of appending ' (Template)'"
                )

                CurioFormDivider()

                CurioFormToggleRow(
                    "Reset Dates to Today",
                    isOn: $resetDatesToToday,
                    subtitle: "Updates date fields to today while scrubbing secrets & serial/ISBN codes"
                )
            }
        }
    }

    private var primaryActionTitle: String {
        switch selectedRecipe {
        case .subscriptionQuickAdd: return "Add Subscription"
        case .urlBookmark: return "Save Bookmark"
        case .structuredClipboard: return "Import Records"
        case .cloneCleanTemplate: return "Clone Clean Template"
        }
    }

    private var canExecuteSelectedRecipe: Bool {
        guard resolvedCollection != nil else { return false }
        switch selectedRecipe {
        case .subscriptionQuickAdd:
            return !subscriptionInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        case .urlBookmark:
            return QuickRecipeEngine.parseURLBookmark(urlInput) != nil
        case .structuredClipboard:
            return !clipboardInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        case .cloneCleanTemplate:
            return (sourceDocumentID ?? documentsInResolvedCollection.first?.id) != nil
        }
    }

    private func executeSelectedRecipe() {
        guard let col = resolvedCollection else { return }
        switch selectedRecipe {
        case .subscriptionQuickAdd:
            if store.applySubscriptionQuickRecipe(subscriptionInput, in: col.id) != nil {
                dismiss()
            }
        case .urlBookmark:
            if store.applyURLBookmarkQuickRecipe(urlInput, in: col.id) != nil {
                dismiss()
            }
        case .structuredClipboard:
            if store.applyClipboardBatchQuickRecipe(clipboardInput, in: col.id) > 0 {
                dismiss()
            }
        case .cloneCleanTemplate:
            if let docID = sourceDocumentID ?? documentsInResolvedCollection.first?.id,
               store.applyCleanTemplateCloneRecipe(
                   from: docID,
                   clearPrimaryTitle: clearPrimaryTitle,
                   resetDatesToToday: resetDatesToToday
               ) != nil {
                dismiss()
            }
        }
    }
}

// MARK: - Craft-Style Monospaced Code Block Editor Card (macOS)

struct CurioCodeBlockEditorCard: View {
    let title: String
    let configuredLanguage: String?
    let showLineNumbers: Bool
    @Binding var rawText: String

    @Environment(\.colorScheme) private var colorScheme
    @State private var isPreviewingHighlight: Bool = false

    var body: some View {
        let parsed = CodeBlockParsedContent.parse(raw: rawText, configuredLanguage: configuredLanguage)
        let activeOverride = parsed.explicitFenceLanguage
        let displayLang = parsed.resolvedLanguage
        let langColor = Color(hex: displayLang.accentHex)
        let lines = parsed.lines
        let charCount = parsed.code.count
        let cardSurface = colorScheme == .dark
            ? Color(red: 0.11, green: 0.12, blue: 0.145)
            : Color(red: 0.962, green: 0.967, blue: 0.978)

        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 8) {
                Label(title, systemImage: "curlybraces")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer()
            }

            VStack(alignment: .leading, spacing: 0) {
                // Top Craft-style Code Block Bar: Language Selector Pill + Edit/Preview + Paste
                HStack(spacing: 8) {
                    Menu {
                        Button {
                            rawText = CodeBlockParsedContent.encode(code: parsed.code, overrideLanguage: nil)
                        } label: {
                            HStack {
                                Text("Auto-Detect")
                                if activeOverride == nil { Image(systemName: "checkmark") }
                            }
                        }
                        Divider()
                        ForEach(CodeBlockLanguage.allCases.filter { $0 != .auto }) { lang in
                            Button {
                                rawText = CodeBlockParsedContent.encode(code: parsed.code, overrideLanguage: lang)
                            } label: {
                                HStack {
                                    Text(lang.displayName)
                                    if activeOverride == lang { Image(systemName: "checkmark") }
                                }
                            }
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "curlybraces")
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .foregroundStyle(langColor)
                            Text(displayLang.displayName)
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(.primary)
                            Image(systemName: "chevron.up.chevron.down")
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3.5)
                        .background(langColor.opacity(colorScheme == .dark ? 0.20 : 0.12), in: Capsule())
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()

                    Spacer(minLength: 6)

                    Button {
                        isPreviewingHighlight.toggle()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: isPreviewingHighlight ? "pencil" : "sparkles")
                                .font(.system(size: 10, weight: .semibold))
                            Text(isPreviewingHighlight ? "Edit" : "Highlight")
                                .font(.system(size: 11, weight: .semibold))
                        }
                        .foregroundStyle(isPreviewingHighlight ? Color.accentColor : .secondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3.5)
                        .background(Color.primary.opacity(0.055), in: Capsule())
                    }
                    .buttonStyle(.plain)

                    Button {
                        if let clip = NSPasteboard.general.string(forType: .string), !clip.isEmpty {
                            rawText = CodeBlockParsedContent.encode(code: clip, overrideLanguage: activeOverride)
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "doc.on.clipboard")
                                .font(.system(size: 10, weight: .semibold))
                            Text("Paste")
                                .font(.system(size: 11, weight: .semibold))
                        }
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3.5)
                        .background(Color.primary.opacity(0.055), in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 7)
                .background(Color.primary.opacity(colorScheme == .dark ? 0.035 : 0.025))

                Divider().opacity(0.55)

                if isPreviewingHighlight && !parsed.code.isEmpty {
                    CurioCodeBlockCardView(
                        rawValue: rawText,
                        configuredLanguage: configuredLanguage,
                        showLineNumbers: showLineNumbers
                    )
                    .padding(8)
                } else {
                    HStack(alignment: .top, spacing: 0) {
                        if showLineNumbers {
                            VStack(alignment: .trailing, spacing: 3) {
                                ForEach(1...max(1, lines.count), id: \.self) { num in
                                    Text("\(num)")
                                        .font(.system(size: 12, weight: .regular, design: .monospaced))
                                        .foregroundStyle(.tertiary)
                                        .frame(height: 17, alignment: .trailing)
                                }
                            }
                            .padding(.leading, 10)
                            .padding(.trailing, 8)
                            .padding(.vertical, 10)
                            .background(Color.primary.opacity(colorScheme == .dark ? 0.025 : 0.018))

                            Rectangle()
                                .fill(Color.primary.opacity(0.06))
                                .frame(width: 1)
                        }

                        TextField(
                            "",
                            text: Binding(
                                get: { parsed.code },
                                set: { updatedBody in
                                    rawText = CodeBlockParsedContent.encode(code: updatedBody, overrideLanguage: activeOverride)
                                }
                            ),
                            prompt: Text("// Enter code, cURL command, SQL query, or design tokens…")
                                .foregroundStyle(.secondary.opacity(0.6)),
                            axis: .vertical
                        )
                        .lineLimit(5...16)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12.5, weight: .regular, design: .monospaced))
                        .autocorrectionDisabled(true)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }

                Divider().opacity(0.45)

                HStack {
                    Text("SF Mono · \(lines.count) \(lines.count == 1 ? "line" : "lines")")
                        .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(.tertiary)
                    Spacer()
                    Text("\(charCount) chars")
                        .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(.tertiary)
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 5)
                .background(Color.primary.opacity(colorScheme == .dark ? 0.02 : 0.015))
            }
            .background(cardSurface, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(Color.primary.opacity(colorScheme == .dark ? 0.15 : 0.09), lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
        }
    }
}
