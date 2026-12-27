import AppIntents
import AppKit
import CoreImage.CIFilterBuiltins
import CryptoKit
import CurioCore
import SwiftUI
import UniformTypeIdentifiers

// MARK: - 3. `Edit document` / `New document` Sheet (`media_...0d205698.jpg`)

public struct EditDocumentSheet: View {
    private struct GroupSlotRow: Identifiable {
        let id: UUID
        let index: Int
        let value: FieldValue
    }

    @Bindable var store: WorkspaceStore
    @State private var session: DocumentEditorSession
    @State private var groupSlotIDs: [UUID: [UUID]]
    @State private var secretDrafts: [UUID: String] = [:]
    @State private var groupSecretDrafts: [String: String] = [:]
    @State private var revealedSecretDraftFieldIDs: Set<UUID> = []
    @State private var revealedGroupSecretDraftKeys: Set<String> = []
    @State private var isDocumentCoverEnabled: Bool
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
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    public var embeddedInDetailPane: Bool = false
    public var embeddedFloatingTop: (() -> AnyView)? = nil

    public init(
        store: WorkspaceStore,
        initialSession: DocumentEditorSession,
        embeddedInDetailPane: Bool = false,
        embeddedFloatingTop: (() -> AnyView)? = nil
    ) {
        self.store = store
        self._session = State(initialValue: initialSession)
        var initialSlotIDs: [UUID: [UUID]] = [:]
        for f in store.fieldsByCollection[initialSession.collectionID] ?? [] where f.kind == .group {
            let count = f.normalizedGroupItems(from: initialSession.draftDocument.values[f.id]).count
            if count > 0 {
                initialSlotIDs[f.id] = (0..<count).map { _ in UUID() }
            }
        }
        self._groupSlotIDs = State(initialValue: initialSlotIDs)
        self._isDocumentCoverEnabled = State(initialValue: initialSession.draftDocument.coverBanner != nil)
        self.embeddedInDetailPane = embeddedInDetailPane
        self.embeddedFloatingTop = embeddedFloatingTop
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

        let formStack = VStack(alignment: .leading, spacing: CurioFormMetrics.cardSpacing) {
            if let col, !col.containerKind.isNoteContainer, col.containerKind != .webClips {
                autoFillToggleEditorCard(for: col)
            }

            documentCoverEditorCard(allCollectionFields: allColFields)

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

            if !computedFields.isEmpty, let liveCtx {
                liveComputedPreviewCard(fields: computedFields, context: liveCtx)
            }
        }
        .animation(
            (hasVisibilityRules && !reduceMotion) ? .snappy(duration: 0.22, extraBounce: 0) : nil,
            value: visibleStructureIDs
        )

        return ScrollView {
            if embeddedInDetailPane {
                CurioResponsiveDetailInsetLayout {
                    formStack
                }
                .padding(.top, 8)
                .padding(.bottom, 28)
            } else {
                formStack
                    .padding(.horizontal, CurioFormMetrics.sheetHorizontalPadding)
                    .padding(.top, 4)
                    .padding(.bottom, 24)
            }
        }
        .curioFluidScroll(initialHeaderHeight: embeddedInDetailPane ? CurioTopBarMetrics.height : 54) {
            if embeddedInDetailPane {
                if let embeddedFloatingTop {
                    embeddedFloatingTop()
                } else {
                    Color.clear
                        .frame(height: CurioTopBarMetrics.height)
                        .allowsHitTesting(false)
                }
            } else {
                VStack(spacing: 0) {
                    ZStack {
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

                            CurioGlassCluster(spacing: 8) {
                                let isStep3 = store.isTutorialStepActive(.addThirdDocument) && session.isNewDocument
                                let hasEnteredCost = isStep3 && tutorialDraftHasPositiveCost
                                Button {
                                    commitAndSave()
                                } label: {
                                    CurioMacToolbarIcon("checkmark")
                                        .frame(width: 24, height: 24)
                                }
                                .curioGlassButton(prominent: true, shape: .circle)
                                .curioTutorialTarget(
                                    hasEnteredCost,
                                    step: .addThirdDocument,
                                    id: "macSaveThirdSneakerButton",
                                    shape: .circle,
                                    priority: 52,
                                    insetPadding: 2
                                )
                                .help("Save")
                                .accessibilityLabel("Save")
                                .disabled(isDownloadingAutoFillCover)
                            }
                        }

                        Text(session.isNewDocument ? "New document" : "Edit document")
                            .font(CurioTypography.sheetTitle)
                    }
                    .padding(.horizontal, CurioSpacing.lg)
                    .frame(height: CurioSpacing.sheetHeaderHeight)
                }
            }
        }
        .ignoresSafeArea(.container, edges: embeddedInDetailPane ? .top : [])
        .background {
            if !embeddedInDetailPane {
                CurioColumnBackground()
            }
        }
        .frame(
            minWidth: embeddedInDetailPane ? nil : 428,
            idealWidth: embeddedInDetailPane ? nil : 484,
            maxWidth: embeddedInDetailPane ? nil : 624,
            minHeight: embeddedInDetailPane ? nil : 500,
            idealHeight: embeddedInDetailPane ? nil : 590,
            maxHeight: embeddedInDetailPane ? nil : 760
        )
        .curioMacTutorialModalGuide(
            store: store,
            step: .addThirdDocument,
            title: store.tourCoordinator.activeInterestBlueprint.addItemModalTitle,
            instruction: tutorialDraftHasPositiveCost
                ? "Click ✓ Save in the top-right."
                : "Enter \(store.tourCoordinator.activeInterestBlueprint.formattedSuggestedAmountInt) in \(store.tourCoordinator.activeInterestBlueprint.amountFieldName) (or click Fill).",
            primaryActionTitle: tutorialDraftHasPositiveCost ? nil : "Fill $\(store.tourCoordinator.activeInterestBlueprint.formattedSuggestedAmountInt)",
            onPrimaryAction: tutorialDraftHasPositiveCost ? nil : {
                if let cf = (store.fieldsByCollection[session.collectionID] ?? []).first(where: { $0.kind == .currency || $0.kind == .decimal }) {
                    let bp = store.tourCoordinator.activeInterestBlueprint
                    session.draftDocument.values[cf.id] = cf.kind == .currency ? .currency(bp.interactiveDraftItem.amount) : .decimal(NSDecimalNumber(decimal: bp.interactiveDraftItem.amount).doubleValue)
                    numericDrafts[cf.id] = bp.formattedSuggestedAmountInt
                }
            }
        )
        .onChange(of: store.inlineEditSaveTrigger) { _, _ in
            if embeddedInDetailPane {
                commitAndSave()
            }
        }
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
            do {
                let encKey = (col?.isLocked == true) ? try store.vaultKeyManager.resolveOrCreateActiveKey() : nil
                let data = try Data(contentsOf: url)
                let mediaRef = try store.mediaVault.ingestImageData(
                    data,
                    originalFilename: url.lastPathComponent,
                    encryptionKeyForLockedCollection: encKey
                )
                if fieldID == DocumentRecord.coverBannerEncryptionContextID {
                    session.draftDocument.coverBanner = mediaRef
                } else if let slotIdx,
                   let grpField = (store.fieldsByCollection[session.collectionID] ?? []).first(where: { $0.id == fieldID }) {
                    setGroupSlotValue(field: grpField, slotIndex: slotIdx, value: .media(mediaRef))
                } else {
                    session.draftDocument.values[fieldID] = .media(mediaRef)
                }
            } catch {
                store.showUndoDeleteBanner = false
                store.alertBannerMessage = error.localizedDescription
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
                let capturedSlot = webImageDiscoverySlotIndex
                WebImageDiscoverySheet(
                    store: store,
                    initialQuery: "",
                    initialScope: webImageDiscoveryScope,
                    collectionIsLocked: col?.isLocked == true,
                    onSelectMedia: { mediaRef in
                        if fieldID == DocumentRecord.coverBannerEncryptionContextID {
                            session.draftDocument.coverBanner = mediaRef
                        } else if let capturedSlot,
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

    @ViewBuilder
    private func autoFillToggleEditorCard(for col: CollectionSchema) -> some View {
        let availableCategories = CatalogCategory.allCases.filter {
            $0 != .customREST || col.customCatalogConfig != nil
        }
        let activeCategory = resolvedSelectedAutoFillCategory(for: col) ?? .books

        VStack(alignment: .leading, spacing: 8) {
            CurioFormCard {
                CurioFormToggleRow(
                    "Auto-Fill",
                    isOn: Binding(
                        get: { showInlineAutoFillSearch },
                        set: { enabled in
                            withAnimation(CurioMotion.fluidSpring) {
                                showInlineAutoFillSearch = enabled
                                if !enabled {
                                    autoFillResults = []
                                }
                            }
                        }
                    )
                )

                if showInlineAutoFillSearch {
                    CurioFormDivider()

                    HStack(spacing: 8) {
                        Menu {
                            Section("Catalog Source") {
                                ForEach(availableCategories) { cat in
                                    Button {
                                        autoFillCategoryOverride = cat
                                        let trimmed = autoFillQuery.trimmingCharacters(in: .whitespacesAndNewlines)
                                        if !trimmed.isEmpty {
                                            updateInstantAutoFillPreview(query: trimmed, in: col, categoryOverride: cat)
                                            if !CurioPrivacyPolicy.shared.isOfflineModeEnabled {
                                                executeCatalogLookup(for: col)
                                            }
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
                        .help("Select Auto-Fill Source")

                        TextField(
                            "",
                            text: $autoFillQuery,
                            prompt: Text("Search \(activeCategory.shortName) (instant pack, ISBN, or IMDb ID)…")
                                .foregroundStyle(.secondary.opacity(0.55))
                        )
                        .textFieldStyle(.plain)
                        .font(.system(size: 13.5))
                        .onChange(of: autoFillQuery) { _, newValue in
                            updateInstantAutoFillPreview(query: newValue, in: col)
                        }
                        .onSubmit { performCatalogLookup(for: col) }

                        if isSearchingCatalog {
                            ProgressView().controlSize(.small)
                        } else {
                            Button("Search") { performCatalogLookup(for: col) }
                                .controlSize(.small)
                                .help("Search \(activeCategory.displayName)")
                                .disabled(autoFillQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        }
                    }
                    .frame(maxWidth: .infinity, minHeight: CurioFormMetrics.rowMinHeight)
                    .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                    .padding(.vertical, 8)
                }
            }

            if showInlineAutoFillSearch && !autoFillResults.isEmpty {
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
                                        Text([item.creator, item.year.map(String.init) ?? ""].filter { !$0.isEmpty }.joined(separator: ", "))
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

    private func editorIconActionPill(
        systemName: String,
        tooltip: String,
        accessibilityTitle: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 12, weight: .semibold))
                .frame(width: 15, height: 15, alignment: .center)
        }
        .curioPillButton(compact: true)
        .help(tooltip)
        .accessibilityLabel(accessibilityTitle)
    }

    private func editorFieldImageMenuPill(choices: [(label: String, mediaRef: MediaReference)]) -> some View {
        Menu {
            ForEach(Array(choices.enumerated()), id: \.offset) { _, choice in
                Button {
                    session.draftDocument.coverBanner = choice.mediaRef
                } label: {
                    Label("Use \(choice.label)", systemImage: "photo")
                }
            }
        } label: {
            Image(systemName: "photo.on.rectangle")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Color.primary)
                .frame(width: 15, height: 15, alignment: .center)
                .padding(.horizontal, 11)
                .padding(.vertical, 4.5)
                .background(
                    Capsule(style: .continuous)
                        .fill(colorScheme == .dark ? Color.white.opacity(0.115) : Color.black.opacity(0.062))
                )
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Choose Field Image")
        .accessibilityLabel("Choose Field Image")
    }

    private func imageEditorCard(field: FieldDefinition) -> some View {
        let currentVal = session.draftDocument.values[field.id] ?? .empty
        let colFields = store.fieldsByCollection[session.collectionID] ?? []
        let primaryCoverID = (colFields.first(where: \.isCoverImage) ?? colFields.first(where: { $0.kind == .image }))?.id
        let isCoverLoading = isDownloadingAutoFillCover && field.id == primaryCoverID

        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .center, spacing: 8) {
                CurioSectionHeader(field.name)
                if isCoverLoading {
                    HStack(spacing: 5) {
                        ProgressView()
                            .controlSize(.mini)
                        Text("Fetching cover…")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.secondary)
                    }
                    .padding(.top, 4)
                }
                Spacer()
            }

            CurioFormCard {
                if case .media(let mediaRef) = currentVal {
                    VStack(spacing: 10) {
                        ZStack(alignment: .bottomTrailing) {
                            VaultFittedImagePreview(
                                mediaRef: mediaRef,
                                vault: store.mediaVault,
                                preferOriginal: false,
                                maxWidth: 112,
                                maxHeight: 104,
                                cornerRadius: 9
                            )

                            Button {
                                session.draftDocument.values.removeValue(forKey: field.id)
                            } label: {
                                Image(systemName: "trash")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(.white)
                                    .frame(width: 22, height: 22)
                                    .background(Color.black.opacity(0.68), in: Circle())
                            }
                            .buttonStyle(.plain)
                            .padding(6)
                            .help("Remove")
                            .accessibilityLabel("Remove \(field.name)")
                        }

                        HStack(alignment: .center, spacing: 8) {
                            editorIconActionPill(
                                systemName: "arrow.up.to.line",
                                tooltip: "Upload",
                                accessibilityTitle: "Upload \(field.name)"
                            ) {
                                activeGroupImageSlotIndex = nil
                                activeImagePickerFieldID = field.id
                                showImageImporter = true
                            }

                            if field.configuration.allowWebImageSearch {
                                editorIconActionPill(
                                    systemName: "magnifyingglass",
                                    tooltip: "Search",
                                    accessibilityTitle: "Search \(field.name)"
                                ) {
                                    openEditorWebImageSearch(for: field, scope: nil)
                                }
                            }
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                } else {
                    HStack(alignment: .center, spacing: 8) {
                        editorIconActionPill(
                            systemName: "arrow.up.to.line",
                            tooltip: "Upload",
                            accessibilityTitle: "Upload \(field.name)"
                        ) {
                            activeGroupImageSlotIndex = nil
                            activeImagePickerFieldID = field.id
                            showImageImporter = true
                        }

                        if field.configuration.allowWebImageSearch {
                            editorIconActionPill(
                                systemName: "magnifyingglass",
                                tooltip: "Search",
                                accessibilityTitle: "Search \(field.name)"
                            ) {
                                openEditorWebImageSearch(for: field, scope: nil)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                }
            }
        }
    }

    private func availableFieldImagesForCover(allCollectionFields: [FieldDefinition]) -> [(label: String, mediaRef: MediaReference)] {
        var out: [(label: String, mediaRef: MediaReference)] = []
        var seen = Set<String>()
        for f in allCollectionFields {
            if f.kind == .image, case .media(let ref) = session.draftDocument.values[f.id], seen.insert(ref.sha256).inserted {
                out.append((f.name, ref))
            } else if f.kind == .group, (f.configuration.groupItemKind ?? .text) == .image,
                      case .group(let items) = session.draftDocument.values[f.id] {
                for (idx, item) in items.enumerated() {
                    if case .media(let ref) = item, seen.insert(ref.sha256).inserted {
                        out.append(("\(f.name) #\(idx + 1)", ref))
                    }
                }
            }
        }
        return out
    }

    private func triggerEditorCoverSearch() {
        if CurioPrivacyPolicy.shared.isOfflineModeEnabled {
            pendingWebImageFieldID = DocumentRecord.coverBannerEncryptionContextID
            pendingWebImageSlotIndex = nil
            pendingWebImageScope = .photosAndCovers
            showWebImageOfflinePrompt = true
        } else {
            webImageDiscoverySlotIndex = nil
            webImageDiscoveryScope = .photosAndCovers
            webImageDiscoveryFieldID = DocumentRecord.coverBannerEncryptionContextID
        }
    }

    private func documentCoverEditorCard(allCollectionFields: [FieldDefinition]) -> some View {
        let fieldImages = availableFieldImagesForCover(allCollectionFields: allCollectionFields)

        return CurioFormCard {
            CurioFormToggleRow(
                "Document Cover",
                isOn: Binding(
                    get: { isDocumentCoverEnabled },
                    set: { enabled in
                        withAnimation(CurioMotion.fluidSpring) {
                            isDocumentCoverEnabled = enabled
                            if !enabled {
                                session.draftDocument.coverBanner = nil
                            }
                        }
                    }
                )
            )

            if isDocumentCoverEnabled {
                CurioFormDivider()

                HStack(alignment: .center, spacing: 12) {
                    if let coverRef = session.draftDocument.coverBanner {
                        VaultFittedImagePreview(
                            mediaRef: coverRef,
                            vault: store.mediaVault,
                            preferOriginal: false,
                            maxWidth: 132,
                            maxHeight: 76,
                            cornerRadius: 8
                        )
                    }

                    HStack(alignment: .center, spacing: 8) {
                        editorIconActionPill(
                            systemName: "arrow.up.to.line",
                            tooltip: "Upload",
                            accessibilityTitle: "Upload Cover"
                        ) {
                            activeGroupImageSlotIndex = nil
                            activeImagePickerFieldID = DocumentRecord.coverBannerEncryptionContextID
                            showImageImporter = true
                        }

                        editorIconActionPill(
                            systemName: "magnifyingglass",
                            tooltip: "Search",
                            accessibilityTitle: "Search Cover"
                        ) {
                            triggerEditorCoverSearch()
                        }

                        if fieldImages.count == 1, let only = fieldImages.first {
                            editorIconActionPill(
                                systemName: "photo",
                                tooltip: "Use \(only.label)",
                                accessibilityTitle: "Use \(only.label)"
                            ) {
                                session.draftDocument.coverBanner = only.mediaRef
                            }
                        } else if fieldImages.count > 1 {
                            editorFieldImageMenuPill(choices: fieldImages)
                        }

                        if session.draftDocument.coverBanner != nil {
                            editorIconActionPill(
                                systemName: "trash",
                                tooltip: "Remove",
                                accessibilityTitle: "Remove Cover"
                            ) {
                                session.draftDocument.coverBanner = nil
                            }
                        }
                    }

                    Spacer(minLength: 0)
                }
                .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                .padding(.vertical, 10)
            }
        }
        .onChange(of: session.draftDocument.coverBanner) { _, newCover in
            if newCover != nil && !isDocumentCoverEnabled {
                isDocumentCoverEnabled = true
            }
        }
    }

    // MARK: Apple HIG Grouped Form Rows (Persistent Leading Label + Aligned Trailing/Value Controls)

    private var tutorialDraftHasPositiveCost: Bool {
        let fields = store.fieldsByCollection[session.collectionID] ?? []
        guard let costField = fields.first(where: { $0.kind == .currency || $0.kind == .decimal }) else { return false }
        if let n = session.draftDocument.values[costField.id]?.numericValue, n > 0 {
            return true
        }
        return false
    }

    private func defaultPrompt(for field: FieldDefinition) -> String {
        switch field.kind {
        case .url:
            return "https://example.com"
        case .email:
            return "name@example.com"
        case .phone:
            return "+1 (555) 010-0199"
        case .integer:
            return "0"
        case .decimal:
            return "0.0"
        case .currency:
            return "0.00"
        case .timeInterval:
            return "1h 30m or 90m"
        default:
            if field.isPrimaryTitle || field.isRequired {
                return "Required"
            }
            return ""
        }
    }

    @ViewBuilder
    private func editableFieldRow(field: FieldDefinition) -> some View {
        let currentVal = session.draftDocument.values[field.id] ?? .empty
        let requiredFlag = field.isPrimaryTitle || field.isRequired

        switch field.kind {
        case .text, .url, .email, .phone:
            CurioFormLabeledTextFieldRow(
                field.name,
                text: Binding(
                    get: { currentVal.stringValue },
                    set: { session.draftDocument.values[field.id] = $0.isEmpty ? .empty : .text($0) }
                ),
                prompt: defaultPrompt(for: field),
                isRequired: requiredFlag
            )

        case .multilineText:
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 3) {
                    Text(field.name)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.primary)
                    if requiredFlag {
                        Text("*")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(Color.accentColor)
                            .accessibilityHidden(true)
                    }
                }
                TextField(
                    "",
                    text: Binding(
                        get: { currentVal.stringValue },
                        set: { session.draftDocument.values[field.id] = $0.isEmpty ? .empty : .text($0) }
                    ),
                    prompt: Text("Enter \(field.name.lowercased())…").foregroundStyle(.secondary.opacity(0.50)),
                    axis: .vertical
                )
                .lineLimit(3...7)
                .textFieldStyle(.plain)
                .font(.system(size: 13.5))
                .accessibilityLabel(field.name)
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

        case .barcode:
            MacBarcodeFieldEditorCard(
                title: field.name,
                configuredSymbology: field.configuration.barcodeSymbology,
                rawText: Binding(
                    get: { currentVal.stringValue },
                    set: { session.draftDocument.values[field.id] = $0.isEmpty ? .empty : .text($0) }
                ),
                onOpenStudio: {
                    let docTitle = session.draftDocument.primaryTitle(
                        fields: store.fieldsByCollection[session.collectionID] ?? []
                    )
                    store.openBarcodeStudio(
                        tab: currentVal.stringValue.isEmpty ? .scan : .generate,
                        title: docTitle == "Untitled" ? "" : docTitle,
                        payload: currentVal.stringValue,
                        symbology: field.configuration.barcodeSymbology,
                        targetLabel: field.name
                    ) { nextCode, _ in
                        session.draftDocument.values[field.id] = nextCode.isEmpty ? .empty : .text(nextCode)
                    }
                }
            )
            .padding(.leading, CurioFormMetrics.rowLeadingPadding)
            .padding(.trailing, CurioFormMetrics.rowTrailingPadding)
            .padding(.vertical, 10)

        case .address:
            CurioAddressEditorCardView(
                title: field.name,
                fieldDefaultMapDisplay: field.configuration.documentMapDisplay,
                value: Binding(
                    get: { session.draftDocument.values[field.id] ?? .empty },
                    set: { session.draftDocument.values[field.id] = $0.isEmpty ? .empty : $0 }
                )
            )
            .padding(.leading, CurioFormMetrics.rowLeadingPadding)
            .padding(.trailing, CurioFormMetrics.rowTrailingPadding)
            .padding(.vertical, 10)

        case .integer:
            let rawText: String = {
                if let raw = numericDrafts[field.id] { return raw }
                if case .integer(let i) = currentVal { return String(i) }
                return ""
            }()
            let trimmedInt = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
            let intWarning = (!trimmedInt.isEmpty && Int64(trimmedInt) == nil)
                ? "Enter a whole number"
                : nil

            CurioFormLabeledTextFieldRow(
                field.name,
                text: Binding(
                    get: { rawText },
                    set: { str in
                        numericDrafts[field.id] = str
                        let t = str.trimmingCharacters(in: .whitespacesAndNewlines)
                        if let i = Int64(t) {
                            session.draftDocument.values[field.id] = .integer(i)
                        } else if t.isEmpty {
                            session.draftDocument.values.removeValue(forKey: field.id)
                        }
                    }
                ),
                prompt: "0",
                isRequired: requiredFlag,
                trailingAligned: true,
                validationWarning: intWarning
            )

        case .decimal, .currency, .timeInterval:
            let rawNumText: String = {
                if let raw = numericDrafts[field.id] { return raw }
                if field.kind == .timeInterval, case .timeInterval(let sec) = currentVal {
                    return FieldValue.timeInterval(sec).stringValue
                }
                if let n = currentVal.numericValue, n.isFinite {
                    return (n.truncatingRemainder(dividingBy: 1) == 0 && abs(n) < 1e15)
                        ? String(FieldValue.clampedInt64(n))
                        : String(n)
                }
                return ""
            }()
            let trimmedNum = rawNumText.trimmingCharacters(in: .whitespacesAndNewlines)
            let numWarning: String? = {
                guard !trimmedNum.isEmpty else { return nil }
                if field.kind == .timeInterval {
                    return FieldValue.parseDurationSeconds(trimmedNum) == nil ? "Use formats like 1h 30m, 45m, or 90" : nil
                }
                guard let norm = FieldValue.parseFlexibleNumberString(trimmedNum), Double(norm) != nil else {
                    return "Enter a valid number"
                }
                return nil
            }()

            CurioFormLabeledTextFieldRow(
                field.name,
                text: Binding(
                    get: { rawNumText },
                    set: { str in
                        numericDrafts[field.id] = str
                        let trimmed = str.trimmingCharacters(in: .whitespacesAndNewlines)
                        if trimmed.isEmpty {
                            session.draftDocument.values.removeValue(forKey: field.id)
                        } else if field.kind == .timeInterval, let sec = FieldValue.parseDurationSeconds(trimmed) {
                            session.draftDocument.values[field.id] = .timeInterval(sec)
                        } else if field.kind == .currency,
                                  let norm = FieldValue.parseFlexibleNumberString(trimmed),
                                  let dec = Decimal(string: norm, locale: Locale(identifier: "en_US_POSIX")) {
                            session.draftDocument.values[field.id] = .currency(dec)
                        } else if let norm = FieldValue.parseFlexibleNumberString(trimmed),
                                  let d = Double(norm) {
                            session.draftDocument.values[field.id] = .decimal(d)
                        }
                    }
                ),
                prompt: defaultPrompt(for: field),
                isRequired: requiredFlag,
                trailingAligned: true,
                suffixCaption: field.kind == .currency ? (field.configuration.currencyCode ?? "USD") : nil,
                validationWarning: numWarning
            )
            .curioTutorialTarget(
                field.kind == .currency && store.isTutorialStepActive(.addThirdDocument) && session.isNewDocument && !tutorialDraftHasPositiveCost,
                step: .addThirdDocument,
                id: "macCostInputRow",
                shape: .roundedRect(10),
                priority: 48,
                insetPadding: -1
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
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(field.name)
                .accessibilityValue("\(stars) of 5 stars")
                .accessibilityAdjustableAction { direction in
                    switch direction {
                    case .increment:
                        let next = min(5, stars + 1)
                        session.draftDocument.values[field.id] = .integer(Int64(next))
                    case .decrement:
                        let next = max(0, stars - 1)
                        session.draftDocument.values[field.id] = next == 0 ? .empty : .integer(Int64(next))
                    @unknown default:
                        break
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
                        Picker(
                            field.name,
                            selection: Binding<String>(
                                get: { selected },
                                set: { chosen in
                                    if chosen.isEmpty {
                                        session.draftDocument.values.removeValue(forKey: field.id)
                                    } else {
                                        session.draftDocument.values[field.id] = .select(chosen)
                                    }
                                }
                            )
                        ) {
                            Text("None").tag("")
                            Divider()
                            ForEach(options) { opt in
                                Text(opt.name).tag(opt.name)
                            }
                        }
                        .pickerStyle(.inline)
                        .labelsHidden()

                        Divider()
                        Button("New Option…") {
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
                            Image(systemName: "chevron.forward")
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
                            prompt: Text("New option name…").foregroundStyle(.secondary.opacity(0.55))
                        )
                        .textFieldStyle(.plain)
                        .font(.system(size: 12.5))
                        .onSubmit {
                            addQuickOptionAndSelect(for: field, selectAsMulti: false)
                        }
                        let trimmedQuickOpt = (quickOptionDrafts[field.id] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                        Button {
                            addQuickOptionAndSelect(for: field, selectAsMulti: false)
                        } label: {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 15.5))
                                .foregroundStyle(trimmedQuickOpt.isEmpty ? Color.secondary.opacity(0.4) : Color.accentColor)
                        }
                        .buttonStyle(.plain)
                        .disabled(trimmedQuickOpt.isEmpty)
                        .help("Add Option")
                        .accessibilityLabel("Add Option")

                        Button {
                            showingQuickOptionFieldID = nil
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 15.5))
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                        .help("Cancel")
                        .accessibilityLabel("Cancel")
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
                        Label("Add Option", systemImage: "plus")
                            .font(.system(size: 12, weight: .medium))
                            .allowsHitTesting(false)
                        .foregroundStyle(Color.accentColor)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.accentColor.opacity(0.08), in: Capsule())
                        .contentShape(Capsule())
                    }
                    .buttonStyle(CurioToolbarPressButtonStyle(reduceMotion: reduceMotion))
                    .contentShape(Capsule())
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
                        let trimmedQuickTag = (quickOptionDrafts[field.id] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                        Button {
                            addQuickOptionAndSelect(for: field, selectAsMulti: true)
                        } label: {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 15.5))
                                .foregroundStyle(trimmedQuickTag.isEmpty ? Color.secondary.opacity(0.4) : Color.accentColor)
                        }
                        .buttonStyle(.plain)
                        .disabled(trimmedQuickTag.isEmpty)
                        .help("Add Option")
                        .accessibilityLabel("Add Option")

                        Button {
                            showingQuickOptionFieldID = nil
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 15.5))
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                        .help("Cancel")
                        .accessibilityLabel("Cancel")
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
            CurioFormLabeledSecureFieldRow(
                field.name,
                text: Binding<String>(
                    get: { secretDrafts[field.id] ?? "" },
                    set: { secretDrafts[field.id] = $0 }
                ),
                isRevealed: Binding<Bool>(
                    get: { revealedSecretDraftFieldIDs.contains(field.id) },
                    set: { show in
                        if show {
                            revealedSecretDraftFieldIDs.insert(field.id)
                        } else {
                            revealedSecretDraftFieldIDs.remove(field.id)
                        }
                    }
                ),
                prompt: currentVal.isEmpty ? "Enter secret…" : "•••••••• (enter to replace)",
                isRequired: requiredFlag
            )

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
                                    .foregroundStyle(Color.curioAccessibleForeground(hex: targetCol.accentHex, colorScheme: colorScheme))
                            }
                            Text(selectedDoc?.primaryTitle(fields: targetFields) ?? "Choose \(targetCol?.name ?? "Document")…")
                                .font(.system(size: 13, weight: selectedDoc != nil ? .medium : .regular))
                                .foregroundStyle(selectedDoc != nil ? Color.primary : Color.accentColor)
                                .lineLimit(1)
                            Image(systemName: "chevron.up.chevron.down")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(.tertiary)
                        }
                        .allowsHitTesting(false)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4.5)
                        .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                        .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                    }
                    .buttonStyle(CurioToolbarPressButtonStyle(reduceMotion: reduceMotion))
                    .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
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
                        .allowsHitTesting(false)
                        .foregroundStyle(Color.accentColor)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.accentColor.opacity(0.08), in: Capsule())
                        .contentShape(Capsule())
                    }
                    .buttonStyle(CurioToolbarPressButtonStyle(reduceMotion: reduceMotion))
                    .contentShape(Capsule())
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
                                        .foregroundStyle(Color.curioAccessibleForeground(hex: targetCol.accentHex, colorScheme: colorScheme))
                                }
                                Text(doc.primaryTitle(fields: targetFields))
                                    .font(CurioTypography.secondaryMetaMedium)
                                    .lineLimit(1)
                                Spacer()
                                Text(doc.shortID)
                                    .font(CurioTypography.codeCaption)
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

    private func resolvedSelectedAutoFillCategory(for col: CollectionSchema) -> CatalogCategory? {
        if let override = autoFillCategoryOverride {
            return override
        }
        if col.catalogCategory == .customREST && col.customCatalogConfig == nil {
            return .books
        }
        return col.catalogCategory
    }

    private func updateInstantAutoFillPreview(
        query rawText: String,
        in col: CollectionSchema,
        categoryOverride: CatalogCategory? = nil
    ) {
        let trimmed = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 2,
              let activeCategory = categoryOverride ?? resolvedSelectedAutoFillCategory(for: col) else {
            if trimmed.isEmpty {
                autoFillResults = []
            }
            return
        }
        autoFillResults = store.coreStore.searchInstantCatalog(
            query: trimmed,
            category: activeCategory,
            limit: 12
        )
    }

    private func performCatalogLookup(for col: CollectionSchema) {
        let q = autoFillQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty, let activeCategory = resolvedSelectedAutoFillCategory(for: col) else { return }
        let instantMatches = store.coreStore.searchInstantCatalog(query: q, category: activeCategory, limit: 12)
        if !instantMatches.isEmpty {
            autoFillResults = instantMatches
        }
        if CurioPrivacyPolicy.shared.isOfflineModeEnabled {
            showLocalAutoFillConsent = true
            return
        }
        executeCatalogLookup(for: col)
    }

    private func executeCatalogLookup(for col: CollectionSchema) {
        let q = autoFillQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty, let activeCategory = resolvedSelectedAutoFillCategory(for: col) else { return }
        let instantMatches = store.coreStore.searchInstantCatalog(query: q, category: activeCategory, limit: 12)
        if !instantMatches.isEmpty && autoFillResults.isEmpty {
            autoFillResults = instantMatches
        }
        isSearchingCatalog = true
        Task {
            do {
                let items = try await store.coreStore.searchHybridCatalog(
                    query: q,
                    category: activeCategory,
                    customConfig: col.customCatalogConfig
                )
                autoFillResults = items
            } catch {
                store.alertBannerMessage = error.localizedDescription
                if instantMatches.isEmpty {
                    autoFillResults = []
                }
            }
            isSearchingCatalog = false
        }
    }

    private func applyAutoFillResult(_ item: CatalogSearchItem, in col: CollectionSchema) {
        var fields = store.fieldsByCollection[col.id] ?? []
        let activeCategory = resolvedSelectedAutoFillCategory(for: col) ?? col.catalogCategory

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
        do {
            // Encrypt any newly typed scalar secret drafts with AES-256-GCM + HKDF v2 AAD (never silently drop on failure)
            for (fieldID, plain) in secretDrafts where !plain.isEmpty {
                let env = try store.cipher.encrypt(
                    plaintext: plain,
                    collectionID: session.collectionID,
                    fieldID: fieldID,
                    docID: session.draftDocument.id
                )
                session.draftDocument.values[fieldID] = .secret(env)
            }

            // Encrypt any newly typed group-slot secret drafts & normalize group values
            let colFields = store.fieldsByCollection[session.collectionID] ?? []
            for grpField in colFields where grpField.kind == .group {
                var items = grpField.normalizedGroupItems(from: session.draftDocument.values[grpField.id])
                if (grpField.configuration.groupItemKind ?? .text) == .secret {
                    for idx in items.indices {
                        let key = "\(grpField.id.uuidString):\(idx)"
                        if let plain = groupSecretDrafts[key], !plain.isEmpty {
                            let env = try store.cipher.encrypt(
                                plaintext: plain,
                                collectionID: session.collectionID,
                                fieldID: grpField.id,
                                docID: session.draftDocument.id
                            )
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
        } catch {
            store.alertBannerMessage = error.localizedDescription
            return
        }

        if store.commitDocumentEditorSession(session, clearSessionImmediately: !embeddedInDetailPane) {
            if embeddedInDetailPane {
                CurioMotion.performStateChange(reduceMotion: reduceMotion) {
                    store.inlineDocumentEditSession = nil
                }
            } else {
                dismiss()
            }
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
                    ForEach(groupSlotRows(for: field, items: items)) { row in
                        let slotIndex = row.index
                        let slotValue = row.value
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

        case .address:
            CurioAddressEditorCardView(
                title: itemLabel,
                fieldDefaultMapDisplay: field.configuration.documentMapDisplay,
                value: Binding(
                    get: { slotValue },
                    set: { setGroupSlotValue(field: field, slotIndex: slotIndex, value: $0.isEmpty ? .empty : $0) }
                ),
                isCompactGroupItem: true
            )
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
                            if let n = slotValue.numericValue, n.isFinite {
                                return (n.truncatingRemainder(dividingBy: 1) == 0 && abs(n) < 1e15)
                                    ? String(FieldValue.clampedInt64(n))
                                    : String(n)
                            }
                            return ""
                        },
                        set: { str in
                            groupNumericDrafts[numKey] = str
                            let trimmed = str.trimmingCharacters(in: .whitespacesAndNewlines)
                            if trimmed.isEmpty {
                                setGroupSlotValue(field: field, slotIndex: slotIndex, value: .empty)
                            } else if itemKind == .timeInterval, let sec = FieldValue.parseDurationSeconds(trimmed) {
                                setGroupSlotValue(field: field, slotIndex: slotIndex, value: .timeInterval(sec))
                            } else if itemKind == .currency,
                                      let norm = FieldValue.parseFlexibleNumberString(trimmed),
                                      let dec = Decimal(string: norm, locale: Locale(identifier: "en_US_POSIX")) {
                                setGroupSlotValue(field: field, slotIndex: slotIndex, value: .currency(dec))
                            } else if let norm = FieldValue.parseFlexibleNumberString(trimmed),
                                      let d = Double(norm) {
                                setGroupSlotValue(field: field, slotIndex: slotIndex, value: .decimal(d))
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
                    Picker(
                        itemLabel,
                        selection: Binding<String>(
                            get: { selected },
                            set: { chosen in
                                setGroupSlotValue(
                                    field: field,
                                    slotIndex: slotIndex,
                                    value: chosen.isEmpty ? .empty : .select(chosen)
                                )
                            }
                        )
                    ) {
                        Text("None").tag("")
                        Divider()
                        ForEach(options) { opt in
                            Text(opt.name).tag(opt.name)
                        }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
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
            HStack(alignment: .center, spacing: 8) {
                if case .media(let mediaRef) = slotValue {
                    VaultFittedImagePreview(
                        mediaRef: mediaRef,
                        vault: store.mediaVault,
                        preferOriginal: false,
                        maxWidth: 52,
                        maxHeight: 56,
                        cornerRadius: 7
                    )
                }

                editorIconActionPill(
                    systemName: "arrow.up.to.line",
                    tooltip: "Upload",
                    accessibilityTitle: "Upload \(itemLabel)"
                ) {
                    activeImagePickerFieldID = field.id
                    activeGroupImageSlotIndex = slotIndex
                    showImageImporter = true
                }

                if field.configuration.allowWebImageSearch {
                    editorIconActionPill(
                        systemName: "magnifyingglass",
                        tooltip: "Search",
                        accessibilityTitle: "Search \(itemLabel)"
                    ) {
                        openEditorWebImageSearch(for: field, slotIndex: slotIndex, scope: nil)
                    }
                }

                if case .media = slotValue {
                    editorIconActionPill(
                        systemName: "trash",
                        tooltip: "Remove",
                        accessibilityTitle: "Remove \(itemLabel)"
                    ) {
                        setGroupSlotValue(field: field, slotIndex: slotIndex, value: .empty)
                    }
                }

                Spacer()
            }

        case .secret:
            let secretKey = "\(field.id.uuidString):\(slotIndex)"
            let isRevealed = revealedGroupSecretDraftKeys.contains(secretKey)
            let secretBinding = Binding<String>(
                get: { groupSecretDrafts[secretKey] ?? "" },
                set: { groupSecretDrafts[secretKey] = $0 }
            )
            let promptText = Text(slotValue.isEmpty ? "Enter secret…" : "•••••••• (enter to replace)")
                .foregroundStyle(.secondary.opacity(0.55))

            HStack(spacing: 8) {
                if isRevealed {
                    TextField("", text: secretBinding, prompt: promptText)
                        .textFieldStyle(.plain)
                        .font(.system(size: 13.5, design: .monospaced))
                        .frame(maxWidth: .infinity)
                } else {
                    SecureField("", text: secretBinding, prompt: promptText)
                        .textFieldStyle(.plain)
                        .font(.system(size: 13.5))
                        .frame(maxWidth: .infinity)
                }

                Button {
                    withAnimation(CurioSymbolMicroMotion.revealSpring) {
                        if isRevealed {
                            _ = revealedGroupSecretDraftKeys.remove(secretKey)
                        } else {
                            _ = revealedGroupSecretDraftKeys.insert(secretKey)
                        }
                    }
                } label: {
                    Image(systemName: isRevealed ? "eye.slash" : "eye")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)
                        .curioEyeRevealTransition()
                        .frame(width: 22, height: 22)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(isRevealed ? "Hide" : "Reveal")
                .accessibilityLabel(isRevealed ? "Hide" : "Reveal")
            }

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
                    .allowsHitTesting(false)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                    .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                }
                .buttonStyle(CurioToolbarPressButtonStyle(reduceMotion: reduceMotion))
                .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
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

    private static func fallbackSlotUUID(fieldID: UUID, index: Int) -> UUID {
        var bytes = fieldID.uuid
        let idx = UInt32(clamping: index &+ 1)
        bytes.12 ^= UInt8((idx >> 24) & 0xFF)
        bytes.13 ^= UInt8((idx >> 16) & 0xFF)
        bytes.14 ^= UInt8((idx >> 8) & 0xFF)
        bytes.15 ^= UInt8(idx & 0xFF)
        return UUID(uuid: bytes)
    }

    private func groupSlotRows(for field: FieldDefinition, items: [FieldValue]) -> [GroupSlotRow] {
        let existing = groupSlotIDs[field.id] ?? []
        return items.enumerated().map { idx, val in
            let rowID = idx < existing.count ? existing[idx] : Self.fallbackSlotUUID(fieldID: field.id, index: idx)
            return GroupSlotRow(id: rowID, index: idx, value: val)
        }
    }

    private func materializedSlotIDs(for field: FieldDefinition, count: Int) -> [UUID] {
        let existing = groupSlotIDs[field.id] ?? []
        return (0..<count).map { idx in
            idx < existing.count ? existing[idx] : Self.fallbackSlotUUID(fieldID: field.id, index: idx)
        }
    }

    private func appendDynamicGroupSlot(for field: FieldDefinition) {
        CurioMotion.performStateChange(reduceMotion: reduceMotion) {
            var items = field.normalizedGroupItems(from: session.draftDocument.values[field.id])
            var ids = materializedSlotIDs(for: field, count: items.count)
            let seed: FieldValue = (field.configuration.groupItemKind == .checkbox) ? .boolean(false) : .empty
            items.append(seed)
            ids.append(UUID())
            groupSlotIDs[field.id] = ids
            session.draftDocument.values[field.id] = .group(items)
        }
    }

    private func removeDynamicGroupSlot(field: FieldDefinition, at index: Int) {
        CurioMotion.performStateChange(reduceMotion: reduceMotion) {
            var items = field.normalizedGroupItems(from: session.draftDocument.values[field.id])
            guard items.indices.contains(index) else { return }
            let oldCount = items.count
            var ids = materializedSlotIDs(for: field, count: oldCount)
            items.remove(at: index)
            ids.remove(at: index)
            groupSlotIDs[field.id] = ids.isEmpty ? nil : ids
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
    }

    private func moveDynamicGroupSlot(field: FieldDefinition, from index: Int, delta: Int) {
        CurioMotion.performStateChange(reduceMotion: reduceMotion) {
            var items = field.normalizedGroupItems(from: session.draftDocument.values[field.id])
            let target = index + delta
            guard items.indices.contains(index), items.indices.contains(target) else { return }
            var ids = materializedSlotIDs(for: field, count: items.count)
            items.swapAt(index, target)
            ids.swapAt(index, target)
            groupSlotIDs[field.id] = ids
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
}

/// Searchable & quick-create popover for linking `Document` (single) or `Documents` (multiple) records.
