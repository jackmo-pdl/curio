import AppKit
import CurioCore
import SwiftUI

// MARK: - Inline Preview Stage Model for macOS Live Walkthrough

public enum MacTutorialInlineStage: Equatable {
    case newCollection
    case fieldsDesigner
    case barcodeStudio(payload: String)
    case webClipsOfflinePreview
    case settings
}

// MARK: - macOS External Link & Support Email Helpers

@MainActor
enum CurioMacHelpActions {
    static func openExternalURL(_ url: URL) {
        NSWorkspace.shared.open(url)
    }

    static func openSupportEmail(store: WorkspaceStore) {
        let mailto = CurioHelpResources.supportMailtoURL()
        if !NSWorkspace.shared.open(mailto) {
            copySupportEmail(store: store)
        }
    }

    static func copySupportEmail(store: WorkspaceStore) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(CurioHelpResources.supportEmail, forType: .string)
        store.showUndoDeleteBanner = false
        store.alertBannerMessage = "Copied \(CurioHelpResources.supportEmail) to clipboard."
    }
}

// MARK: - macOS Live Guided Walkthrough Navigation Engine (`WorkspaceStore`)

extension WorkspaceStore {
    public var activeTutorialDestination: CurioTutorialDestination? {
        guard isOnboardingTutorialActive, !isAppLocked else { return nil }
        let steps = CurioTutorialStep.allSteps
        guard !steps.isEmpty else { return nil }
        let idx = min(max(0, onboardingTutorialStepIndex), steps.count - 1)
        return steps[idx].destination
    }

    public func presentInitialOnboardingTutorialIfNeeded() {
        guard !didEvaluateInitialOnboardingTutorial else { return }
        guard !isAppLocked else { return }
        didEvaluateInitialOnboardingTutorial = true
        if CurioOnboardingState.shouldAutoPresentOnLaunch(isDefaultStorageRoot: isDefaultAppStorageRoot) {
            openOnboardingTutorial()
        }
    }

    public func openOnboardingTutorial() {
        CurioFocusHelper.resignActiveTextInput()
        if hasActiveModalSheet {
            showNewCollectionSheet = false
            editingCollection = nil
            showSidebarCustomizeSheet = false
            showSchemaDesignerSheet = false
            showListsManagerSheet = false
            showSummaryConfigSheet = false
            showChartsSheet = false
            showNewViewSheet = false
            documentEditorSession = nil
            showCommandPaletteSheet = false
            showAppSettingsSheet = false
            showProPaywallSheet = false
            showOfflineAutoFillConsentSheet = false
            showVaultPassphraseUnlockSheet = false
            showEncryptedRestorePromptSheet = false
            showQuickRecipesSheet = false
            webImageSearchRequest = nil
            showNotebookEditorSheet = false
            barcodeStudioRequest = nil
        }
        pendingFirstTimeDecryptionKey = nil

        // Pre-warm Quick Notes once upfront so Step 6 performs zero mid-step SQLite writes.
        _ = try? coreStore.ensureQuickNotesInitialized(scheduleSync: false)

        if !isOnboardingTutorialActive {
            preTutorialInlineModes = inlineModeByCollectionID
            preTutorialInlineGalleryIDs = inlineGalleryCollectionIDs
            preTutorialCollectionID = selectedCollectionID
        }

        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        withAnimation(reduceMotion ? .easeOut(duration: 0.16) : .easeOut(duration: 0.26)) {
            isOnboardingTutorialActive = true
            setOnboardingTutorialStep(0)
        }
    }

    public func setOnboardingTutorialStep(_ index: Int) {
        guard !isApplyingTutorialStepTransition else { return }
        let steps = CurioTutorialStep.allSteps
        guard !steps.isEmpty else { return }
        isApplyingTutorialStepTransition = true
        defer { isApplyingTutorialStepTransition = false }

        CurioFocusHelper.resignActiveTextInput()
        let clamped = min(max(0, index), steps.count - 1)
        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion

        withAnimation(reduceMotion ? .easeInOut(duration: 0.16) : .spring(duration: 0.38, bounce: 0.0)) {
            onboardingTutorialStepIndex = clamped
            applyOnboardingTutorialDestination(steps[clamped].destination)
        }
    }

    public func finishOnboardingTutorial() {
        CurioFocusHelper.resignActiveTextInput()
        CurioOnboardingState.markTutorialCompleted()

        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        withAnimation(reduceMotion ? .easeOut(duration: 0.14) : .easeOut(duration: 0.20)) {
            restorePreTutorialInlineModes()
            let returnColID = preTutorialCollectionID
            preTutorialInlineModes = nil
            preTutorialInlineGalleryIDs = nil
            preTutorialCollectionID = nil
            activeTutorialInlineStage = nil
            isOnboardingTutorialActive = false

            showingFavoritesOnly = false
            if let colID = returnColID,
               let col = collections.first(where: { $0.id == colID }),
               isCollectionUnlocked(col),
               !(col.containerKind == .webClips && CurioPrivacyPolicy.shared.isOfflineModeEnabled) {
                selectCollection(colID, selectingDocumentID: nil, recordHistory: false)
            } else if let fallback = preferredTutorialCollection() {
                selectCollection(fallback.id, selectingDocumentID: nil, recordHistory: false)
            }
        }
    }

    private func restorePreTutorialInlineModes() {
        guard let savedModes = preTutorialInlineModes,
              let savedGallery = preTutorialInlineGalleryIDs else { return }
        isSyncingInlineModes = true
        inlineModeByCollectionID = savedModes
        inlineGalleryCollectionIDs = savedGallery
        isSyncingInlineModes = false
    }

    private func preferredTutorialCollection() -> CollectionSchema? {
        let unlockedStandard = collections.filter {
            $0.containerKind == .collection && isCollectionUnlocked($0)
        }
        if let withDocs = unlockedStandard.first(where: { !coreStore.documents(in: $0.id).isEmpty }) {
            return withDocs
        }
        if let anyStandard = unlockedStandard.first {
            return anyStandard
        }
        return collections.first {
            isCollectionUnlocked($0)
                && !($0.containerKind == .webClips && CurioPrivacyPolicy.shared.isOfflineModeEnabled)
        }
    }

    private func sampleBarcodeDeepLinkPayload() -> String {
        if let col = preferredTutorialCollection(),
           let doc = coreStore.documents(in: col.id).first {
            return "curio://open?id=\(doc.shortID)"
        }
        return "https://curiodb.app"
    }

    private func applyOnboardingTutorialDestination(_ destination: CurioTutorialDestination) {
        inlineDocumentEditSession = nil
        isSidebarVisible = true
        searchQuery = ""
        activeQuickSearchToken = nil

        switch destination {
        case .newCollectionPreview:
            newCollectionDefaultParentID = nil
            if let col = preferredTutorialCollection(), selectedCollectionID != col.id {
                selectCollection(col.id, selectingDocumentID: nil, recordHistory: false)
            }
            activeTutorialInlineStage = .newCollection

        case .fieldsDesignerPreview:
            if let col = preferredTutorialCollection(), selectedCollectionID != col.id {
                selectCollection(col.id, selectingDocumentID: nil, recordHistory: false)
            }
            activeTutorialInlineStage = .fieldsDesigner

        case .documentAndFields:
            activeTutorialInlineStage = nil
            if let col = preferredTutorialCollection() {
                setInlineWorkspaceMode(.list, for: col.id)
                let firstDocID = coreStore.documents(in: col.id).first?.id
                selectCollection(col.id, selectingDocumentID: firstDocID, recordHistory: false)
                if firstDocID != nil {
                    isInspectorVisible = true
                }
            }

        case .viewsAndCharts:
            activeTutorialInlineStage = nil
            if let col = preferredTutorialCollection() {
                selectCollection(col.id, selectingDocumentID: nil, recordHistory: false)
                closeActiveDocument()
                setInlineWorkspaceMode(col.containerKind == .collection ? .table : .gallery, for: col.id)
            }

        case .barcodeStudioPreview:
            activeTutorialInlineStage = .barcodeStudio(payload: sampleBarcodeDeepLinkPayload())

        case .notesPreview:
            activeTutorialInlineStage = nil
            if let qn = quickNotesCollection ?? (try? coreStore.ensureQuickNotesInitialized(scheduleSync: false)) {
                setInlineWorkspaceMode(.list, for: qn.id)
                let firstNoteID = documents(in: qn.id).first?.id
                selectCollection(qn.id, selectingDocumentID: firstNoteID, recordHistory: false)
                if firstNoteID != nil {
                    isInspectorVisible = true
                }
            }

        case .webClipsPreview:
            if !CurioPrivacyPolicy.shared.isOfflineModeEnabled,
               let wc = webClipsCollection ?? (try? coreStore.ensureWebClipsCollection(scheduleSync: false)) {
                activeTutorialInlineStage = nil
                let firstClipID = documents(in: wc.id).first?.id
                selectCollection(wc.id, selectingDocumentID: firstClipID, recordHistory: false)
                if firstClipID != nil {
                    isInspectorVisible = true
                }
            } else {
                activeTutorialInlineStage = .webClipsOfflinePreview
            }

        case .settingsAndSync:
            settingsInitialSubpage = nil
            activeTutorialInlineStage = .settings
        }
    }
}

// MARK: - Lightweight, Zero-Lag Non-Interactive Stage Host for Live Previews (`MainWorkspaceView`)

public struct MacTutorialInlineStageHostView: View {
    @Bindable var store: WorkspaceStore
    public let stage: MacTutorialInlineStage
    public let availableWidth: CGFloat

    @Environment(\.colorScheme) private var colorScheme

    public init(store: WorkspaceStore, stage: MacTutorialInlineStage, availableWidth: CGFloat) {
        self.store = store
        self.stage = stage
        self.availableWidth = availableWidth
    }

    private var stageCalloutOnLeading: Bool {
        switch stage {
        case .newCollection, .barcodeStudio, .webClipsOfflinePreview:
            return true
        case .fieldsDesigner, .settings:
            return false
        }
    }

    public var body: some View {
        let sideBySideFits = availableWidth >= 812

        ZStack {
            Group {
                switch stage {
                case .newCollection:
                    stageCardChrome {
                        MacTutorialNewCollectionPreviewCard()
                    }
                case .fieldsDesigner:
                    stageCardChrome {
                        MacTutorialFieldsPreviewCard(store: store)
                    }
                case .barcodeStudio(let payload):
                    stageCardChrome {
                        MacTutorialBarcodeStudioPreviewCard(payload: payload)
                    }
                case .webClipsOfflinePreview:
                    stageCardChrome {
                        MacTutorialWebClipsPreviewCard()
                    }
                case .settings:
                    stageCardChrome {
                        MacTutorialSettingsPreviewCard(store: store)
                    }
                }
            }
            .id(String(describing: stage))
            .transition(.opacity.combined(with: .scale(scale: 0.988)))
            .padding(.top, CurioTopBarMetrics.height - 16)
            .padding(.bottom, sideBySideFits ? 24 : 210)
            .padding(.leading, (sideBySideFits && stageCalloutOnLeading) ? 148 : 16)
            .padding(.trailing, (sideBySideFits && !stageCalloutOnLeading) ? 378 : 16)
            .frame(width: availableWidth, alignment: .center)
        }
        .animation(.easeInOut(duration: 0.28), value: stage)
        .allowsHitTesting(false)
    }

    private func stageCardChrome<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        content()
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Color(nsColor: .windowBackgroundColor))
            )
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Color.primary.opacity(colorScheme == .dark ? 0.14 : 0.08), lineWidth: 0.85)
            )
            .shadow(color: .black.opacity(colorScheme == .dark ? 0.28 : 0.08), radius: 16, x: 0, y: 6)
    }
}

private struct MacTutorialStageHeaderBar: View {
    let title: String
    var trailingSymbol: String? = nil

    var body: some View {
        HStack {
            Image(systemName: "xmark")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
                .frame(width: 24, height: 24)
                .background(Color.primary.opacity(0.06), in: Circle())

            Spacer()

            Text(title)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.primary)

            Spacer()

            if let trailingSymbol {
                Image(systemName: trailingSymbol)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(Color.blue)
                    .frame(width: 24, height: 24)
                    .background(Color.blue.opacity(0.12), in: Circle())
            } else {
                Color.clear.frame(width: 24, height: 24)
            }
        }
    }
}

private struct MacTutorialNewCollectionPreviewCard: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            MacTutorialStageHeaderBar(title: "New collection")

            HStack(spacing: 10) {
                topActionTile(icon: "plus", title: "Custom", subtitle: "Start with Title field")
                    .curioTutorialGradientOutline(true, shape: .roundedRect(12))
                topActionTile(icon: "tablecells.fill", title: "Import CSV", subtitle: "Create from spreadsheet")
                    .curioTutorialGradientOutline(true, shape: .roundedRect(12))
            }

            Text("Templates")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.secondary)

            let templates = Array(BuiltInTemplates.all.prefix(4))
            CurioFormCard {
                ForEach(Array(templates.enumerated()), id: \.element.id) { idx, bp in
                    HStack(spacing: 11) {
                        Image(systemName: bp.iconName)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(Color(hex: bp.accentHex))
                            .frame(width: 22)
                        Text(bp.name)
                            .font(.system(size: 13.5, weight: .medium))
                            .foregroundStyle(.primary)
                        Spacer()
                        Image(systemName: "chevron.forward")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.tertiary)
                    }
                    .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                    .frame(height: 38)

                    if idx < templates.count - 1 {
                        CurioFormDivider()
                    }
                }
            }
            .curioTutorialGradientOutline(true, shape: .roundedRect(CurioFormMetrics.cardCornerRadius))
        }
        .padding(18)
        .frame(width: 448)
    }

    private func topActionTile(icon: String, title: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Color.blue)
            Text(title)
                .font(.system(size: 13.5, weight: .semibold))
                .foregroundStyle(.primary)
            Text(subtitle)
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .curioGroupedCard(cornerRadius: 12)
    }
}

private struct MacTutorialFieldsPreviewCard: View {
    @Bindable var store: WorkspaceStore

    private static let sampleKinds: [FieldKind] = [
        .text, .currency, .image, .barcode, .address, .documentReference, .formula
    ]

    var body: some View {
        let existing = Array(store.activeFields.prefix(4))

        VStack(alignment: .leading, spacing: 14) {
            MacTutorialStageHeaderBar(title: "Fields", trailingSymbol: "slider.horizontal.3")

            if !existing.isEmpty {
                CurioFormCard {
                    ForEach(Array(existing.enumerated()), id: \.element.id) { idx, field in
                        HStack(spacing: 10) {
                            Image(systemName: field.kind.symbolName)
                                .font(.system(size: 13))
                                .foregroundStyle(.secondary)
                                .frame(width: 20)
                            Text(field.name)
                                .font(.system(size: 13.5))
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                            Spacer()
                            Text(field.isPrimaryTitle ? "\(field.kind.displayName) · Title" : field.kind.displayName)
                                .font(.system(size: 12))
                                .foregroundStyle(field.isPrimaryTitle ? Color.blue : .secondary)
                        }
                        .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                        .frame(height: 36)

                        if idx < existing.count - 1 {
                            CurioFormDivider()
                        }
                    }
                }
                .curioTutorialGradientOutline(true, shape: .roundedRect(CurioFormMetrics.cardCornerRadius))
            }

            Text("All Fields")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.secondary)

            CurioFormCard {
                ForEach(Array(Self.sampleKinds.enumerated()), id: \.element.id) { idx, kind in
                    HStack(spacing: 10) {
                        Image(systemName: kind.symbolName)
                            .font(.system(size: 13))
                            .foregroundStyle(.secondary)
                            .frame(width: 20)
                        Text(kind.displayName)
                            .font(.system(size: 13))
                            .foregroundStyle(.primary)
                        Spacer()
                    }
                    .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                    .frame(height: 33)

                    if idx < Self.sampleKinds.count - 1 {
                        CurioFormDivider()
                    }
                }
            }
        }
        .padding(18)
        .frame(width: 440)
    }
}

private struct MacTutorialBarcodeStudioPreviewCard: View {
    let payload: String
    @Environment(\.colorScheme) private var colorScheme

    private static let presets: [(title: String, icon: String, active: Bool)] = [
        ("Text or Link", "link", true),
        ("Wi-Fi", "wifi", false),
        ("Asset Label", "number", false),
        ("Document Link", "doc.badge.arrow.up", false)
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack(spacing: 10) {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 24, height: 24)
                    .background(Color.primary.opacity(0.06), in: Circle())

                Text("Barcode Studio")
                    .font(.system(size: 14, weight: .semibold))

                Spacer()

                HStack(spacing: 2) {
                    ForEach(["Scan", "Create", "Saved"], id: \.self) { tab in
                        let active = (tab == "Create")
                        Text(tab)
                            .font(.system(size: 12, weight: active ? .semibold : .regular))
                            .foregroundStyle(active ? Color.blue : .primary.opacity(0.82))
                            .padding(.horizontal, 10)
                            .frame(height: 23)
                            .background {
                                if active {
                                    Capsule().fill(Color.blue.opacity(colorScheme == .dark ? 0.22 : 0.14))
                                }
                            }
                    }
                }
                .padding(2.5)
                .background(Color.primary.opacity(0.06), in: Capsule())
            }

            // QR Code Preview Card
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Document Link")
                            .font(.system(size: 14, weight: .semibold))
                        Text("QR Code")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text("Auto · QR")
                        .font(.system(size: 11.5, weight: .semibold))
                        .padding(.horizontal, 10)
                        .frame(height: 25)
                        .background(Color.primary.opacity(0.07), in: Capsule())
                }

                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.white)

                    if let cgImg = BarcodeEngine.renderCGImage(
                        payload: payload,
                        symbology: .qr,
                        qrCorrectionLevel: .medium,
                        targetPixelWidth: 320
                    ) {
                        Image(decorative: cgImg, scale: 1.0)
                            .interpolation(.none)
                            .resizable()
                            .scaledToFit()
                            .frame(width: 98, height: 98)
                            .padding(.vertical, 10)
                    }
                }
                .frame(height: 118)
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(Color.black.opacity(0.06), lineWidth: 1)
                )
            }
            .padding(12)
            .curioGroupedCard(cornerRadius: 16)
            .curioTutorialGradientOutline(true, shape: .roundedRect(16))

            // Presets & Deep-Link Content Card
            VStack(alignment: .leading, spacing: 9) {
                HStack(spacing: 6) {
                    ForEach(Self.presets, id: \.title) { preset in
                        HStack(spacing: 4) {
                            Image(systemName: preset.icon)
                                .font(.system(size: 10.5, weight: .semibold))
                            Text(preset.title)
                                .font(.system(size: 11.5, weight: .semibold))
                        }
                        .foregroundStyle(preset.active ? .white : .primary)
                        .padding(.horizontal, 10)
                        .frame(height: 26)
                        .background(
                            Capsule().fill(preset.active ? Color.blue : Color.primary.opacity(0.06))
                        )
                    }
                }

                Text(payload)
                    .font(.system(size: 12.5, design: .monospaced))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .padding(.horizontal, 11)
                    .frame(maxWidth: .infinity, minHeight: 34, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.048))
                    )
            }
            .padding(13)
            .curioGroupedCard(cornerRadius: 14)

            // Bottom Action Row inside Barcode Studio card (completely separate from the tutorial callout card)
            HStack(spacing: 10) {
                HStack(spacing: 6) {
                    Image(systemName: "square.and.arrow.up")
                        .font(.system(size: 12.5, weight: .semibold))
                    Text("Share & Send")
                        .font(.system(size: 13, weight: .semibold))
                }
                .foregroundStyle(.primary)
                .frame(maxWidth: .infinity)
                .frame(height: 38)
                .background(Color.primary.opacity(colorScheme == .dark ? 0.12 : 0.07), in: Capsule())

                HStack(spacing: 6) {
                    Image(systemName: "bookmark.fill")
                        .font(.system(size: 11.5, weight: .bold))
                    Text("Save Barcode")
                        .font(.system(size: 13, weight: .semibold))
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 38)
                .background(Color.blue, in: Capsule())
                .curioTutorialGradientOutline(true, shape: .capsule)
            }
        }
        .padding(18)
        .frame(width: 456)
    }
}

private struct MacTutorialWebClipsPreviewCard: View {
    private static let sampleClips: [(title: String, domain: String, linkedTo: String)] = [
        ("Dieter Rams: Ten Principles for Good Design", "vitsoe.com", "Linked to: Design Library"),
        ("Sourdough Hydration & Fermentation Timing", "kingarthurbaking.com", "Linked to: Home & Recipes"),
        ("Matter 1.4 Thread Border Router Guide", "csa-iot.org", "Linked to: Quick Notes")
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Web Clips")
                    .font(.system(size: 15, weight: .semibold))
                Spacer()
                Text(CurioPrivacyPolicy.shared.isOfflineModeEnabled ? "Offline Mode Active" : "Online")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
            }

            Text("Pages saved via Safari’s Save to Curio Share Sheet appear in Web Clips and link straight to your collection documents and notes.")
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            CurioFormCard {
                ForEach(Array(Self.sampleClips.enumerated()), id: \.offset) { idx, clip in
                    VStack(alignment: .leading, spacing: 3) {
                        Text(clip.title)
                            .font(.system(size: 13.5, weight: .medium))
                            .foregroundStyle(.primary)
                        Text("\(clip.domain)  ·  \(clip.linkedTo)")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                    .padding(.vertical, 10)

                    if idx < Self.sampleClips.count - 1 {
                        CurioFormDivider()
                    }
                }
            }
            .curioTutorialGradientOutline(true, shape: .roundedRect(CurioFormMetrics.cardCornerRadius))

            if CurioPrivacyPolicy.shared.isOfflineModeEnabled {
                Text("Web Clips stays paused while Offline Mode is on so zero network traffic occurs without your consent.")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(20)
        .frame(width: 456)
    }
}

private struct MacTutorialSettingsPreviewCard: View {
    @Bindable var store: WorkspaceStore

    private static let rows: [(icon: String, hex: String, title: String, value: String?)] = [
        ("tablecells.fill", "#34C759", "Spreadsheets, Import & Export", "CSV · JSON · Archive"),
        ("lock.shield.fill", "#007AFF", "Privacy & Security", "App Lock · QR Sync"),
        ("qrcode.viewfinder", "#007AFF", "Barcode Studio", "⌥⌘B"),
        ("questionmark.circle.fill", "#636366", "Help & Tutorial", "Replay Anytime")
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            MacTutorialStageHeaderBar(title: "Settings")

            CurioFormCard {
                ForEach(Array(Self.rows.enumerated()), id: \.offset) { idx, row in
                    HStack(spacing: 11) {
                        Image(systemName: row.icon)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(Color(hex: row.hex))
                            .frame(width: 22)
                        Text(row.title)
                            .font(.system(size: 13.5))
                            .foregroundStyle(.primary)
                        Spacer()
                        if let val = row.value {
                            Text(val)
                                .font(.system(size: 12))
                                .foregroundStyle(.secondary)
                        }
                        Image(systemName: "chevron.forward")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.tertiary)
                    }
                    .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                    .frame(height: 40)

                    if idx < Self.rows.count - 1 {
                        CurioFormDivider()
                    }
                }
            }
            .curioTutorialGradientOutline(true, shape: .roundedRect(CurioFormMetrics.cardCornerRadius))
        }
        .padding(18)
        .frame(width: 444)
    }
}

// MARK: - macOS Moving Callout Overlay + Pointer Caret + Spotlight Highlight

private struct MacTutorialPointerCaret: Shape {
    let edge: CurioTutorialPointerEdge

    func path(in rect: CGRect) -> Path {
        var path = Path()
        switch edge {
        case .top:
            path.move(to: CGPoint(x: rect.midX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        case .bottom:
            path.move(to: CGPoint(x: rect.minX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        case .leading:
            path.move(to: CGPoint(x: rect.minX, y: rect.midY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        case .trailing:
            path.move(to: CGPoint(x: rect.minX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        }
        path.closeSubpath()
        return path
    }
}

public struct MacOnboardingTutorialCalloutOverlay: View {
    @Bindable var store: WorkspaceStore
    public let sidebarWidth: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme

    private let steps = CurioTutorialStep.allSteps

    public init(store: WorkspaceStore, sidebarWidth: CGFloat = 256) {
        self.store = store
        self.sidebarWidth = sidebarWidth
    }

    private var currentIndex: Int {
        min(max(0, store.onboardingTutorialStepIndex), max(0, steps.count - 1))
    }

    private var currentStep: CurioTutorialStep {
        steps[currentIndex]
    }

    private func resolvedAlignment(for zone: CurioTutorialCalloutZone) -> Alignment {
        switch zone {
        case .top:
            return .top
        case .bottom:
            return .bottom
        case .topLeading:
            return .topLeading
        case .topTrailing:
            return .topTrailing
        case .bottomLeading:
            return .bottomLeading
        case .bottomTrailing:
            return .bottomTrailing
        }
    }

    public var body: some View {
        let dest = currentStep.destination
        let zone = dest.wideCalloutZone
        let pointer = dest.widePointerEdge

        ZStack(alignment: resolvedAlignment(for: zone)) {
            // Full-window click/scroll shield so the underlying app UI is non-interactive during the walkthrough.
            Color.black.opacity(colorScheme == .dark ? 0.14 : 0.04)
                .ignoresSafeArea()
                .contentShape(Rectangle())

            MacOnboardingTutorialFloatingCard(
                store: store,
                pointerEdge: pointer
            )
            .padding(.leading, leadingPadding(for: zone))
            .padding(.trailing, 20)
            .padding(.top, topPadding(for: zone, destination: dest))
            .padding(.bottom, 20)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(
            reduceMotion ? .easeInOut(duration: 0.16) : .spring(duration: 0.38, bounce: 0.0),
            value: currentIndex
        )
    }

    private func leadingPadding(for zone: CurioTutorialCalloutZone) -> CGFloat {
        switch zone {
        case .topLeading, .bottomLeading:
            return max(20, min(sidebarWidth - 28, 224))
        default:
            return 20
        }
    }

    private func topPadding(for zone: CurioTutorialCalloutZone, destination: CurioTutorialDestination) -> CGFloat {
        switch zone {
        case .top, .topLeading, .topTrailing:
            return destination == .viewsAndCharts ? (CurioTopBarMetrics.height + 2) : (CurioTopBarMetrics.height + 10)
        case .bottom, .bottomLeading, .bottomTrailing:
            return 20
        }
    }
}

// MARK: - macOS Moving Callout Card (`Skip`, `✕`, `Previous`, `Next` / `Done`)

public struct MacOnboardingTutorialFloatingCard: View {
    @Bindable var store: WorkspaceStore
    public var pointerEdge: CurioTutorialPointerEdge = .top

    @Environment(\.colorScheme) private var colorScheme

    private let steps = CurioTutorialStep.allSteps

    public init(
        store: WorkspaceStore,
        pointerEdge: CurioTutorialPointerEdge = .top
    ) {
        self.store = store
        self.pointerEdge = pointerEdge
    }

    private var currentIndex: Int {
        min(max(0, store.onboardingTutorialStepIndex), steps.count - 1)
    }

    private var currentStep: CurioTutorialStep {
        steps[currentIndex]
    }

    private var isLastStep: Bool {
        currentIndex >= steps.count - 1
    }

    public var body: some View {
        let step = currentStep

        VStack(spacing: 0) {
            if pointerEdge == .top {
                MacTutorialPointerCaret(edge: .top)
                    .fill(CurioTutorialGradientPalette.accentDotGradient)
                    .frame(width: 15, height: 7.5)
            }

            HStack(spacing: 0) {
                if pointerEdge == .leading {
                    MacTutorialPointerCaret(edge: .leading)
                        .fill(CurioTutorialGradientPalette.accentDotGradient)
                        .frame(width: 7.5, height: 15)
                }

                cardContent(step: step)

                if pointerEdge == .trailing {
                    MacTutorialPointerCaret(edge: .trailing)
                        .fill(CurioTutorialGradientPalette.accentDotGradient)
                        .frame(width: 7.5, height: 15)
                }
            }

            if pointerEdge == .bottom {
                MacTutorialPointerCaret(edge: .bottom)
                    .fill(CurioTutorialGradientPalette.accentDotGradient)
                    .frame(width: 15, height: 7.5)
            }
        }
    }

    private func cardContent(step: CurioTutorialStep) -> some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 6) {
                Text("\(step.stepNumber) of \(steps.count)")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color.blue)
                    .monospacedDigit()
                    .contentTransition(.numericText())

                Text("·")
                    .font(.system(size: 12))
                    .foregroundStyle(.tertiary)

                Text(step.destination.focusTargetLabel)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                Spacer(minLength: 6)

                if !isLastStep {
                    Button("Skip") {
                        store.finishOnboardingTutorial()
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(Color.blue)
                }

                Button {
                    store.finishOnboardingTutorial()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 10.5, weight: .bold))
                        .foregroundStyle(.secondary)
                        .frame(width: 24, height: 24)
                        .background(Color.primary.opacity(0.06), in: Circle())
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.cancelAction)
                .help("Close Tutorial")
                .accessibilityLabel("Close Tutorial")
            }

            VStack(alignment: .leading, spacing: 6) {
                Text(step.title)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.primary)

                Text(step.summary)
                    .font(.system(size: 13))
                    .foregroundStyle(.primary)
                    .lineSpacing(1.5)
                    .fixedSize(horizontal: false, vertical: true)

                Text(step.macHowTo)
                    .font(.system(size: 12.5))
                    .foregroundStyle(.secondary)
                    .lineSpacing(1.5)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .id(step.id)
            .transition(.opacity)

            Divider()
                .opacity(0.45)

            HStack(spacing: 10) {
                if currentIndex > 0 {
                    Button("Previous") {
                        store.setOnboardingTutorialStep(currentIndex - 1)
                    }
                    .curioPillButton(compact: true)
                } else {
                    Color.clear
                        .frame(width: 64, height: 26)
                }

                Spacer(minLength: 4)

                HStack(spacing: 5) {
                    ForEach(Array(steps.enumerated()), id: \.element.id) { idx, _ in
                        let isActive = (idx == currentIndex)
                        Capsule(style: .continuous)
                            .fill(
                                isActive
                                    ? AnyShapeStyle(CurioTutorialGradientPalette.accentDotGradient)
                                    : AnyShapeStyle(Color.primary.opacity(0.18))
                            )
                            .frame(width: isActive ? 15 : 5.5, height: 5.5)
                    }
                }
                .accessibilityHidden(true)

                Spacer(minLength: 4)

                Button {
                    if isLastStep {
                        store.finishOnboardingTutorial()
                    } else {
                        store.setOnboardingTutorialStep(currentIndex + 1)
                    }
                } label: {
                    Text(isLastStep ? "Done" : "Next")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .frame(height: 28)
                        .background(Color.blue, in: Capsule(style: .continuous))
                        .contentShape(Capsule(style: .continuous))
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .frame(width: 356)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(.regularMaterial)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Color(nsColor: .windowBackgroundColor).opacity(colorScheme == .dark ? 0.88 : 0.92))
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.primary.opacity(colorScheme == .dark ? 0.16 : 0.09), lineWidth: 0.85)
        )
        .shadow(color: .black.opacity(colorScheme == .dark ? 0.40 : 0.16), radius: 18, x: 0, y: 6)
    }
}

// MARK: - macOS Settings -> Minimalist `Help` Subpage

extension CurioSettingsContent {
    var helpCenterSubpage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: CurioFormMetrics.cardSpacing) {
                CurioFormCard {
                    plainHelpRow(title: "Run Tutorial", trailingSymbol: "chevron.forward") {
                        launchOnboardingTutorialFromSettings()
                    }
                    CurioFormDivider()
                    plainHelpRow(title: "Quick Guide", trailingSymbol: "chevron.forward") {
                        selectedGuideTopic = nil
                        isNavigatingForward = true
                        CurioMotion.performStateChange(reduceMotion: reduceMotion) {
                            subpage = .quickGuide
                        }
                    }
                    CurioFormDivider()
                    plainHelpRow(title: "Learn", trailingSymbol: "arrow.up.right") {
                        CurioMacHelpActions.openExternalURL(CurioHelpResources.learnURL)
                    }
                    CurioFormDivider()
                    plainHelpRow(title: "Documentation", trailingSymbol: "arrow.up.right") {
                        CurioMacHelpActions.openExternalURL(CurioHelpResources.documentationURL)
                    }
                    CurioFormDivider()
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Contact")
                                .font(.system(size: 13.5))
                                .foregroundStyle(.primary)
                            Text(CurioHelpResources.supportEmail)
                                .font(.system(size: 12))
                                .foregroundStyle(.secondary)
                                .textSelection(.enabled)
                        }
                        Spacer()
                        Button("Copy") {
                            CurioMacHelpActions.copySupportEmail(store: store)
                        }
                        .curioPillButton(compact: true)

                        Button("Email") {
                            CurioMacHelpActions.openSupportEmail(store: store)
                        }
                        .curioPillButton(prominent: true, compact: true)
                    }
                    .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                    .padding(.vertical, 10)
                }

                CurioSectionHeader("Common Questions")

                MacHelpFAQListCard()
            }
            .padding(.horizontal, CurioFormMetrics.sheetHorizontalPadding)
            .padding(.top, 4)
            .padding(.bottom, 22)
        }
        .curioFluidScroll { settingsHeaderBar }
    }

    private func plainHelpRow(
        title: String,
        trailingSymbol: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack {
                Text(title)
                    .font(.system(size: 13.5))
                    .foregroundStyle(.primary)
                Spacer()
                Image(systemName: trailingSymbol)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .curioInteractiveRowStyle()
    }

    func launchOnboardingTutorialFromSettings() {
        if let onClose {
            onClose()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) {
                store.openOnboardingTutorial()
            }
        } else {
            DispatchQueue.main.async {
                store.openOnboardingTutorial()
            }
        }
    }
}

private struct MacHelpFAQListCard: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var expandedIDs: Set<String> = []

    var body: some View {
        let items = CurioHelpFAQItem.allItems
        CurioFormCard {
            ForEach(Array(items.enumerated()), id: \.element.id) { idx, item in
                let isExpanded = expandedIDs.contains(item.id)
                VStack(alignment: .leading, spacing: 0) {
                    Button {
                        CurioMotion.performStateChange(reduceMotion: reduceMotion) {
                            if isExpanded {
                                expandedIDs.remove(item.id)
                            } else {
                                expandedIDs.insert(item.id)
                            }
                        }
                    } label: {
                        HStack(alignment: .center, spacing: 10) {
                            Text(item.question)
                                .font(.system(size: 13))
                                .foregroundStyle(.primary)
                                .multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 8)
                            Image(systemName: "chevron.forward")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(.tertiary)
                                .rotationEffect(.degrees(isExpanded ? 90 : 0))
                        }
                        .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                        .padding(.vertical, 10)
                        .contentShape(Rectangle())
                    }
                    .curioInteractiveRowStyle()

                    if isExpanded {
                        Text(item.answer)
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            .lineSpacing(1.5)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                            .padding(.bottom, 11)
                    }
                }

                if idx < items.count - 1 {
                    CurioFormDivider()
                }
            }
        }
    }
}
