import Observation
import SwiftUI
import TipKit

// MARK: - Progressive Interactive Guided Tour Step & Observable State

/// Five-step progressive interactive Guided Tour powered exclusively by native Apple `TipKit` `TipView` cards.
public enum CurioGuidedTourStep: Int, CaseIterable, Sendable, Equatable {
    case switchLayouts = 1
    case checkOffAndSummary = 2
    case linkedNotes = 3
    case noteCanvas = 4
    case barcodeStudio = 5

    public var next: CurioGuidedTourStep? {
        CurioGuidedTourStep(rawValue: rawValue + 1)
    }
}

@Observable
@MainActor
public final class CurioGuidedTourState {
    public static let shared = CurioGuidedTourState()

    public var activeStep: CurioGuidedTourStep?
    public var sessionGeneration: Int = 0

    private init() {}
}

// MARK: - Native Apple TipKit Configuration & Eligibility Coordinator

/// Lightweight, HIG-compliant `TipKit` coordinator for Curio across macOS, iOS, and iPadOS.
///
/// Following Apple's Human Interface Guidelines (*Offering Help*), Curio defines quiet,
/// single-card native `TipKit` tips sequenced via `TipGroup(.ordered)`—never multi-step `[1/2]` mini-tours,
/// never category quizzes, never modal-sheet banners, and never more than one tip on screen at once:
/// 1. ``CurioHomeGettingStartedTip`` — Shown on Home / Sidebar only when the user skipped the
///    first-launch Welcome sheet without opening *Getting Started*.
/// 2. ``CurioCollectionLayoutsTip`` — Shown once inside a collection workspace to highlight
///    switching between List, Gallery, Table, Kanban, and Calendar views.
/// 3. ``CurioBarcodeQuickScanTip`` — Ordered after ``CurioCollectionLayoutsTip`` via `TipGroup(.ordered)`
///    and only eligible after the user interacts with a collection without yet opening Barcode Studio.
/// 4. ``CurioStorageAndReceiptScanTip`` — Ordered third inside the collection `TipGroup(.ordered)`
///    to quietly introduce on-device Receipt/PDF field extraction and printable Avery QR box labels.
@MainActor
public enum CurioTipKitCoordinator {
    private static let hasUsedSyncServiceDefaultsKey = "curio.tipkit.hasUsedSyncService.v1"
    private static var didConfigure = false
    private static var lastOnboardingVisible = false
    private static var lastWalkthroughActive = false
    private static var lastHasCompletedOnboarding = false
    private static var lastDidSkipGettingStarted = false

    /// Configures Apple's native `TipKit` datastore once per process launch.
    public static func configureIfNeeded(resetForTesting: Bool = false) {
        if resetForTesting {
            UserDefaults.standard.removeObject(forKey: hasUsedSyncServiceDefaultsKey)
            CurioHomeSyncStatusTip.hasUsedSyncService = false
            CurioHomeSyncStatusTip.isHomeReadyForSyncTip = false
            CurioGuidedTourState.shared.activeStep = nil
            syncGuidedTourStepParameters(activeStep: nil)
        }
        if resetForTesting && !didConfigure {
            try? Tips.resetDatastore()
        }
        guard !didConfigure else { return }
        do {
            try Tips.configure([
                .displayFrequency(.immediate)
            ])
            didConfigure = true
        } catch {
            // Safe fallback in unit test or preview contexts where TipKit was already configured.
            didConfigure = true
        }
    }

    public static var activeGuidedTourStep: CurioGuidedTourStep? {
        CurioGuidedTourState.shared.activeStep
    }

    public static var isGuidedTourActive: Bool {
        CurioGuidedTourState.shared.activeStep != nil
    }

    private static func syncGuidedTourStepParameters(activeStep: CurioGuidedTourStep?) {
        CurioGuidedTourLayoutsTip.isActiveStep = (activeStep == .switchLayouts)
        CurioGuidedTourCheckOffTip.isActiveStep = (activeStep == .checkOffAndSummary)
        CurioGuidedTourLinkedNotesTip.isActiveStep = (activeStep == .linkedNotes)
        CurioGuidedTourNoteCanvasTip.isActiveStep = (activeStep == .noteCanvas)
        CurioGuidedTourBarcodeStudioTip.isActiveStep = (activeStep == .barcodeStudio)
    }

    /// Starts the 5-step interactive Guided Tour powered exclusively by native `TipView` surfaces.
    public static func startGuidedTour() {
        configureIfNeeded()
        lastHasCompletedOnboarding = true
        lastOnboardingVisible = false
        lastDidSkipGettingStarted = false
        CurioHomeGettingStartedTip.isEligible = false
        CurioHomeGettingStartedTip().invalidate(reason: .actionPerformed)

        // Pause passive discovery tips while the explicit Guided Tour is active so never >1 tip appears.
        CurioCollectionLayoutsTip.isPostOnboardingReady = false
        CurioBarcodeQuickScanTip.isPostOnboardingReady = false
        CurioStorageAndReceiptScanTip.isPostOnboardingReady = false
        CurioHomeSyncStatusTip.isPostOnboardingReady = false

        CurioGuidedTourState.shared.sessionGeneration &+= 1
        CurioGuidedTourState.shared.activeStep = .switchLayouts
        syncGuidedTourStepParameters(activeStep: .switchLayouts)

        Task { @MainActor in
            if #available(iOS 26.0, macOS 26.0, *) {
                await CurioGuidedTourLayoutsTip().resetEligibility()
                await CurioGuidedTourCheckOffTip().resetEligibility()
                await CurioGuidedTourLinkedNotesTip().resetEligibility()
                await CurioGuidedTourNoteCanvasTip().resetEligibility()
                await CurioGuidedTourBarcodeStudioTip().resetEligibility()
            }
            syncGuidedTourStepParameters(activeStep: CurioGuidedTourState.shared.activeStep)
        }
    }

    /// Advances the active Guided Tour from `step` (if currently on `step`) to the next interactive step.
    public static func advanceGuidedTour(from step: CurioGuidedTourStep) {
        configureIfNeeded()
        guard CurioGuidedTourState.shared.activeStep == step else { return }
        if let nextStep = step.next {
            CurioGuidedTourState.shared.activeStep = nextStep
            syncGuidedTourStepParameters(activeStep: nextStep)
        } else {
            endGuidedTour(completed: true)
        }
    }

    /// Ends the interactive Guided Tour at any point (via "End Tour", native `x` close, or completing Step 5).
    public static func endGuidedTour(completed: Bool = false) {
        configureIfNeeded()
        let wasActive = CurioGuidedTourState.shared.activeStep != nil
        CurioGuidedTourState.shared.activeStep = nil
        syncGuidedTourStepParameters(activeStep: nil)

        if completed {
            CurioCollectionLayoutsTip().invalidate(reason: .actionPerformed)
            CurioBarcodeQuickScanTip().invalidate(reason: .actionPerformed)
        }

        if wasActive {
            let canShowContextualTips = lastHasCompletedOnboarding && !lastOnboardingVisible && !lastWalkthroughActive
            CurioCollectionLayoutsTip.isPostOnboardingReady = canShowContextualTips
            CurioBarcodeQuickScanTip.isPostOnboardingReady = canShowContextualTips
            CurioStorageAndReceiptScanTip.isPostOnboardingReady = canShowContextualTips
            CurioHomeSyncStatusTip.isPostOnboardingReady = canShowContextualTips
        }
    }

    /// Synchronizes onboarding state into TipKit `@Parameter` rules so contextual tips never
    /// compete with the Welcome sheet or an active spotlight walkthrough.
    public static func syncEligibility(
        isOnboardingVisible: Bool,
        isWalkthroughActive: Bool = false,
        hasCompletedOnboarding: Bool,
        didSkipGettingStarted: Bool = false,
        hasGettingStartedCollection: Bool = true
    ) {
        configureIfNeeded()

        lastOnboardingVisible = isOnboardingVisible
        lastWalkthroughActive = isWalkthroughActive
        lastHasCompletedOnboarding = hasCompletedOnboarding
        lastDidSkipGettingStarted = didSkipGettingStarted

        if isOnboardingVisible && CurioGuidedTourState.shared.activeStep != nil {
            CurioGuidedTourState.shared.activeStep = nil
            syncGuidedTourStepParameters(activeStep: nil)
        }

        let tourActive = CurioGuidedTourState.shared.activeStep != nil
        let canShowContextualTips = hasCompletedOnboarding && !isOnboardingVisible && !isWalkthroughActive && !tourActive

        CurioHomeGettingStartedTip.isEligible =
            canShowContextualTips && didSkipGettingStarted && hasGettingStartedCollection
        CurioCollectionLayoutsTip.isPostOnboardingReady = canShowContextualTips
        CurioBarcodeQuickScanTip.isPostOnboardingReady = canShowContextualTips
        CurioStorageAndReceiptScanTip.isPostOnboardingReady = canShowContextualTips
        CurioHomeSyncStatusTip.isPostOnboardingReady = canShowContextualTips
        CurioHomeSyncStatusTip.hasUsedSyncService =
            UserDefaults.standard.bool(forKey: hasUsedSyncServiceDefaultsKey)
    }

    // MARK: - Organic Feature Discovery Invalidations (HIG: Never Explain What Was Already Used)

    /// Invalidates the Home *Getting Started* tip once the user opens *Getting Started* or starts a walkthrough.
    public static func markGettingStartedOpened() {
        configureIfNeeded()
        lastDidSkipGettingStarted = false
        CurioHomeGettingStartedTip.isEligible = false
        CurioHomeGettingStartedTip().invalidate(reason: .actionPerformed)
    }

    /// Invalidates the collection layouts tip as soon as the user switches layouts organically,
    /// and advances Step 1 of the Guided Tour if active.
    public static func markViewSwitcherUsed() {
        configureIfNeeded()
        CurioCollectionLayoutsTip().invalidate(reason: .actionPerformed)
        CurioBarcodeQuickScanTip.hasInteractedWithCollection = true
        CurioStorageAndReceiptScanTip.hasInteractedWithCollection = true
        if CurioGuidedTourState.shared.activeStep == .switchLayouts {
            advanceGuidedTour(from: .switchLayouts)
        }
    }

    /// Records that the user added or edited a collection item, advancing Step 2 of the Guided Tour if active.
    public static func markAddItemUsed() {
        configureIfNeeded()
        CurioBarcodeQuickScanTip.hasInteractedWithCollection = true
        CurioStorageAndReceiptScanTip.hasInteractedWithCollection = true
        if CurioGuidedTourState.shared.activeStep == .checkOffAndSummary {
            advanceGuidedTour(from: .checkOffAndSummary)
        }
    }

    /// Records that the user created or opened a linked note, advancing Step 3 of the Guided Tour if active.
    public static func markNoteLinkUsed() {
        configureIfNeeded()
        CurioBarcodeQuickScanTip.hasInteractedWithCollection = true
        CurioStorageAndReceiptScanTip.hasInteractedWithCollection = true
        if CurioGuidedTourState.shared.activeStep == .linkedNotes {
            advanceGuidedTour(from: .linkedNotes)
        }
    }

    /// Resets post-Welcome collection interaction state when replaying the Welcome sheet.
    public static func resetPostWelcomeInteractionState() {
        configureIfNeeded()
        CurioBarcodeQuickScanTip.hasInteractedWithCollection = false
        CurioStorageAndReceiptScanTip.hasInteractedWithCollection = false
    }

    /// Invalidates the Barcode Studio discovery tip immediately when the user opens Barcode Studio organically,
    /// and advances Step 4 (or Step 3) of the Guided Tour straight to Step 5 inside Barcode Studio.
    public static func markBarcodeStudioUsed() {
        configureIfNeeded()
        CurioBarcodeQuickScanTip().invalidate(reason: .actionPerformed)
        if CurioGuidedTourState.shared.activeStep == .noteCanvas || CurioGuidedTourState.shared.activeStep == .linkedNotes {
            CurioGuidedTourState.shared.activeStep = .barcodeStudio
            syncGuidedTourStepParameters(activeStep: .barcodeStudio)
        }
    }

    /// Invalidates the Storage / Receipt Scan discovery tip once the user opens Storage & QR Labels or runs Receipt Scan.
    public static func markSpatialStorageOrReceiptScanUsed() {
        configureIfNeeded()
        CurioStorageAndReceiptScanTip().invalidate(reason: .actionPerformed)
    }

    /// Records that the user has interacted with Curio's Sync service so the Home Sync Status tip
    /// displays once they return to the Home page.
    public static func markSyncServiceUsed() {
        configureIfNeeded()
        UserDefaults.standard.set(true, forKey: hasUsedSyncServiceDefaultsKey)
        CurioHomeSyncStatusTip.hasUsedSyncService = true
    }

    /// Marks whether the Home page is currently visible without the Sync sheet covering it,
    /// ensuring the Sync Status popover tip appears once the user returns to Home.
    public static func setHomeSyncTipSurfaceReady(_ ready: Bool) {
        configureIfNeeded()
        CurioHomeSyncStatusTip.isHomeReadyForSyncTip = ready
    }

    /// Invalidates the Home Sync Status tip after the user inspects the Home Sync Status icon.
    public static func markHomeSyncStatusTipDismissed() {
        configureIfNeeded()
        CurioHomeSyncStatusTip().invalidate(reason: .actionPerformed)
    }

    /// Resets all native `TipKit` tips so they can become eligible again when requested from Settings -> Help.
    public static func resetAllTips(
        hasCompletedOnboarding: Bool? = nil,
        didSkipGettingStarted: Bool? = nil,
        hasGettingStartedCollection: Bool = true
    ) {
        if !didConfigure {
            try? Tips.resetDatastore()
        }
        configureIfNeeded()

        let completed = hasCompletedOnboarding ?? lastHasCompletedOnboarding
        let skipped = didSkipGettingStarted ?? lastDidSkipGettingStarted
        if let didSkipGettingStarted {
            lastDidSkipGettingStarted = didSkipGettingStarted
        }
        let canShow = completed && !lastOnboardingVisible && !lastWalkthroughActive

        CurioGuidedTourState.shared.activeStep = nil
        syncGuidedTourStepParameters(activeStep: nil)
        CurioBarcodeQuickScanTip.hasInteractedWithCollection = false
        CurioStorageAndReceiptScanTip.hasInteractedWithCollection = false
        CurioHomeGettingStartedTip.isEligible = canShow && skipped && hasGettingStartedCollection
        CurioCollectionLayoutsTip.isPostOnboardingReady = canShow
        CurioBarcodeQuickScanTip.isPostOnboardingReady = canShow
        CurioStorageAndReceiptScanTip.isPostOnboardingReady = canShow

        Task { @MainActor in
            if #available(iOS 26.0, macOS 26.0, *) {
                await CurioHomeGettingStartedTip().resetEligibility()
                await CurioCollectionLayoutsTip().resetEligibility()
                await CurioBarcodeQuickScanTip().resetEligibility()
                await CurioStorageAndReceiptScanTip().resetEligibility()
                await CurioHomeSyncStatusTip().resetEligibility()
                await CurioGuidedTourLayoutsTip().resetEligibility()
                await CurioGuidedTourCheckOffTip().resetEligibility()
                await CurioGuidedTourLinkedNotesTip().resetEligibility()
                await CurioGuidedTourNoteCanvasTip().resetEligibility()
                await CurioGuidedTourBarcodeStudioTip().resetEligibility()
            } else {
                try? Tips.resetDatastore()
            }

            CurioHomeGettingStartedTip.isEligible = canShow && skipped && hasGettingStartedCollection
            CurioCollectionLayoutsTip.isPostOnboardingReady = canShow
            CurioBarcodeQuickScanTip.isPostOnboardingReady = canShow
            CurioStorageAndReceiptScanTip.isPostOnboardingReady = canShow
            CurioHomeSyncStatusTip.isPostOnboardingReady = canShow
            CurioHomeSyncStatusTip.hasUsedSyncService =
                UserDefaults.standard.bool(forKey: hasUsedSyncServiceDefaultsKey)
        }
    }
}

// MARK: - 1. Home / Sidebar Getting Started Tip (Only When Welcome Was Skipped)

public struct CurioHomeGettingStartedTip: Tip {
    public static let openGettingStartedActionID = "curio.tip.action.openGettingStarted"
    public static let startGuidedTourActionID = "curio.tip.action.startGuidedTour"

    @Parameter
    public static var isEligible: Bool = false

    public init() {}

    public var id: String { "curio.tip.home.gettingStarted.v3" }

    public var title: Text {
        Text("Getting Started Guide")
    }

    public var message: Text? {
        Text("Explore 5 short interactive items in your library or take a hands-on guided tour across collection layouts, notes, and barcodes.")
    }

    public var image: Image? {
        Image(systemName: "sparkles")
    }

    public var actions: [Action] {
        Action(id: Self.openGettingStartedActionID, title: "Open Getting Started")
        Action(id: Self.startGuidedTourActionID, title: "Start Guided Tour")
    }

    public var rules: [Rule] {
        #Rule(Self.$isEligible) { $0 == true }
    }

    public var options: [TipOption] {
        Tips.MaxDisplayCount(2)
    }
}

// MARK: - 2. Collection Layouts Tip (Shown Once Inside a Collection)

public struct CurioCollectionLayoutsTip: Tip {
    @Parameter
    public static var isPostOnboardingReady: Bool = false

    public init() {}

    public var id: String { "curio.tip.collection.layouts.v3" }

    public var title: Text {
        Text("Switch Collection Layouts")
    }

    public var message: Text? {
        Text("View the same items as a list, gallery, table, kanban board, or calendar without duplicating data.")
    }

    public var image: Image? {
        Image(systemName: "rectangle.3.group")
    }

    public var rules: [Rule] {
        #Rule(Self.$isPostOnboardingReady) { $0 == true }
    }

    public var options: [TipOption] {
        Tips.MaxDisplayCount(1)
    }
}

// MARK: - 3. Barcode Quick Scan Tip (Sequenced After Layouts + First Interaction)

public struct CurioBarcodeQuickScanTip: Tip {
    public static let openStudioActionID = "curio.tip.action.openBarcodeStudio"

    @Parameter
    public static var isPostOnboardingReady: Bool = false

    @Parameter
    public static var hasInteractedWithCollection: Bool = false

    public init() {}

    public var id: String { "curio.tip.collection.barcodeQuickScan.v3" }

    public var title: Text {
        Text("Scan Barcodes & QR Codes")
    }

    public var message: Text? {
        Text("Catalog books, gear, or packages in seconds by scanning ISBN, UPC, or QR codes with your camera.")
    }

    public var image: Image? {
        Image(systemName: "barcode.viewfinder")
    }

    public var actions: [Action] {
        Action(id: Self.openStudioActionID, title: "Open Barcode Studio")
    }

    public var rules: [Rule] {
        #Rule(Self.$isPostOnboardingReady) { $0 == true }
        #Rule(Self.$hasInteractedWithCollection) { $0 == true }
    }

    public var options: [TipOption] {
        Tips.MaxDisplayCount(1)
    }
}

// MARK: - 4. Receipts, Searchable PDFs & QR Box Labels Tip (Sequenced 3rd in Ordered TipGroup)

public struct CurioStorageAndReceiptScanTip: Tip {
    @Parameter
    public static var isPostOnboardingReady: Bool = false

    @Parameter
    public static var hasInteractedWithCollection: Bool = false

    public init() {}

    public var id: String { "curio.tip.collection.storageAndReceipts.v1" }

    public var title: Text {
        Text("Receipts, PDFs & QR Box Labels")
    }

    public var message: Text? {
        Text("Auto-fill items from receipt photos on-device, attach searchable PDFs, or map Room → Shelf → Box bins with printable Avery QR labels.")
    }

    public var image: Image? {
        Image(systemName: "archivebox.circle")
    }

    public var rules: [Rule] {
        #Rule(Self.$isPostOnboardingReady) { $0 == true }
        #Rule(Self.$hasInteractedWithCollection) { $0 == true }
    }

    public var options: [TipOption] {
        Tips.MaxDisplayCount(1)
    }
}

// MARK: - 5. Home Sync Status Indicator Tip (Shown Once Back on Home After First Using Sync)

public struct CurioHomeSyncStatusTip: Tip {
    @Parameter
    public static var isPostOnboardingReady: Bool = false

    @Parameter
    public static var hasUsedSyncService: Bool = false

    @Parameter
    public static var isHomeReadyForSyncTip: Bool = false

    public init() {}

    public var id: String { "curio.tip.home.syncStatus.v1" }

    public var title: Text {
        Text("Sync Status at a Glance")
    }

    public var message: Text? {
        Text("Green means sync is active, grey means not syncing, and red alerts you to a sync issue. Select this icon anytime to check your sync status.")
    }

    public var image: Image? {
        Image(systemName: "arrow.triangle.2.circlepath")
    }

    public var rules: [Rule] {
        #Rule(Self.$isPostOnboardingReady) { $0 == true }
        #Rule(Self.$hasUsedSyncService) { $0 == true }
        #Rule(Self.$isHomeReadyForSyncTip) { $0 == true }
    }

    public var options: [TipOption] {
        Tips.MaxDisplayCount(1)
    }
}

// MARK: - 6. Progressive 5-Step Interactive Guided Tour Native TipKit Tips

public enum CurioGuidedTourTipActionID {
    public static let tryLayout = "curio.guidedTour.action.tryLayout"
    public static let tryCheckOff = "curio.guidedTour.action.tryCheckOff"
    public static let openLinkedNote = "curio.guidedTour.action.openLinkedNote"
    public static let openBarcodeStudio = "curio.guidedTour.action.openBarcodeStudio"
    public static let finishTour = "curio.guidedTour.action.finishTour"
    public static let endTour = "curio.guidedTour.action.endTour"
}

public struct CurioGuidedTourLayoutsTip: Tip {
    @Parameter
    public static var isActiveStep: Bool = false

    public init() {}

    public var id: String { "curio.tip.guidedTour.step1.layouts.v1" }

    public var title: Text {
        Text("Step 1 of 5 · Switch Collection Views")
    }

    public var message: Text? {
        Text("Switch between List, Gallery, Table, Kanban, or Calendar in the toolbar—or try flipping layouts live below without duplicating items.")
    }

    public var image: Image? {
        Image(systemName: "rectangle.3.group")
    }

    public var actions: [Action] {
        Action(id: CurioGuidedTourTipActionID.tryLayout, title: "Try Gallery View")
        Action(id: CurioGuidedTourTipActionID.endTour, title: "End Tour")
    }

    public var rules: [Rule] {
        #Rule(Self.$isActiveStep) { $0 == true }
    }
}

public struct CurioGuidedTourCheckOffTip: Tip {
    @Parameter
    public static var isActiveStep: Bool = false

    public init() {}

    public var id: String { "curio.tip.guidedTour.step2.checkOff.v1" }

    public var title: Text {
        Text("Step 2 of 5 · Check Off & Live Summary")
    }

    public var message: Text? {
        Text("Toggle any item's Tried It checkbox (or add and edit fields) to watch the live Summary ribbon recalculate automatically.")
    }

    public var image: Image? {
        Image(systemName: "checkmark.circle")
    }

    public var actions: [Action] {
        Action(id: CurioGuidedTourTipActionID.tryCheckOff, title: "Check Off Starter Item")
        Action(id: CurioGuidedTourTipActionID.endTour, title: "End Tour")
    }

    public var rules: [Rule] {
        #Rule(Self.$isActiveStep) { $0 == true }
    }
}

public struct CurioGuidedTourLinkedNotesTip: Tip {
    @Parameter
    public static var isActiveStep: Bool = false

    public init() {}

    public var id: String { "curio.tip.guidedTour.step3.linkedNotes.v1" }

    public var title: Text {
        Text("Step 3 of 5 · Connected Notes & [[ Backlinks")
    }

    public var message: Text? {
        Text("Collection entries link bi-directionally with Markdown notes via [[ mentions. Open the linked Welcome Note to explore the writing canvas.")
    }

    public var image: Image? {
        Image(systemName: "note.text")
    }

    public var actions: [Action] {
        Action(id: CurioGuidedTourTipActionID.openLinkedNote, title: "Open Linked Note")
        Action(id: CurioGuidedTourTipActionID.endTour, title: "End Tour")
    }

    public var rules: [Rule] {
        #Rule(Self.$isActiveStep) { $0 == true }
    }
}

public struct CurioGuidedTourNoteCanvasTip: Tip {
    @Parameter
    public static var isActiveStep: Bool = false

    public init() {}

    public var id: String { "curio.tip.guidedTour.step4.noteCanvas.v1" }

    public var title: Text {
        Text("Step 4 of 5 · Markdown Canvas & QR Deep Links")
    }

    public var message: Text? {
        Text("Write Markdown, checklists, and [[ item links—then open Barcode Studio to generate a scannable QR deep link for any entry or storage bin.")
    }

    public var image: Image? {
        Image(systemName: "qrcode")
    }

    public var actions: [Action] {
        Action(id: CurioGuidedTourTipActionID.openBarcodeStudio, title: "Open Barcode Studio")
        Action(id: CurioGuidedTourTipActionID.endTour, title: "End Tour")
    }

    public var rules: [Rule] {
        #Rule(Self.$isActiveStep) { $0 == true }
    }
}

public struct CurioGuidedTourBarcodeStudioTip: Tip {
    @Parameter
    public static var isActiveStep: Bool = false

    public init() {}

    public var id: String { "curio.tip.guidedTour.step5.barcodeStudio.v1" }

    public var title: Text {
        Text("Step 5 of 5 · Scan & Create Barcodes")
    }

    public var message: Text? {
        Text("Generate printable QR deep links, Wi-Fi codes, and Avery box labels—or switch to Scan to catalog books, gear, and receipts by camera.")
    }

    public var image: Image? {
        Image(systemName: "barcode.viewfinder")
    }

    public var actions: [Action] {
        Action(id: CurioGuidedTourTipActionID.finishTour, title: "Finish Guided Tour")
    }

    public var rules: [Rule] {
        #Rule(Self.$isActiveStep) { $0 == true }
    }
}

// MARK: - Native SwiftUI TipView Embeds (Zero Custom Chrome)

/// Native `TipView` for ``CurioHomeGettingStartedTip`` on macOS or iOS Home `List`.
public struct CurioNativeHomeGettingStartedTipView: View {
    private let tip = CurioHomeGettingStartedTip()
    private let onOpenGettingStarted: () -> Void
    private let onStartGuidedTour: (() -> Void)?

    public init(
        onOpenGettingStarted: @escaping () -> Void,
        onStartGuidedTour: (() -> Void)? = nil
    ) {
        self.onOpenGettingStarted = onOpenGettingStarted
        self.onStartGuidedTour = onStartGuidedTour
    }

    public var body: some View {
        TipView(tip) { action in
            if action.id == CurioHomeGettingStartedTip.openGettingStartedActionID {
                CurioTipKitCoordinator.markGettingStartedOpened()
                onOpenGettingStarted()
            } else if action.id == CurioHomeGettingStartedTip.startGuidedTourActionID {
                CurioTipKitCoordinator.markGettingStartedOpened()
                if let onStartGuidedTour {
                    onStartGuidedTour()
                } else {
                    onOpenGettingStarted()
                    CurioTipKitCoordinator.startGuidedTour()
                }
            }
        }
    }
}

private struct CurioGuidedTourSingleStepTipView<T: Tip>: View {
    let tip: T
    let step: CurioGuidedTourStep
    let generation: Int
    let onPrimaryAction: () -> Void

    var body: some View {
        TipView(tip) { action in
            if action.id == CurioGuidedTourTipActionID.endTour {
                CurioTipKitCoordinator.endGuidedTour(completed: false)
            } else {
                onPrimaryAction()
            }
        }
        .task(id: "\(step.rawValue)-\(generation)") {
            for await status in tip.statusUpdates {
                if case .invalidated(let reason) = status, reason == .tipClosed {
                    CurioTipKitCoordinator.endGuidedTour(completed: false)
                    break
                }
            }
        }
    }
}

/// Native ordered `TipGroup` (`CurioCollectionLayoutsTip` -> `CurioBarcodeQuickScanTip` -> `CurioStorageAndReceiptScanTip`)
/// rendered via Apple's standard `TipView`, seamlessly elevating to the active Guided Tour `TipView` when running.
public struct CurioNativeCollectionTipGroupView: View {
    private let insets: EdgeInsets
    private let onOpenBarcodeStudio: () -> Void
    private let onTrySwitchLayout: (() -> Void)?
    private let onTryCheckOffStarterItem: (() -> Void)?
    private let onOpenLinkedWelcomeNote: (() -> Void)?
    private let onOpenBarcodeStudioForTour: (() -> Void)?

    private var tourState = CurioGuidedTourState.shared

    @State private var tipGroup = TipGroup(.ordered) {
        CurioCollectionLayoutsTip()
        CurioBarcodeQuickScanTip()
        CurioStorageAndReceiptScanTip()
    }

    public init(
        insets: EdgeInsets = EdgeInsets(),
        onOpenBarcodeStudio: @escaping () -> Void,
        onTrySwitchLayout: (() -> Void)? = nil,
        onTryCheckOffStarterItem: (() -> Void)? = nil,
        onOpenLinkedWelcomeNote: (() -> Void)? = nil,
        onOpenBarcodeStudioForTour: (() -> Void)? = nil
    ) {
        self.insets = insets
        self.onOpenBarcodeStudio = onOpenBarcodeStudio
        self.onTrySwitchLayout = onTrySwitchLayout
        self.onTryCheckOffStarterItem = onTryCheckOffStarterItem
        self.onOpenLinkedWelcomeNote = onOpenLinkedWelcomeNote
        self.onOpenBarcodeStudioForTour = onOpenBarcodeStudioForTour
    }

    public var body: some View {
        if let activeStep = tourState.activeStep, activeStep != .barcodeStudio {
            guidedCollectionTipView(for: activeStep)
                .padding(insets)
        } else if let currentTip = tipGroup.currentTip {
            TipView(currentTip) { action in
                if action.id == CurioBarcodeQuickScanTip.openStudioActionID {
                    CurioTipKitCoordinator.markBarcodeStudioUsed()
                    onOpenBarcodeStudio()
                }
            }
            .padding(insets)
        }
    }

    @ViewBuilder
    private func guidedCollectionTipView(for step: CurioGuidedTourStep) -> some View {
        switch step {
        case .switchLayouts:
            CurioGuidedTourSingleStepTipView(
                tip: CurioGuidedTourLayoutsTip(),
                step: .switchLayouts,
                generation: tourState.sessionGeneration
            ) {
                onTrySwitchLayout?()
                CurioTipKitCoordinator.advanceGuidedTour(from: .switchLayouts)
            }
        case .checkOffAndSummary:
            CurioGuidedTourSingleStepTipView(
                tip: CurioGuidedTourCheckOffTip(),
                step: .checkOffAndSummary,
                generation: tourState.sessionGeneration
            ) {
                onTryCheckOffStarterItem?()
                CurioTipKitCoordinator.advanceGuidedTour(from: .checkOffAndSummary)
            }
        case .linkedNotes:
            CurioGuidedTourSingleStepTipView(
                tip: CurioGuidedTourLinkedNotesTip(),
                step: .linkedNotes,
                generation: tourState.sessionGeneration
            ) {
                CurioTipKitCoordinator.advanceGuidedTour(from: .linkedNotes)
                onOpenLinkedWelcomeNote?()
            }
        case .noteCanvas:
            CurioGuidedTourSingleStepTipView(
                tip: CurioGuidedTourNoteCanvasTip(),
                step: .noteCanvas,
                generation: tourState.sessionGeneration
            ) {
                CurioTipKitCoordinator.advanceGuidedTour(from: .noteCanvas)
                if let onOpenBarcodeStudioForTour {
                    onOpenBarcodeStudioForTour()
                } else {
                    onOpenBarcodeStudio()
                }
            }
        case .barcodeStudio:
            EmptyView()
        }
    }
}

/// Native ordered `TipGroup` row for SwiftUI `List` containers on iOS/iPadOS.
/// Emits zero rows and zero sections when no tip is currently eligible.
public struct CurioNativeCollectionTipListRow: View {
    private let onOpenBarcodeStudio: () -> Void
    private let onTrySwitchLayout: (() -> Void)?
    private let onTryCheckOffStarterItem: (() -> Void)?
    private let onOpenLinkedWelcomeNote: (() -> Void)?
    private let onOpenBarcodeStudioForTour: (() -> Void)?

    private var tourState = CurioGuidedTourState.shared

    @State private var tipGroup = TipGroup(.ordered) {
        CurioCollectionLayoutsTip()
        CurioBarcodeQuickScanTip()
        CurioStorageAndReceiptScanTip()
    }

    public init(
        onOpenBarcodeStudio: @escaping () -> Void,
        onTrySwitchLayout: (() -> Void)? = nil,
        onTryCheckOffStarterItem: (() -> Void)? = nil,
        onOpenLinkedWelcomeNote: (() -> Void)? = nil,
        onOpenBarcodeStudioForTour: (() -> Void)? = nil
    ) {
        self.onOpenBarcodeStudio = onOpenBarcodeStudio
        self.onTrySwitchLayout = onTrySwitchLayout
        self.onTryCheckOffStarterItem = onTryCheckOffStarterItem
        self.onOpenLinkedWelcomeNote = onOpenLinkedWelcomeNote
        self.onOpenBarcodeStudioForTour = onOpenBarcodeStudioForTour
    }

    public var body: some View {
        Group {
            if let activeStep = tourState.activeStep, activeStep != .barcodeStudio {
                switch activeStep {
                case .switchLayouts:
                    CurioGuidedTourSingleStepTipView(
                        tip: CurioGuidedTourLayoutsTip(),
                        step: .switchLayouts,
                        generation: tourState.sessionGeneration
                    ) {
                        onTrySwitchLayout?()
                        CurioTipKitCoordinator.advanceGuidedTour(from: .switchLayouts)
                    }
                case .checkOffAndSummary:
                    CurioGuidedTourSingleStepTipView(
                        tip: CurioGuidedTourCheckOffTip(),
                        step: .checkOffAndSummary,
                        generation: tourState.sessionGeneration
                    ) {
                        onTryCheckOffStarterItem?()
                        CurioTipKitCoordinator.advanceGuidedTour(from: .checkOffAndSummary)
                    }
                case .linkedNotes:
                    CurioGuidedTourSingleStepTipView(
                        tip: CurioGuidedTourLinkedNotesTip(),
                        step: .linkedNotes,
                        generation: tourState.sessionGeneration
                    ) {
                        CurioTipKitCoordinator.advanceGuidedTour(from: .linkedNotes)
                        onOpenLinkedWelcomeNote?()
                    }
                case .noteCanvas:
                    CurioGuidedTourSingleStepTipView(
                        tip: CurioGuidedTourNoteCanvasTip(),
                        step: .noteCanvas,
                        generation: tourState.sessionGeneration
                    ) {
                        CurioTipKitCoordinator.advanceGuidedTour(from: .noteCanvas)
                        if let onOpenBarcodeStudioForTour {
                            onOpenBarcodeStudioForTour()
                        } else {
                            onOpenBarcodeStudio()
                        }
                    }
                case .barcodeStudio:
                    EmptyView()
                }
            } else {
                TipView(tipGroup.currentTip) { action in
                    if action.id == CurioBarcodeQuickScanTip.openStudioActionID {
                        CurioTipKitCoordinator.markBarcodeStudioUsed()
                        onOpenBarcodeStudio()
                    }
                }
            }
        }
        .listRowInsets(EdgeInsets())
        .listRowBackground(Color.clear)
    }
}

/// Native `TipView` embedded at the top of the Markdown Note Canvas during Step 4 of the Guided Tour.
public struct CurioNativeGuidedTourNoteCanvasTipView: View {
    private let insets: EdgeInsets
    private let onOpenBarcodeStudio: () -> Void
    private var tourState = CurioGuidedTourState.shared

    public init(
        insets: EdgeInsets = EdgeInsets(),
        onOpenBarcodeStudio: @escaping () -> Void
    ) {
        self.insets = insets
        self.onOpenBarcodeStudio = onOpenBarcodeStudio
    }

    public var body: some View {
        if tourState.activeStep == .noteCanvas {
            CurioGuidedTourSingleStepTipView(
                tip: CurioGuidedTourNoteCanvasTip(),
                step: .noteCanvas,
                generation: tourState.sessionGeneration
            ) {
                CurioTipKitCoordinator.advanceGuidedTour(from: .noteCanvas)
                onOpenBarcodeStudio()
            }
            .padding(insets)
        }
    }
}

/// Native `TipView` embedded at the top of Barcode Studio during Step 5 of the Guided Tour.
public struct CurioNativeGuidedTourBarcodeStudioTipView: View {
    private let insets: EdgeInsets
    private let onFinishTour: () -> Void
    private var tourState = CurioGuidedTourState.shared

    public init(
        insets: EdgeInsets = EdgeInsets(),
        onFinishTour: @escaping () -> Void = {}
    ) {
        self.insets = insets
        self.onFinishTour = onFinishTour
    }

    public var body: some View {
        if tourState.activeStep == .barcodeStudio {
            CurioGuidedTourSingleStepTipView(
                tip: CurioGuidedTourBarcodeStudioTip(),
                step: .barcodeStudio,
                generation: tourState.sessionGeneration
            ) {
                CurioTipKitCoordinator.endGuidedTour(completed: true)
                onFinishTour()
            }
            .padding(insets)
        }
    }
}
