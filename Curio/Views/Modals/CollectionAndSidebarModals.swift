import AppIntents
import AppKit
import CoreImage.CIFilterBuiltins
import CryptoKit
import CurioCore
import SwiftUI
import TipKit
import UniformTypeIdentifiers

// MARK: - 1. `New collection` / `Edit collection` Sheet (`media_...9b09bdaf.jpg`)

public struct NewCollectionSheet: View {
    @Bindable var store: WorkspaceStore
    public var editingCollection: CollectionSchema?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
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
    @State private var browsingMode: CollectionBrowsingMode
    @State private var galleryCardStyle: GalleryCardStyle
    @State private var cardPreviewMode: CollectionCardPreviewMode
    @State private var cardPreviewFieldID: UUID?
    @State private var showMoreOptions: Bool = false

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
            _iconName = State(initialValue: CurioCollectionIcons.outlineName(for: col.iconName))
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
            _browsingMode = State(initialValue: col.browsingMode)
            _galleryCardStyle = State(initialValue: col.galleryCardStyle)
            _cardPreviewMode = State(initialValue: col.cardPreviewMode)
            _cardPreviewFieldID = State(initialValue: col.cardPreviewFieldID)
        } else {
            let isTutorialSneaker = store.isTutorialStepActive(.makeCollection)
            _step = State(initialValue: isTutorialSneaker ? .form : .templateGrid)
            _selectedBlueprint = State(initialValue: nil)
            _name = State(initialValue: isTutorialSneaker ? SneakerTutorialSpec.defaultCollectionName : "")
            _iconName = State(initialValue: isTutorialSneaker ? SneakerTutorialSpec.defaultIconName : "folder")
            _showsIcon = State(initialValue: true)
            _accentHex = State(initialValue: isTutorialSneaker ? SneakerTutorialSpec.defaultAccentHex : "#007AFF")
            _parentID = State(initialValue: store.newCollectionDefaultParentID)
            _isLocked = State(initialValue: false)
            _localOnly = State(initialValue: false)
            _autoFillEnabled = State(initialValue: false)
            _catalogCategory = State(initialValue: .generalWiki)
            _customEndpoint = State(initialValue: "")
            _groupingMode = State(initialValue: .dividers)
            _shortcutsPolicy = State(initialValue: .allowed)
            _itemSingularName = State(initialValue: "")
            _itemPluralName = State(initialValue: "")
            _browsingMode = State(initialValue: .list)
            _galleryCardStyle = State(initialValue: .framed)
            _cardPreviewMode = State(initialValue: .automatic)
            _cardPreviewFieldID = State(initialValue: nil)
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
        .curioFlexibleSheetFrame(idealWidth: 472, idealHeight: step == .templateGrid ? 570 : 550)
        .curioMacTutorialModalGuide(
            store: store,
            step: .makeCollection,
            title: "Create Sneaker Collection",
            instruction: "Click ✓ Save in the top-right."
        )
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
                            browsingMode = .list
                            galleryCardStyle = .framed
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
                                browsingMode = tpl.defaultLayout == .grid ? .gallery : .list
                                galleryCardStyle = .framed
                                withAnimation(CurioMotion.fluidSpring) {
                                    step = .form
                                }
                            } label: {
                                VStack(alignment: .leading, spacing: 8) {
                                    Image(systemName: tpl.iconName)
                                        .font(.system(size: 19, weight: .medium))
                                        .foregroundStyle(Color.curioAccessibleForeground(hex: tpl.accentHex, colorScheme: colorScheme))
                                    Text(tpl.name)
                                        .font(CurioTypography.rowTitleSelected)
                                        .foregroundStyle(.primary)
                                    Text(tpl.subtitle)
                                        .font(CurioTypography.secondaryMeta)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(2)
                                        .multilineTextAlignment(.leading)
                                }
                                .frame(maxWidth: .infinity, minHeight: 88, alignment: .topLeading)
                                .padding(CurioSpacing.sm)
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
                        CurioMacToolbarIcon("xmark")
                            .frame(width: 24, height: 24)
                    }
                    .curioGlassButton(shape: .circle)
                    .help("Close")
                    .accessibilityLabel("Close")
                    Spacer()
                }
                Text("New collection")
                    .font(CurioTypography.sheetTitle)
            }
            .padding(.horizontal, CurioSpacing.lg)
            .frame(height: CurioSpacing.sheetHeaderHeight)
        }
    }

    // MARK: Step 2 — `New collection` / `Edit collection` Form (`media_...9b09bdaf.jpg`)

    private var collectionFormStep: some View {
        let isEditing = editingCollection != nil
        let isCustomNew = !isEditing && selectedBlueprint == nil

        return ScrollView {
            VStack(alignment: .leading, spacing: CurioFormMetrics.cardSpacing) {
                    CurioFormCard {
                        CurioFormLabeledTextFieldRow(
                            "Name",
                            text: $name,
                            prompt: selectedBlueprint?.name ?? "Collection name",
                            isRequired: true
                        )
                    }

                    if editingCollection == nil && store.isTutorialStepActive(.makeCollection) {
                        VStack(alignment: .leading, spacing: 6) {
                            CurioSectionHeader("Preset Starter Fields")
                            CurioFormCard {
                                ForEach(Array(SneakerTutorialSpec.presetFieldsPreview.enumerated()), id: \.offset) { idx, item in
                                    HStack(spacing: 10) {
                                        Image(systemName: item.symbolName)
                                            .font(.system(size: 13.5, weight: .medium))
                                            .foregroundStyle(Color.accentColor)
                                            .frame(width: 22)
                                        Text(item.name)
                                            .font(.system(size: 13.5, weight: .semibold))
                                            .foregroundStyle(.primary)
                                        Spacer()
                                        Text(item.typeBadge)
                                            .font(.system(size: 12))
                                            .foregroundStyle(.secondary)
                                    }
                                    .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                                    .frame(height: 36)

                                    if idx < SneakerTutorialSpec.presetFieldsPreview.count - 1 {
                                        CurioFormDivider()
                                    }
                                }
                            }
                        }
                    }

                    // Icon & Circular Color Swatches Card (`media_...9b09bdaf.jpg`)
                    CurioFormCard {
                        CurioFormControlRow("Icon", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                            Menu {
                                Picker(
                                    "Icon",
                                    selection: Binding<String>(
                                        get: { showsIcon ? iconName : "__none__" },
                                        set: { chosen in
                                            if chosen == "__none__" {
                                                showsIcon = false
                                            } else {
                                                iconName = chosen
                                                showsIcon = true
                                            }
                                        }
                                    )
                                ) {
                                    Label("None (No Icon)", systemImage: "eye.slash").tag("__none__")
                                    Divider()
                                    ForEach(CurioColorPalette.collectionIcons, id: \.self) { sym in
                                        Label(CurioColorPalette.iconLabel(for: sym), systemImage: sym).tag(sym)
                                    }
                                }
                                .pickerStyle(.inline)
                                .labelsHidden()
                            } label: {
                                if showsIcon {
                                    Image(systemName: iconName)
                                        .font(.system(size: 17, weight: .medium))
                                        .foregroundStyle(Color.curioAccessibleForeground(hex: accentHex, colorScheme: colorScheme))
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
                                                    .foregroundStyle(swatch.hex.uppercased() == "#FFCC00" ? Color.black.opacity(0.82) : .white)
                                            }
                                        }
                                    }
                                    .buttonStyle(.plain)
                                    .help(swatch.name)
                                    .accessibilityLabel("Accent color \(swatch.name)")
                                    .accessibilityAddTraits(selected ? .isSelected : [])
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
                            Picker("Location", selection: $parentID) {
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
                            .frame(maxWidth: 250, alignment: .trailing)
                        }
                    }

                    // Protect with Touch ID / Password, Device-Only Isolation & Shortcuts Privacy
                    CurioFormCard {
                        CurioFormToggleRow("Protect with password / Touch ID", isOn: $isLocked)
                        CurioFormDivider()
                        CurioFormToggleRow("Keep on this device only", isOn: $localOnly)
                        CurioFormDivider()
                        CurioFormControlRow("Shortcuts Access") {
                            Picker("Shortcuts Access", selection: $shortcutsPolicy) {
                                Text("Allowed").tag(CollectionShortcutsPolicy.allowed)
                                Text("Require Touch ID").tag(CollectionShortcutsPolicy.requireBiometrics)
                                Text("Hidden from Shortcuts").tag(CollectionShortcutsPolicy.disabled)
                            }
                            .labelsHidden()
                            .pickerStyle(.menu)
                            .fixedSize()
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

                    // Progressive Disclosure: Online Catalog Auto-Fill, Card Preview & Item Terminology
                    CurioFormCard {
                        CurioFormToggleRow(
                            "Auto-fill from online catalog",
                            isOn: $autoFillEnabled,
                            subtitle: "Look up books, movies, games, music, or custom REST metadata when adding items."
                        )

                        if autoFillEnabled {
                            CurioFormDivider()
                            CurioFormControlRow("Catalog Source") {
                                Picker("Catalog Source", selection: $catalogCategory) {
                                    ForEach(CatalogCategory.allCases) { cat in
                                        Label(cat.displayName, systemImage: cat.symbolName).tag(cat)
                                    }
                                }
                                .labelsHidden()
                                .pickerStyle(.menu)
                                .fixedSize()
                            }

                            if catalogCategory == .customREST {
                                CurioFormDivider()
                                CurioFormLabeledTextFieldRow(
                                    "Endpoint URL",
                                    text: $customEndpoint,
                                    prompt: "https://api.example.com/search?q={query}",
                                    monospaced: true
                                )
                            }
                        }
                    }

                    CurioFormCard {
                        DisclosureGroup(
                            isExpanded: $showMoreOptions
                        ) {
                            VStack(spacing: 0) {
                                let editColFields: [FieldDefinition] = editingCollection.flatMap { store.fieldsByCollection[$0.id] } ?? []
                                let addressFields = CurioCollectionMapResolver.anyAddressFields(in: editColFields)
                                let hasAddressField: Bool = {
                                    if editingCollection != nil {
                                        return !addressFields.isEmpty
                                    }
                                    return selectedBlueprint?.makeSchema().fields.contains(where: { $0.kind == .address }) == true
                                }()
                                let allowedPreviewModes = CollectionCardPreviewMode.allCases.filter {
                                    $0 != .mapPreview || hasAddressField || cardPreviewMode == .mapPreview
                                }

                                CurioFormDivider()
                                CurioFormControlRow("Card Preview") {
                                    Picker("Card Preview", selection: $cardPreviewMode) {
                                        ForEach(allowedPreviewModes) { previewMode in
                                            Text(previewMode.displayName).tag(previewMode)
                                        }
                                    }
                                    .labelsHidden()
                                    .pickerStyle(.menu)
                                    .fixedSize()
                                }

                                if cardPreviewMode == .specificImageField,
                                   editingCollection != nil {
                                    let imgFields = editColFields.filter { $0.kind == .image }
                                    if !imgFields.isEmpty {
                                        CurioFormDivider()
                                        CurioFormControlRow("Image Field") {
                                            Picker("Image Field", selection: $cardPreviewFieldID) {
                                                Text("Automatic").tag(UUID?.none)
                                                ForEach(imgFields) { imgF in
                                                    Text(imgF.name).tag(UUID?.some(imgF.id))
                                                }
                                            }
                                            .labelsHidden()
                                            .pickerStyle(.menu)
                                            .fixedSize()
                                        }
                                    }
                                } else if cardPreviewMode == .mapPreview,
                                          addressFields.count > 1 {
                                    CurioFormDivider()
                                    CurioFormControlRow("Map Field") {
                                        Picker("Map Field", selection: $cardPreviewFieldID) {
                                            Text("Automatic").tag(UUID?.none)
                                            ForEach(addressFields) { addrF in
                                                Text(addrF.name).tag(UUID?.some(addrF.id))
                                            }
                                        }
                                        .labelsHidden()
                                        .pickerStyle(.menu)
                                        .fixedSize()
                                    }
                                }

                                CurioFormDivider()
                                CurioFormLabeledTextFieldRow(
                                    "Singular item label",
                                    text: $itemSingularName,
                                    prompt: "Document (e.g. Book or Recipe)"
                                )

                                CurioFormDivider()
                                CurioFormLabeledTextFieldRow(
                                    "Plural item label",
                                    text: $itemPluralName,
                                    prompt: "Documents (e.g. Books or Recipes)"
                                )
                            }
                        } label: {
                            HStack(spacing: 6) {
                                Text("Advanced Display & Terminology")
                                    .font(.system(size: 13.5, weight: .regular))
                                    .foregroundStyle(.primary)
                                Spacer()
                            }
                            .padding(.vertical, 6)
                        }
                        .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                        .padding(.vertical, 4)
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
                    } else {
                        Button {
                            withAnimation(CurioMotion.fluidSpring) {
                                step = .templateGrid
                            }
                        } label: {
                            CurioMacToolbarIcon("chevron.backward")
                                .frame(width: 24, height: 24)
                        }
                        .curioGlassButton(shape: .circle)
                        .help("Back to Templates")
                        .accessibilityLabel("Back to Templates")
                    }

                    Spacer()

                    CurioGlassCluster(spacing: 8) {
                        CurioHeaderInfoButton(
                            title: "Collection Options",
                            summary: "Customize how documents in this collection are organized, protected, and synced.",
                            steps: [
                                ("Protect with password / Touch ID", "Encrypts every document and media attachment in this collection on disk with AES-256-GCM and hides it from search until unlocked."),
                                ("Keep on this device only", "Excludes this collection from multi-device QR sync so sensitive local collections stay strictly on this Mac."),
                                ("Shortcuts Access", "Choose Allowed, Require Touch ID, or Hidden to control whether this collection is accessible to Apple Shortcuts and Siri."),
                                ("Auto fill from online catalog", "Enables title, ISBN, and IMDb lookups from public catalogs when adding or editing documents.")
                            ]
                        )

                        let isTutorialMakeCol = editingCollection == nil && store.isTutorialStepActive(.makeCollection)
                        Button {
                            commitCollectionForm(openFieldsAfter: isCustomNew)
                        } label: {
                            CurioMacToolbarIcon((isCustomNew && !isTutorialMakeCol) ? "arrow.forward" : "checkmark")
                                .frame(width: 24, height: 24)
                        }
                        .curioGlassButton(prominent: true, shape: .circle)
                        .curioTutorialTarget(
                            isTutorialMakeCol,
                            step: .makeCollection,
                            id: "macNewCollectionConfirmButton",
                            shape: .circle,
                            priority: 50,
                            insetPadding: 2.5
                        )
                        .help(isTutorialMakeCol ? "Create Collection" : (isCustomNew ? "Create & Customize Fields" : "Save"))
                        .accessibilityLabel(isTutorialMakeCol ? "Create" : (isCustomNew ? "Next" : "Save"))
                        .keyboardShortcut(.defaultAction)
                    }
                }

                Text(isEditing ? "Edit collection" : "New collection")
                    .font(CurioTypography.sheetTitle)
            }
            .padding(.horizontal, CurioSpacing.lg)
            .frame(height: CurioSpacing.sheetHeaderHeight)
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
            existing.browsingMode = browsingMode
            existing.defaultLayout = browsingMode == .gallery ? .grid : .table
            existing.galleryCardStyle = galleryCardStyle
            existing.cardPreviewMode = cardPreviewMode
            existing.cardPreviewFieldID = (cardPreviewMode == .specificImageField || cardPreviewMode == .mapPreview) ? cardPreviewFieldID : nil
            if catalogCategory == .customREST {
                var cfg = existing.customCatalogConfig ?? CustomRESTCatalogConfig()
                cfg.endpointTemplate = customEndpoint
                existing.customCatalogConfig = cfg
            }
            store.updateCollection(existing)
            dismiss()
            return
        }

        if editingCollection == nil && store.isTutorialStepActive(.makeCollection) {
            if let created = store.createTutorialSneakerCollectionFromSheet(
                name: finalName,
                iconName: iconName,
                showsIcon: showsIcon,
                accentHex: accentHex,
                parentID: parentID
            ) {
                let createdCollectionID = created.id
                dismiss()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) {
                    if store.selectedCollectionID != createdCollectionID {
                        store.selectCollection(createdCollectionID, recordHistory: false)
                    }
                    store.openFieldsInEditMode = false
                    store.showSchemaDesignerSheet = true
                }
                return
            }
        }

        if let blueprint = selectedBlueprint {
            if var created = store.createCollectionFromTemplate(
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
                itemPluralName: cleanedPlural.isEmpty ? nil : cleanedPlural,
                browsingMode: browsingMode,
                galleryCardStyle: galleryCardStyle
            ) {
                var needsUpdate = false
                if created.cardPreviewMode != cardPreviewMode || created.cardPreviewFieldID != cardPreviewFieldID {
                    created.cardPreviewMode = cardPreviewMode
                    created.cardPreviewFieldID = (cardPreviewMode == .specificImageField || cardPreviewMode == .mapPreview) ? cardPreviewFieldID : nil
                    needsUpdate = true
                }
                if created.autoFillEnabled != autoFillEnabled || created.catalogCategory != catalogCategory || catalogCategory == .customREST {
                    created.autoFillEnabled = autoFillEnabled
                    created.catalogCategory = catalogCategory
                    if catalogCategory == .customREST {
                        var cfg = created.customCatalogConfig ?? CustomRESTCatalogConfig()
                        cfg.endpointTemplate = customEndpoint
                        created.customCatalogConfig = cfg
                    }
                    needsUpdate = true
                }
                if needsUpdate {
                    store.updateCollection(created)
                }
                dismiss()
            }
        } else {
            if var created = store.createBlankCollection(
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
                itemPluralName: cleanedPlural.isEmpty ? nil : cleanedPlural,
                browsingMode: browsingMode,
                galleryCardStyle: galleryCardStyle
            ) {
                var needsBlankUpdate = false
                if created.cardPreviewMode != cardPreviewMode || created.cardPreviewFieldID != cardPreviewFieldID {
                    created.cardPreviewMode = cardPreviewMode
                    created.cardPreviewFieldID = (cardPreviewMode == .specificImageField || cardPreviewMode == .mapPreview) ? cardPreviewFieldID : nil
                    needsBlankUpdate = true
                }
                if autoFillEnabled && catalogCategory == .customREST {
                    var cfg = created.customCatalogConfig ?? CustomRESTCatalogConfig()
                    cfg.endpointTemplate = customEndpoint
                    created.customCatalogConfig = cfg
                    needsBlankUpdate = true
                }
                if needsBlankUpdate {
                    store.updateCollection(created)
                }
                let createdCollectionID = created.id
                store.selectCollection(createdCollectionID)
                dismiss()
                if openFieldsAfter {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                        if store.selectedCollectionID != createdCollectionID {
                            store.selectCollection(createdCollectionID, recordHistory: false)
                        }
                        store.openFieldsInEditMode = true
                        store.showSchemaDesignerSheet = true
                    }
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
                        helpTitle: "Sidebar Icons",
                        helpMessage: "Individual collections can also hide their icon via Edit Collection or right-clicking the collection in the sidebar."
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
                                            .frame(width: 24, height: 24)
                                            .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                    .disabled(idx == 0)
                                    .opacity(idx == 0 ? 0.3 : 0.85)
                                    .help("Move Section Up")
                                    .accessibilityLabel("Move \(pref.kind.displayName) Up")

                                    Button {
                                        store.moveSidebarSection(pref.kind, delta: 1)
                                    } label: {
                                        Image(systemName: "chevron.down")
                                            .font(.system(size: 11, weight: .semibold))
                                            .frame(width: 24, height: 24)
                                            .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                    .disabled(idx == sections.count - 1)
                                    .opacity(idx == sections.count - 1 ? 0.3 : 0.85)
                                    .help("Move Section Down")
                                    .accessibilityLabel("Move \(pref.kind.displayName) Down")
                                }

                                Toggle("Show \(pref.kind.displayName)", isOn: Binding(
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
                                .accessibilityLabel("Show \(pref.kind.displayName)")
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
                            Picker("Pinned Preview Items", selection: $store.sidebarSettings.pinnedPreviewLimit) {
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
                    Button {
                        dismiss()
                    } label: {
                        CurioMacToolbarIcon("xmark")
                            .frame(width: 24, height: 24)
                    }
                    .curioGlassButton(shape: .circle)
                    .help("Close")
                    .accessibilityLabel("Close")
                    .keyboardShortcut(.cancelAction)

                    Spacer()
                }
                Text("Customize Sidebar")
                    .font(CurioTypography.sheetTitle)
            }
            .padding(.horizontal, CurioSpacing.lg)
            .frame(height: CurioSpacing.sheetHeaderHeight)
        }
        .curioFlexibleSheetFrame(idealWidth: 460, idealHeight: 548)
    }
}

// MARK: - 2. `Fields` & `Edit field` Navigation Sheet

public struct FieldsManagerSheet: View {
    @Bindable var store: WorkspaceStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @State private var editingFieldDraft: FieldDefinition?
    @State private var isPushingDetail: Bool = true
    @State private var hoveredExistingFieldID: UUID?
    @State private var isEditMode: Bool
    @State private var draggedFieldID: UUID?
    @State private var fieldDeletionPrompt: CurioConfirmationAlertPrompt?

    public init(store: WorkspaceStore, initialEditMode: Bool = false, initialEditingField: FieldDefinition? = nil) {
        self.store = store
        self._isEditMode = State(initialValue: initialEditMode)
        self._editingFieldDraft = State(initialValue: initialEditingField)
    }

    public var body: some View {
        ZStack {
            if let draft = editingFieldDraft {
                EditFieldView(
                    store: store,
                    initialField: draft,
                    onBack: {
                        isPushingDetail = false
                        CurioMotion.performStateChange(reduceMotion: reduceMotion) {
                            editingFieldDraft = nil
                        }
                    },
                    onSave: { updated in
                        store.saveField(updated)
                        isPushingDetail = false
                        CurioMotion.performStateChange(reduceMotion: reduceMotion) {
                            editingFieldDraft = nil
                        }
                    },
                    onDelete: { idToDelete in
                        if let colID = store.selectedCollectionID {
                            fieldDeletionPrompt = CurioDestructiveImpact.fieldDeletionPrompt(
                                field: draft,
                                collectionID: colID,
                                in: store.coreStore
                            ) {
                                store.deleteField(idToDelete)
                                isPushingDetail = false
                                CurioMotion.performStateChange(reduceMotion: reduceMotion) {
                                    editingFieldDraft = nil
                                }
                            }
                        } else {
                            store.deleteField(idToDelete)
                            isPushingDetail = false
                            CurioMotion.performStateChange(reduceMotion: reduceMotion) {
                                editingFieldDraft = nil
                            }
                        }
                    }
                )
                .transition(.curioSubpagePush(isForward: isPushingDetail, reduceMotion: reduceMotion))
            } else {
                fieldsRootList
                    .transition(.curioSubpagePush(isForward: isPushingDetail, reduceMotion: reduceMotion))
            }
        }
        .clipped()
        .curioFlexibleSheetFrame(idealWidth: 452, idealHeight: 590)
        .curioMacTutorialModalGuide(
            store: store,
            step: store.isTutorialStepActive(.addBarcodeField) ? .addBarcodeField : .configureFieldsAndSummary,
            title: store.isTutorialStepActive(.addBarcodeField) ? "Add Barcode Field" : "Configure Sneaker Fields",
            instruction: fieldsSheetTutorialInstruction,
            checklistItems: store.tutorialStep2ChecklistPills
        )
        .alert(
            fieldDeletionPrompt?.title ?? "Delete Field?",
            isPresented: Binding(
                get: { fieldDeletionPrompt != nil },
                set: { if !$0 { fieldDeletionPrompt = nil } }
            )
        ) {
            Button("Cancel", role: .cancel) {
                fieldDeletionPrompt = nil
            }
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

    private var fieldsSheetTutorialInstruction: String {
        if store.isTutorialStepActive(.addBarcodeField) {
            if editingFieldDraft != nil {
                return "Click ✓ Save in the top-right."
            }
            return "Click Barcode / QR Code."
        }
        let prog = store.tourCoordinator.schemaProgress
        if editingFieldDraft != nil {
            return "Click ✓ Save in the top-right."
        }
        if !prog.hasConditionDropdown {
            return "Click Single-Select to add Condition."
        } else if !prog.hasPhotoField {
            return "Click Image to add Photo."
        } else {
            return "Click Collection Summary Totals."
        }
    }

    private var fieldsRootList: some View {
        let fields = store.activeFields
        let allKinds = FieldKind.allFieldsCatalogOrder
        let dividerInset: CGFloat = isEditMode ? 80 : 50
        let expectedKind = store.isOnboardingTutorialActive ? store.tourCoordinator.expectedFieldKindToAdd : nil
        let highlightSummaryShortcut = store.isOnboardingTutorialActive && store.tourCoordinator.needsSummarySetupInStep2

        return ScrollViewReader { scrollProxy in
            ScrollView {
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

                    // 1B. Collection Summary Totals Shortcut Card
                    if let activeCol = store.activeCollection, activeCol.containerKind == .collection {
                        VStack(alignment: .leading, spacing: 6) {
                            CurioSectionHeader("Collection Summary")
                            CurioFormCard {
                                Button {
                                    dismiss()
                                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) {
                                        store.showSummaryConfigSheet = true
                                    }
                                } label: {
                                    HStack(spacing: 12) {
                                        Image(systemName: "equal.circle")
                                            .font(.system(size: 15, weight: .medium))
                                            .foregroundStyle(Color.accentColor)
                                            .frame(width: 24)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text("Collection Summary Totals…")
                                                .font(.system(size: 13.5, weight: .semibold))
                                                .foregroundStyle(.primary)
                                            Text(
                                                activeCol.summaryEntries.isEmpty
                                                    ? "Calculate Sum, Average, or Count across items in this collection"
                                                    : "^[\(activeCol.summaryEntries.count) summary metric](inflect: true) configured"
                                            )
                                            .font(.system(size: 12))
                                            .foregroundStyle(.secondary)
                                        }
                                        Spacer()
                                        Image(systemName: "chevron.forward")
                                            .font(.system(size: 11.5, weight: .medium))
                                            .foregroundStyle(.tertiary)
                                    }
                                    .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                                    .padding(.vertical, 10)
                                    .contentShape(Rectangle())
                                }
                                .curioInteractiveRowStyle(cornerRadius: 10)
                            }
                            .curioTutorialTarget(
                                highlightSummaryShortcut,
                                step: .configureFieldsAndSummary,
                                id: "macCollectionSummaryShortcutCard",
                                shape: .roundedRect(CurioFormMetrics.cardCornerRadius),
                                priority: 48,
                                insetPadding: 2
                            )
                            .id("summaryShortcutCard")
                        }
                    }

                    // 2. Unified `All Fields` Catalog Card
                    VStack(alignment: .leading, spacing: 6) {
                        CurioSectionHeader("All Fields")

                        CurioFormCard {
                            ForEach(Array(allKinds.enumerated()), id: \.element.id) { idx, kind in
                                catalogFieldKindRow(kind: kind, isTutorialTarget: expectedKind == kind)
                                    .id("catalogKind:\(kind.rawValue)")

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
                .padding(.bottom, 86)
            }
            .onAppear {
                scrollToExpectedTutorialTarget(proxy: scrollProxy, expectedKind: expectedKind, summaryNeeded: highlightSummaryShortcut)
            }
            .onChange(of: expectedKind) { _, nextKind in
                scrollToExpectedTutorialTarget(proxy: scrollProxy, expectedKind: nextKind, summaryNeeded: store.tourCoordinator.needsSummarySetupInStep2)
            }
            .onChange(of: highlightSummaryShortcut) { _, needed in
                if needed {
                    withAnimation(.easeInOut(duration: 0.25)) {
                        scrollProxy.scrollTo("summaryShortcutCard", anchor: .center)
                    }
                }
            }
            .curioFluidScroll {
                // Header: `✕` | `Fields` | `Edit (slider)` / `Save (✓)`
                ZStack {
                    HStack {
                        Button {
                            dismiss()
                        } label: {
                            CurioMacToolbarIcon("xmark")
                                .frame(width: 24, height: 24)
                        }
                        .curioGlassButton(shape: .circle)
                        .help("Close")
                        .accessibilityLabel("Close Fields")
                        .keyboardShortcut(.cancelAction)

                        Spacer()

                        Button {
                            withAnimation(CurioMotion.fluidSpring) {
                                isEditMode.toggle()
                            }
                        } label: {
                            CurioMacToolbarIcon(isEditMode ? "checkmark" : "slider.horizontal.3")
                                .frame(width: 24, height: 24)
                        }
                        .curioGlassButton(prominent: isEditMode, shape: .circle)
                        .help(isEditMode ? "Done Editing" : "Edit Fields")
                        .accessibilityLabel(isEditMode ? "Done" : "Edit")
                    }

                    Text("Fields")
                        .font(CurioTypography.sheetTitle)
                }
                .padding(.horizontal, CurioSpacing.lg)
                .frame(height: CurioSpacing.sheetHeaderHeight)
            }
        }
    }

    private func scrollToExpectedTutorialTarget(
        proxy: ScrollViewProxy,
        expectedKind: FieldKind?,
        summaryNeeded: Bool
    ) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
            withAnimation(.easeInOut(duration: 0.25)) {
                if summaryNeeded {
                    proxy.scrollTo("summaryShortcutCard", anchor: .center)
                } else if let expectedKind {
                    proxy.scrollTo("catalogKind:\(expectedKind.rawValue)", anchor: .center)
                }
            }
        }
    }

    @ViewBuilder
    private func existingFieldRow(field: FieldDefinition, index: Int, allFields: [FieldDefinition]) -> some View {
        let isHovered = hoveredExistingFieldID == field.id && !isEditMode
        let rowBody = HStack(spacing: 12) {
            if isEditMode {
                Button {
                    if let colID = store.selectedCollectionID {
                        fieldDeletionPrompt = CurioDestructiveImpact.fieldDeletionPrompt(
                            field: field,
                            collectionID: colID,
                            in: store.coreStore
                        ) {
                            withAnimation(CurioMotion.fluidSpring) {
                                store.deleteField(field.id)
                            }
                        }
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
                Image(systemName: "chevron.forward")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.tertiary)
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, minHeight: CurioFormMetrics.rowMinHeight, alignment: .leading)
        .padding(.leading, CurioFormMetrics.rowLeadingPadding)
        .padding(.trailing, CurioFormMetrics.rowTrailingPadding)
        .padding(.vertical, 9)
        .background(
            Color.primary.opacity(isHovered ? (colorScheme == .dark ? 0.055 : 0.032) : 0)
        )
        .animation(CurioMotion.hoverAnimation, value: isHovered)
        .contentShape(Rectangle())
        .onHover { hovering in
            if hovering {
                hoveredExistingFieldID = field.id
            } else if hoveredExistingFieldID == field.id {
                hoveredExistingFieldID = nil
            }
        }
        .onTapGesture {
            guard !isEditMode else { return }
            isPushingDetail = true
            CurioMotion.performStateChange(reduceMotion: reduceMotion) {
                editingFieldDraft = field
            }
        }
        .contextMenu {
            Button("Edit Field…") {
                isPushingDetail = true
                CurioMotion.performStateChange(reduceMotion: reduceMotion) {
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
            Button("Delete Field…", role: .destructive) {
                if let colID = store.selectedCollectionID {
                    fieldDeletionPrompt = CurioDestructiveImpact.fieldDeletionPrompt(
                        field: field,
                        collectionID: colID,
                        in: store.coreStore
                    ) {
                        withAnimation(CurioMotion.fluidSpring) {
                            store.deleteField(field.id)
                        }
                    }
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

    private func catalogFieldKindRow(kind: FieldKind, isTutorialTarget: Bool = false) -> some View {
        let targetStep = store.tourCoordinator.activeStep ?? .configureFieldsAndSummary
        return HStack(spacing: 12) {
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
                .padding(.vertical, 8.5)
                .contentShape(Rectangle())
            }
            .curioInteractiveRowStyle(cornerRadius: 7)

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
        .curioTutorialTarget(
            isTutorialTarget,
            step: targetStep,
            id: "macCatalogFieldRow:\(kind.rawValue)",
            shape: .roundedRect(9),
            priority: 45,
            insetPadding: -1
        )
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
                    return "Group (\(itemKind.displayName) × \(field.configuration.groupFixedCount))"
                }
                return "Group (\(itemKind.displayName))"
            case .summary:
                let fn = field.configuration.rollupFunction ?? .count
                return "Summary (\(fn.displayName))"
            case .select, .multiSelect:
                if let listID = field.configuration.sharedPicklistID,
                   let list = store.picklists.first(where: { $0.id == listID }) {
                    return "\(field.kind.displayName) (\(list.name))"
                }
                return field.kind.displayName
            default:
                return field.kind.displayName
            }
        }()
        if field.isPrimaryTitle {
            return "\(base), Title"
        }
        if field.configuration.conditionalVisibility?.isEnabled == true {
            return "\(base), Conditional"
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
        if store.isOnboardingTutorialActive {
            if kind == .summary && store.isTutorialStepActive(.configureFieldsAndSummary) {
                dismiss()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) {
                    store.showSummaryConfigSheet = true
                }
                return
            }
            if let prefilled = store.coreStore.makeTutorialPrefilledFieldDraft(
                kind: kind,
                in: colID,
                activeStep: store.tourCoordinator.activeStep
            ) {
                isPushingDetail = true
                CurioMotion.performStateChange(reduceMotion: reduceMotion) {
                    editingFieldDraft = prefilled
                }
                return
            }
        }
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
        case .barcode:
            cfg.barcodeSymbology = .auto
            cfg.barcodeDisplaySize = .standard
            initialName = "Barcode"
        case .address:
            cfg.documentMapDisplay = .small
            cfg.collectionMapDisplay = .none
            initialName = "Address"
        default:
            break
        }

        let newField = FieldDefinition(
            collectionID: colID,
            name: uniqueFieldName(preferred: initialName, existing: existingFields),
            kind: kind,
            sortOrder: existingCount,
            isPrimaryTitle: existingCount == 0 && kind != .group && kind != .image && kind != .secret && kind != .codeBlock && kind != .address && !kind.isComputed,
            isCoverImage: kind == .image && !existingFields.contains(where: \.isCoverImage),
            showInTable: kind != .image && kind != .secret && kind != .multilineText && kind != .codeBlock,
            configuration: cfg
        )
        isPushingDetail = true
        CurioMotion.performStateChange(reduceMotion: reduceMotion) {
            editingFieldDraft = newField
        }
    }
}

struct FieldReorderDropDelegate: DropDelegate {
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

