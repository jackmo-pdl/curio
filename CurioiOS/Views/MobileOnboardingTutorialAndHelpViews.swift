import CurioCore
import SwiftUI
import UIKit

// MARK: - Inline Preview Stage Model for iOS / iPadOS Live Walkthrough

public enum MobileTutorialInlineStage: Equatable {
    case newCollection
    case fieldsDesigner(collectionID: UUID)
    case barcodeStudio(payload: String)
    case webClipsOfflinePreview
}

// MARK: - iOS / iPadOS External Link & Support Email Helpers

@MainActor
enum CurioMobileHelpActions {
    static func openExternalURL(_ url: URL) {
        UIApplication.shared.open(url, options: [:], completionHandler: nil)
    }

    static func openSupportEmail(store: MobileWorkspaceStore) {
        let mailto = CurioHelpResources.supportMailtoURL()
        UIApplication.shared.open(mailto, options: [:]) { opened in
            if !opened {
                Task { @MainActor in
                    copySupportEmail(store: store)
                }
            }
        }
    }

    static func copySupportEmail(store: MobileWorkspaceStore) {
        UIPasteboard.general.string = CurioHelpResources.supportEmail
        store.showToast("Copied \(CurioHelpResources.supportEmail)")
    }
}

// MARK: - iOS / iPadOS Live Guided Walkthrough Navigation Engine (`MobileWorkspaceStore`)

extension MobileWorkspaceStore {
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
        CurioMobileKeyboardDismisser.dismiss()
        barcodeStudioRequest = nil
        showGlobalBarcodeScannerSheet = false
        pendingQuickNewDocRequest = nil
        pendingURLDraftDocument = nil
        showProPaywallSheet = false
        isGlobalSearchPresented = false

        // Pre-warm Quick Notes once upfront so Step 6 performs zero mid-step SQLite writes.
        _ = try? coreStore.ensureQuickNotesInitialized(scheduleSync: false)

        if !isOnboardingTutorialActive {
            preTutorialInlineModes = inlineModeByCollectionID
            preTutorialCollectionID = selectedCollectionID
        }
        settingsNavigationResetID &+= 1

        let reduceMotion = UIAccessibility.isReduceMotionEnabled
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

        CurioMobileKeyboardDismisser.dismiss()
        let clamped = min(max(0, index), steps.count - 1)
        let reduceMotion = UIAccessibility.isReduceMotionEnabled

        withAnimation(reduceMotion ? .easeInOut(duration: 0.16) : .spring(duration: 0.38, bounce: 0.0)) {
            onboardingTutorialStepIndex = clamped
            applyOnboardingTutorialDestination(steps[clamped].destination)
        }
    }

    public func finishOnboardingTutorial() {
        CurioMobileKeyboardDismisser.dismiss()
        CurioOnboardingState.markTutorialCompleted()

        let reduceMotion = UIAccessibility.isReduceMotionEnabled
        withAnimation(reduceMotion ? .easeOut(duration: 0.14) : .easeOut(duration: 0.20)) {
            if let savedModes = preTutorialInlineModes {
                inlineModeByCollectionID = savedModes
            }
            let returnColID = preTutorialCollectionID
            preTutorialInlineModes = nil
            preTutorialCollectionID = nil
            activeTutorialInlineStage = nil
            isOnboardingTutorialActive = false

            selectedTab = 0
            collectionsNavPath = []
            if let colID = returnColID,
               let col = collections.first(where: { $0.id == colID }),
               isCollectionAccessible(col) {
                selectedCollectionID = colID
                selectedDocumentID = documents(in: colID).first?.id
            } else if let fallback = preferredTutorialCollection() {
                selectedCollectionID = fallback.id
                selectedDocumentID = documents(in: fallback.id).first?.id
            }
        }
    }

    private func preferredTutorialCollection() -> CollectionSchema? {
        let unlockedStandard = collections.filter {
            $0.containerKind == .collection && isCollectionAccessible($0)
        }
        if let withDocs = unlockedStandard.first(where: { !documents(in: $0.id).isEmpty }) {
            return withDocs
        }
        if let anyStandard = unlockedStandard.first {
            return anyStandard
        }
        return collections.first { isCollectionAccessible($0) }
    }

    private func sampleBarcodeDeepLinkPayload() -> String {
        if let col = preferredTutorialCollection(),
           let doc = documents(in: col.id).first {
            return "curio://open?id=\(doc.shortID)"
        }
        return "https://curiodb.app"
    }

    private func applyOnboardingTutorialDestination(_ destination: CurioTutorialDestination) {
        inlineEditingDocumentID = nil

        switch destination {
        case .newCollectionPreview:
            selectedTab = 0
            collectionsNavPath = []
            activeTutorialInlineStage = .newCollection

        case .fieldsDesignerPreview:
            selectedTab = 0
            collectionsNavPath = []
            if let col = preferredTutorialCollection() {
                selectedCollectionID = col.id
                activeTutorialInlineStage = .fieldsDesigner(collectionID: col.id)
            } else {
                activeTutorialInlineStage = nil
            }

        case .documentAndFields:
            activeTutorialInlineStage = nil
            selectedTab = 0
            if let col = preferredTutorialCollection() {
                selectedCollectionID = col.id
                inlineModeByCollectionID[col.id] = .list
                let firstDocID = documents(in: col.id).first?.id
                selectedDocumentID = firstDocID
                if isCompactHorizontalLayout {
                    collectionsNavPath = firstDocID.map { [.document($0)] } ?? [.collection(col.id)]
                } else {
                    collectionsNavPath = []
                }
            }

        case .viewsAndCharts:
            activeTutorialInlineStage = nil
            selectedTab = 0
            if let col = preferredTutorialCollection() {
                selectedCollectionID = col.id
                selectedDocumentID = nil
                inlineModeByCollectionID[col.id] = (col.containerKind == .collection ? .table : .gallery)
                collectionsNavPath = isCompactHorizontalLayout ? [.collection(col.id)] : []
            }

        case .barcodeStudioPreview:
            selectedTab = 0
            collectionsNavPath = []
            activeTutorialInlineStage = .barcodeStudio(payload: sampleBarcodeDeepLinkPayload())

        case .notesPreview:
            activeTutorialInlineStage = nil
            selectedTab = 0
            if let qn = coreStore.quickNotesCollection ?? (try? coreStore.ensureQuickNotesInitialized(scheduleSync: false)) {
                selectedCollectionID = qn.id
                inlineModeByCollectionID[qn.id] = .list
                let firstNoteID = documents(in: qn.id).first?.id
                selectedDocumentID = firstNoteID
                if isCompactHorizontalLayout {
                    collectionsNavPath = firstNoteID.map { [.document($0)] } ?? [.collection(qn.id)]
                } else {
                    collectionsNavPath = []
                }
            }

        case .webClipsPreview:
            selectedTab = 0
            if !CurioPrivacyPolicy.shared.isOfflineModeEnabled,
               let wc = webClipsCollection ?? (try? coreStore.ensureWebClipsCollection(scheduleSync: false)) {
                activeTutorialInlineStage = nil
                selectedCollectionID = wc.id
                selectedDocumentID = documents(in: wc.id).first?.id
                collectionsNavPath = isCompactHorizontalLayout ? [.collection(wc.id)] : []
            } else {
                collectionsNavPath = []
                activeTutorialInlineStage = .webClipsOfflinePreview
            }

        case .settingsAndSync:
            activeTutorialInlineStage = nil
            collectionsNavPath = []
            settingsNavigationResetID &+= 1
            selectedTab = 3
        }
    }
}

// MARK: - Root Modifier for Non-Interactive Moving-Callout Walkthrough (`CurioiOS`)

private struct CurioMobileOnboardingHostModifier: ViewModifier {
    @Bindable var store: MobileWorkspaceStore
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        let isPadRegular = (horizontalSizeClass == .regular)
        let isActive = store.isOnboardingTutorialActive && !store.isAppLocked

        ZStack {
            content
                .allowsHitTesting(!isActive && !store.isAppLocked)

            if isActive, let stage = store.activeTutorialInlineStage {
                MobileTutorialInlineStageOverlay(
                    store: store,
                    stage: stage,
                    isPadRegular: isPadRegular
                )
                .id(String(describing: stage))
                .transition(.opacity)
                .allowsHitTesting(false)
                .zIndex(5)
            }

            if isActive {
                // Full-screen touch shield guarantees underlying UI cannot be tapped, focused, or scrolled during the tour.
                Color.black.opacity(colorScheme == .dark ? 0.14 : 0.04)
                    .ignoresSafeArea()
                    .contentShape(Rectangle())
                    .transition(.opacity)
                    .zIndex(15)

                MobileOnboardingTutorialCalloutOverlay(
                    store: store,
                    isPadRegular: isPadRegular
                )
                .transition(.opacity)
                .zIndex(25)
            }
        }
        .animation(.easeInOut(duration: 0.28), value: isActive)
        .animation(.easeInOut(duration: 0.28), value: store.activeTutorialInlineStage)
        .onAppear {
            if !store.isAppLocked {
                store.presentInitialOnboardingTutorialIfNeeded()
            }
        }
        .onChange(of: store.isAppLocked) { _, locked in
            if !locked {
                store.presentInitialOnboardingTutorialIfNeeded()
            }
        }
    }
}

public extension View {
    func curioMobileOnboardingHost(store: MobileWorkspaceStore) -> some View {
        modifier(CurioMobileOnboardingHostModifier(store: store))
    }
}

// MARK: - Lightweight, Zero-Lag Non-Interactive Preview Stages (Slides 1, 2, 5, 7)

private struct MobileTutorialInlineStageOverlay: View {
    @Bindable var store: MobileWorkspaceStore
    let stage: MobileTutorialInlineStage
    let isPadRegular: Bool

    var body: some View {
        GeometryReader { geo in
            let sideBySideFits = isPadRegular && geo.size.width >= 860

            ZStack(alignment: .top) {
                Color(.systemGroupedBackground)
                    .ignoresSafeArea()

                switch stage {
                case .newCollection:
                    MobileTutorialNewCollectionStageView()
                        .frame(maxWidth: isPadRegular ? 500 : .infinity)
                        .padding(.leading, sideBySideFits ? 372 : 0)
                        .frame(maxWidth: .infinity, alignment: .center)

                case .fieldsDesigner(let colID):
                    MobileTutorialFieldsStageView(store: store, collectionID: colID)
                        .frame(maxWidth: isPadRegular ? 500 : .infinity)
                        .padding(.trailing, sideBySideFits ? 372 : 0)
                        .frame(maxWidth: .infinity, alignment: .center)

                case .barcodeStudio(let payload):
                    MobileTutorialBarcodeStudioStageView(
                        payload: payload,
                        isPadRegular: isPadRegular,
                        sideBySideFits: sideBySideFits
                    )

                case .webClipsOfflinePreview:
                    MobileTutorialWebClipsPreviewView()
                        .frame(maxWidth: isPadRegular ? 500 : .infinity)
                        .padding(.leading, sideBySideFits ? 372 : 0)
                        .frame(maxWidth: .infinity, alignment: .center)
                }
            }
        }
    }
}

private struct MobileTutorialStageNavHeader: View {
    let title: String
    var trailingSymbol: String? = nil

    var body: some View {
        HStack {
            Image(systemName: "xmark")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.secondary)
                .frame(width: 32, height: 32)
                .background(Color(.tertiarySystemFill), in: Circle())

            Spacer()

            Text(title)
                .font(.headline)
                .foregroundStyle(.primary)

            Spacer()

            if let trailingSymbol {
                Image(systemName: trailingSymbol)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color.blue)
                    .frame(width: 32, height: 32)
                    .background(Color.blue.opacity(0.12), in: Circle())
            } else {
                Color.clear.frame(width: 32, height: 32)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 6)
    }
}

private struct MobileTutorialNewCollectionStageView: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            MobileTutorialStageNavHeader(title: "New collection")

            VStack(spacing: 0) {
                stageRow(icon: "plus", colorHex: "#007AFF", title: "Custom")
                Divider().padding(.leading, 46)
                stageRow(icon: "tablecells.fill", colorHex: "#007AFF", title: "Import CSV")
            }
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color(.secondarySystemGroupedBackground))
            )
            .curioTutorialGradientOutline(true, shape: .roundedRect(14))
            .padding(.horizontal, 16)

            VStack(alignment: .leading, spacing: 6) {
                Text("Templates")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 20)

                let templates = Array(BuiltInTemplates.all.prefix(5))
                VStack(spacing: 0) {
                    ForEach(Array(templates.enumerated()), id: \.element.id) { idx, bp in
                        stageRow(icon: bp.iconName, colorHex: bp.accentHex, title: bp.name)
                        if idx < templates.count - 1 {
                            Divider().padding(.leading, 46)
                        }
                    }
                }
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Color(.secondarySystemGroupedBackground))
                )
                .padding(.horizontal, 16)
            }

            Spacer(minLength: 0)
        }
    }

    private func stageRow(icon: String, colorHex: String, title: String) -> some View {
        HStack(spacing: 12) {
            CurioMobileBadgeIcon(systemName: icon, colorHex: colorHex)
            Text(title)
                .font(.body)
                .foregroundStyle(.primary)
            Spacer()
            CurioAppleDisclosureChevron()
        }
        .padding(.horizontal, 14)
        .frame(height: 46)
    }
}

private struct MobileTutorialFieldsStageView: View {
    @Bindable var store: MobileWorkspaceStore
    let collectionID: UUID
    @Environment(\.colorScheme) private var colorScheme

    private static let catalogPreviewKinds: [FieldKind] = [
        .text, .currency, .image, .barcode, .address, .documentReference, .formula
    ]

    var body: some View {
        let existing = Array(store.fields(for: collectionID).prefix(4))

        VStack(alignment: .leading, spacing: 14) {
            MobileTutorialStageNavHeader(title: "Fields", trailingSymbol: "slider.horizontal.3")

            if !existing.isEmpty {
                VStack(spacing: 0) {
                    ForEach(Array(existing.enumerated()), id: \.element.id) { idx, field in
                        HStack(spacing: 12) {
                            Image(systemName: field.kind.symbolName)
                                .font(.body)
                                .foregroundStyle(.secondary)
                                .frame(width: 22)
                            Text(field.name)
                                .font(.body)
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                            Spacer()
                            Text(field.isPrimaryTitle ? "\(field.kind.displayName) · Title" : field.kind.displayName)
                                .font(.footnote)
                                .foregroundStyle(field.isPrimaryTitle ? Color.blue : .secondary)
                            CurioAppleDisclosureChevron()
                        }
                        .padding(.horizontal, 14)
                        .frame(height: 44)

                        if idx < existing.count - 1 {
                            Divider().padding(.leading, 48)
                        }
                    }
                }
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Color(.secondarySystemGroupedBackground))
                )
                .curioTutorialGradientOutline(true, shape: .roundedRect(14))
                .padding(.horizontal, 16)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("All Fields")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 20)

                VStack(spacing: 0) {
                    ForEach(Array(Self.catalogPreviewKinds.enumerated()), id: \.element.id) { idx, kind in
                        HStack(spacing: 12) {
                            Image(systemName: kind.symbolName)
                                .font(.body)
                                .foregroundStyle(.secondary)
                                .frame(width: 22)
                            Text(kind.displayName)
                                .font(.body)
                                .foregroundStyle(.primary)
                            Spacer()
                        }
                        .padding(.horizontal, 14)
                        .frame(height: 42)

                        if idx < Self.catalogPreviewKinds.count - 1 {
                            Divider().padding(.leading, 48)
                        }
                    }
                }
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Color(.secondarySystemGroupedBackground))
                )
                .padding(.horizontal, 16)
            }

            Spacer(minLength: 0)
        }
    }
}

private struct MobileTutorialBarcodeStudioStageView: View {
    let payload: String
    let isPadRegular: Bool
    let sideBySideFits: Bool

    var body: some View {
        VStack(spacing: 12) {
            MobileTutorialStageNavHeader(title: "Barcode Studio", trailingSymbol: "ellipsis")

            HStack(spacing: 0) {
                ForEach(["Scan", "Create", "Saved"], id: \.self) { label in
                    let selected = (label == "Create")
                    Text(label)
                        .font(.footnote.weight(selected ? .semibold : .medium))
                        .foregroundStyle(.primary)
                        .frame(maxWidth: .infinity)
                        .frame(height: 28)
                        .background {
                            if selected {
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .fill(Color(.tertiarySystemGroupedBackground))
                            }
                        }
                }
            }
            .padding(2)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(Color(.secondarySystemGroupedBackground))
            )
            .padding(.horizontal, 16)

            // Keep preview sections cleanly below the top tutorial callout card on iPhone.
            Spacer()
                .frame(height: isPadRegular ? 12 : 196)

            VStack(spacing: 14) {
                CurioBarcodePreviewCard(
                    payload: payload,
                    symbology: .qr,
                    qrCorrectionLevel: .medium,
                    displaySize: .compact,
                    showsActionRow: true
                )
                .curioTutorialGradientOutline(true, shape: .roundedRect(16))

                VStack(spacing: 0) {
                    tutorialStudioActionRow(icon: "barcode", title: "Save Barcode", tintBlue: true, showsChevron: false)
                    Divider().padding(.leading, 50)
                    tutorialStudioActionRow(icon: "note.text", title: "Save to Note", tintBlue: false, showsChevron: true)
                    Divider().padding(.leading, 50)
                    tutorialStudioActionRow(icon: "doc.text", title: "Save to Document", tintBlue: false, showsChevron: true)
                }
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Color(.secondarySystemGroupedBackground))
                )
                .curioTutorialGradientOutline(true, shape: .roundedRect(14))
            }
            .padding(.horizontal, 16)
            .frame(maxWidth: isPadRegular ? 470 : 540)
            .padding(.leading, sideBySideFits ? 372 : 0)
            .frame(maxWidth: .infinity, alignment: .center)

            Spacer(minLength: 16)
        }
        .background(Color(.systemGroupedBackground).ignoresSafeArea())
        .environment(\.colorScheme, .dark)
    }

    private func tutorialStudioActionRow(
        icon: String,
        title: String,
        tintBlue: Bool,
        showsChevron: Bool
    ) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.body.weight(.medium))
                .foregroundStyle(tintBlue ? Color.blue : Color.primary)
                .frame(width: 24)
            Text(title)
                .font(.body)
                .foregroundStyle(tintBlue ? Color.blue : Color.primary)
            Spacer()
            if showsChevron {
                CurioAppleDisclosureChevron()
            }
        }
        .padding(.horizontal, 14)
        .frame(height: 46)
    }
}

private struct MobileTutorialWebClipsPreviewView: View {
    @Environment(\.colorScheme) private var colorScheme

    private static let sampleClips: [(title: String, domain: String, linkedTo: String)] = [
        ("Dieter Rams: Ten Principles for Good Design", "vitsoe.com", "Linked to: Design Library"),
        ("Sourdough Hydration & Fermentation Timing", "kingarthurbaking.com", "Linked to: Home & Recipes"),
        ("Matter 1.4 Thread Border Router Guide", "csa-iot.org", "Linked to: Quick Notes")
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            MobileTutorialStageNavHeader(title: "Web Clips")

            Text("Saved Pages Preview")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 20)

            VStack(spacing: 0) {
                ForEach(Array(Self.sampleClips.enumerated()), id: \.offset) { idx, clip in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(clip.title)
                            .font(.body.weight(.medium))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                        Text("\(clip.domain)  ·  \(clip.linkedTo)")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)

                    if idx < Self.sampleClips.count - 1 {
                        Divider().padding(.leading, 14)
                    }
                }
            }
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color(.secondarySystemGroupedBackground))
            )
            .curioTutorialGradientOutline(true, shape: .roundedRect(14))
            .padding(.horizontal, 16)

            Text(
                CurioPrivacyPolicy.shared.isOfflineModeEnabled
                    ? "Offline Mode is on by default, so Web Clips stays paused until you enable online access in Settings → Privacy & Security."
                    : "Share any page from Safari using Save to Curio to capture it here and link it to your collections and notes."
            )
            .font(.footnote)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 20)

            Spacer(minLength: 0)
        }
    }
}

// MARK: - Moving Callout Overlay + Directional Pointer Caret + Spotlight Highlight (`CurioiOS`)

private struct MobileTutorialPointerCaret: Shape {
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

private struct MobileOnboardingTutorialCalloutOverlay: View {
    @Bindable var store: MobileWorkspaceStore
    let isPadRegular: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let steps = CurioTutorialStep.allSteps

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

    var body: some View {
        let dest = currentStep.destination
        let zone = isPadRegular ? dest.wideCalloutZone : dest.compactCalloutZone
        let pointer = isPadRegular ? dest.widePointerEdge : dest.compactPointerEdge

        ZStack(alignment: resolvedAlignment(for: zone)) {
            Color.clear
                .allowsHitTesting(false)

            MobileOnboardingTutorialFloatingCard(
                store: store,
                pointerEdge: pointer
            )
            .padding(.horizontal, isPadRegular ? 20 : 14)
            .padding(.top, topPadding(for: zone, destination: dest))
            .padding(.bottom, bottomPadding(for: zone, destination: dest))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(
            reduceMotion ? .easeInOut(duration: 0.16) : .spring(duration: 0.38, bounce: 0.0),
            value: currentIndex
        )
    }

    private func topPadding(for zone: CurioTutorialCalloutZone, destination: CurioTutorialDestination) -> CGFloat {
        switch zone {
        case .top, .topLeading, .topTrailing:
            if isPadRegular {
                return 58
            }
            return destination == .barcodeStudioPreview ? 54 : 52
        case .bottom, .bottomLeading, .bottomTrailing:
            return 0
        }
    }

    private func bottomPadding(for zone: CurioTutorialCalloutZone, destination: CurioTutorialDestination) -> CGFloat {
        switch zone {
        case .bottom, .bottomLeading, .bottomTrailing:
            if isPadRegular {
                return destination == .viewsAndCharts ? 18 : 22
            }
            if destination == .viewsAndCharts {
                return 54
            }
            return store.activeTutorialInlineStage == nil ? 58 : 16
        case .top, .topLeading, .topTrailing:
            return 0
        }
    }
}

// MARK: - iOS / iPadOS Moving Callout Card (`Skip`, `✕`, `Previous`, `Next` / `Done`)

public struct MobileOnboardingTutorialFloatingCard: View {
    @Bindable var store: MobileWorkspaceStore
    public var pointerEdge: CurioTutorialPointerEdge = .top

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.colorScheme) private var colorScheme

    private let steps = CurioTutorialStep.allSteps

    public init(
        store: MobileWorkspaceStore,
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
        let isPadRegular = (horizontalSizeClass == .regular)
        let cardFill = Color(.secondarySystemBackground)

        VStack(spacing: 0) {
            if pointerEdge == .top {
                MobileTutorialPointerCaret(edge: .top)
                    .fill(CurioTutorialGradientPalette.accentDotGradient)
                    .frame(width: 16, height: 8)
            }

            HStack(spacing: 0) {
                if pointerEdge == .leading {
                    MobileTutorialPointerCaret(edge: .leading)
                        .fill(CurioTutorialGradientPalette.accentDotGradient)
                        .frame(width: 8, height: 16)
                }

                cardBody(step: step, isPadRegular: isPadRegular, cardFill: cardFill)

                if pointerEdge == .trailing {
                    MobileTutorialPointerCaret(edge: .trailing)
                        .fill(CurioTutorialGradientPalette.accentDotGradient)
                        .frame(width: 8, height: 16)
                }
            }

            if pointerEdge == .bottom {
                MobileTutorialPointerCaret(edge: .bottom)
                    .fill(CurioTutorialGradientPalette.accentDotGradient)
                    .frame(width: 16, height: 8)
            }
        }
    }

    private func cardBody(step: CurioTutorialStep, isPadRegular: Bool, cardFill: Color) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text("\(step.stepNumber) of \(steps.count)")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color.blue)
                    .monospacedDigit()
                    .contentTransition(.numericText())

                Text("·")
                    .font(.footnote)
                    .foregroundStyle(.tertiary)

                Text(step.destination.focusTargetLabel)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                Spacer(minLength: 6)

                if !isLastStep {
                    Button("Skip") {
                        store.finishOnboardingTutorial()
                    }
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Color.blue)
                }

                Button {
                    store.finishOnboardingTutorial()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(.secondary)
                        .frame(width: 28, height: 28)
                        .background(Color(.tertiarySystemFill), in: Circle())
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close Tutorial")
            }

            VStack(alignment: .leading, spacing: 5) {
                Text(step.title)
                    .font(.headline)
                    .foregroundStyle(.primary)

                Text(step.summary)
                    .font(.subheadline)
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)

                Text(step.mobileHowTo)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .id(step.id)
            .transition(.opacity)

            Divider()
                .opacity(0.45)

            HStack(spacing: 10) {
                if currentIndex > 0 {
                    Button {
                        store.setOnboardingTutorialStep(currentIndex - 1)
                    } label: {
                        Text("Previous")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)
                            .padding(.horizontal, 14)
                            .frame(height: 36)
                            .background(Color(.tertiarySystemFill), in: Capsule(style: .continuous))
                    }
                    .buttonStyle(.plain)
                } else {
                    Color.clear
                        .frame(width: 72, height: 36)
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
                            .frame(width: isActive ? 16 : 6, height: 6)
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
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 18)
                        .frame(height: 36)
                        .background(Color.blue, in: Capsule(style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .frame(maxWidth: isPadRegular ? 364 : 440)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(.regularMaterial)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(cardFill.opacity(colorScheme == .dark ? 0.90 : 0.94))
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.primary.opacity(colorScheme == .dark ? 0.16 : 0.09), lineWidth: 0.85)
        )
        .shadow(color: .black.opacity(colorScheme == .dark ? 0.40 : 0.14), radius: 18, x: 0, y: 6)
    }
}

// MARK: - iOS / iPadOS Settings -> Minimalist `Help` Page

struct MobileHelpSettingsPage: View {
    @Bindable var store: MobileWorkspaceStore
    var onOpenQuickGuide: (() -> Void)? = nil

    @State private var expandedFAQIDs: Set<String> = []

    var body: some View {
        List {
            Section {
                Button {
                    DispatchQueue.main.async {
                        store.openOnboardingTutorial()
                    }
                } label: {
                    HStack {
                        Text("Run Tutorial")
                            .foregroundStyle(.primary)
                        Spacer()
                        CurioAppleDisclosureChevron()
                    }
                }
                .buttonStyle(CurioMobileInteractiveRowButtonStyle())

                if let onOpenQuickGuide {
                    Button {
                        onOpenQuickGuide()
                    } label: {
                        HStack {
                            Text("Quick Guide")
                                .foregroundStyle(.primary)
                            Spacer()
                            CurioAppleDisclosureChevron()
                        }
                    }
                    .buttonStyle(CurioMobileInteractiveRowButtonStyle())
                } else {
                    NavigationLink("Quick Guide") {
                        QuickGuideSettingsPage()
                    }
                }

                Button {
                    CurioMobileHelpActions.openExternalURL(CurioHelpResources.learnURL)
                } label: {
                    HStack {
                        Text("Learn")
                            .foregroundStyle(.primary)
                        Spacer()
                        Image(systemName: "arrow.up.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.tertiary)
                    }
                }
                .buttonStyle(CurioMobileInteractiveRowButtonStyle())

                Button {
                    CurioMobileHelpActions.openExternalURL(CurioHelpResources.documentationURL)
                } label: {
                    HStack {
                        Text("Documentation")
                            .foregroundStyle(.primary)
                        Spacer()
                        Image(systemName: "arrow.up.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.tertiary)
                    }
                }
                .buttonStyle(CurioMobileInteractiveRowButtonStyle())

                Button {
                    CurioMobileHelpActions.openSupportEmail(store: store)
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Contact")
                                .foregroundStyle(.primary)
                            Text(CurioHelpResources.supportEmail)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Image(systemName: "arrow.up.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.tertiary)
                    }
                }
                .buttonStyle(CurioMobileInteractiveRowButtonStyle())
                .contextMenu {
                    Button {
                        CurioMobileHelpActions.copySupportEmail(store: store)
                    } label: {
                        Label("Copy Email Address", systemImage: "doc.on.doc")
                    }
                }
            }

            Section {
                ForEach(CurioHelpFAQItem.allItems) { item in
                    DisclosureGroup(
                        isExpanded: Binding(
                            get: { expandedFAQIDs.contains(item.id) },
                            set: { expanded in
                                if expanded {
                                    expandedFAQIDs.insert(item.id)
                                } else {
                                    expandedFAQIDs.remove(item.id)
                                }
                            }
                        )
                    ) {
                        Text(item.answer)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .padding(.vertical, 2)
                    } label: {
                        Text(item.question)
                            .font(.subheadline)
                            .foregroundStyle(.primary)
                    }
                }
            } header: {
                CurioMobileSectionHeader("Common Questions")
            }
            .textCase(nil)
        }
        .listStyle(.insetGrouped)
        .curioMobileListEdgeBlur()
        .navigationTitle("Help")
        .navigationBarTitleDisplayMode(.inline)
    }
}
